#!/bin/bash
# What the shell commands of a run were for, by arm, as JSON: the tokens of
# each kind that ./ocai tokens --commands sorts them into, and the difference
# between two arms within blocks, with its 95% interval, in what they spend on
# Dune and on formatters. That is what a check by the harness takes over.
# And what the messages of a session were for, with all the output tokens the
# API reported for each: a command also costs the message that carries it.
#   writes   it writes, edits or calls put, whatever else it does
#   upkeep   it formats, builds or tests, and does nothing else but name
#            directories and keep house (cd, git, rm and the like)
#   mixed    it does that and looks things up as well
#   looks    it only looks things up
#   text     it makes no call
# A command counts by what it runs, statement by statement: `which refmt` and
# `head .ocamlformat` look something up. Statements are split at ; && || and
# line breaks, and at $( and <( where one stands in another, without regard to
# quotes.
# Usage: commands.sh RUN_DIR ARM_A ARM_B
#   RUN_DIR is an archive of archive.sh, or what blocks.sh wrote.
# Environment: OCAI_TOKENS, as in results.sh.
set -euo pipefail
run=$(cd "$1" && pwd); a=$2; b=$3
here=$(cd "$(dirname "$0")" && pwd)
resync="$here/../resync-sessions"
tokens=${OCAI_TOKENS:-$here/../../_build/default/bin/tokens.exe}
for arm in "$a" "$b"; do
  for d in "$run"/block*/"$arm"; do
    if [ -f "$d/sent.jsonl" ]; then sent="$d/sent.jsonl"
    else sent=$(mktemp); jq -c -f "$resync/sent.jq" "$d/events.jsonl" > "$sent"; fi
    "$tokens" --commands --json "$sent" \
      | jq -c --arg arm "$arm" --arg block "$(basename "$(dirname "$d")")" --slurpfile sent "$sent" '
          def runs_upkeep:
            test("^[\\s({]*(\\w+=\\S*\\s+)*((time|timeout\\s+\\S+|opam\\s+exec\\s+--)\\s+)*(dune\\s+(build|test|runtest|exec|promote|fmt|format)\\b|refmt\\b.*--in-place|ocamlformat\\b.*(--inplace|--check|\\s-i\\b)|\\S*_build/default/\\S+\\.exe\\b)");
          def keeps_house: test("^[\\s({]*($|\\w+=|\\[|(cd|set|echo|true|export|git|rm|mkdir|printf|test|exit)\\b)");
          def kind:
            [ .parts[] | select(has("call")) ] as $calls
            | [ $calls[] | select(.call == "bash") | .arguments.command // "" | splits(";|\n|&&|\\|\\||[$<]\\(") ] as $statements
            | if ($calls | length) == 0 then "text"
              elif any($calls[]; .call == "write" or .call == "edit" or .call == "put" or ((.arguments.command // "") | test("\\./ocai put"))) then "writes"
              elif any($statements[]; runs_upkeep) | not then "looks"
              elif any($calls[]; .call != "bash") or any($statements[]; (runs_upkeep or keeps_house) | not) then "mixed"
              else "upkeep" end;
          { $block, $arm, calls, tokens,
            messages: ([ "looks", "writes", "upkeep", "mixed", "text" ]
              | map(. as $k | [ $sent[] | select(kind == $k) ] as $m
                    | { key: $k, value: { messages: ($m | length), output_tokens: ([ $m[].output ] | add // 0) } }) | from_entries
              | .upkeep_or_mixed = { messages: (.upkeep.messages + .mixed.messages), output_tokens: (.upkeep.output_tokens + .mixed.output_tokens) }) }'
    [ -f "$d/sent.jsonl" ] || rm -f "$sent"
  done
done | jq -L "$here" -s --arg a "$a" --arg b "$b" '
  include "stats";
  def upkeep: .tokens.dune + .tokens.formatters;
  . as $all
  | { by_arm: ([ $a, $b ] | map(. as $arm | [ $all[] | select(.arm == $arm) ] as $s
        | { key: $arm, value: { shell_calls_median: ([ $s[].calls ] | median),
                                dune_and_formatters: { mean: ([ $s[] | upkeep ] | mean | r(10)), each: [ $s[] | upkeep ] },
                                tokens_median: ($s[0].tokens | keys_unsorted | map(. as $k | { key: $k, value: ([ $s[].tokens[$k] ] | median) }) | from_entries),
                                messages_mean: ($s[0].messages | keys_unsorted | map(. as $k
                                  | { key: $k, value: { messages: ([ $s[].messages[$k].messages ] | mean | r(10)),
                                                        output_tokens: ([ $s[].messages[$k].output_tokens ] | mean | round) } }) | from_entries) } })
      | from_entries),
      dune_and_formatters_saved:
        ([ $all | group_by(.block)[] | (map({ key: .arm, value: upkeep }) | from_entries) | .[$a] - .[$b] ] | interval),
      messages_saved:
        ($all[0].messages | keys_unsorted | map(. as $k
          | { key: $k, value: { messages: ([ $all | group_by(.block)[] | (map({ key: .arm, value: .messages[$k].messages }) | from_entries) | .[$a] - .[$b] ] | interval),
                                output_tokens: ([ $all | group_by(.block)[] | (map({ key: .arm, value: .messages[$k].output_tokens }) | from_entries) | .[$a] - .[$b] ] | interval) } })
         | from_entries) }'
