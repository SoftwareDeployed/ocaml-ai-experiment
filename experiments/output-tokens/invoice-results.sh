#!/bin/bash
# Summarize a run of blocks.sh with invoice.sh as JSON: every attempt, and for
# each pair of arms next to each other on the command line the mean difference
# within blocks, with its 95% interval.
# Usage: invoice-results.sh RUN_DIR ARM...
#   RUN_DIR is what blocks.sh wrote, or its archive. The measure is the output
#   tokens the API reported; with it the tokens of the program each attempt
#   returned. The gate is the grade: one program, the project unchanged, the
#   build and the 48 reports.
# Environment: OCAI_TOKENS, the tokens executable of this repository (default:
#   the one in _build), adds where the tokens went; it needs the vocabulary.
set -euo pipefail
run=$(cd "$1" && pwd); shift
arms=("$@")
here=$(cd "$(dirname "$0")" && pwd)
resync="$here/../resync-sessions"
tokens=${OCAI_TOKENS:-$here/../../_build/default/bin/tokens.exe}

for block in "$run"/block*; do
  for arm in "${arms[@]}"; do
    d="$block/$arm"
    grep -q '^RESULT' "$d/grade.txt" 2>/dev/null || continue   # not there, or still being graded
    if [ -f "$d/sent.jsonl" ]; then sent="$d/sent.jsonl"; else sent=$(mktemp); jq -c -f "$resync/sent.jq" "$d/events.jsonl" > "$sent"; fi
    budget=null; program=null
    if [ -x "$tokens" ]; then
      if b=$("$tokens" --session --json "$sent" 2>/dev/null); then budget=$(printf '%s' "$b" | jq -c '.tokens'); fi
      if [ -f "$d/main.ml" ] && n=$("$tokens" "$d/main.ml" 2>/dev/null); then program=$n; fi
    fi
    jq -c -n --arg block "$(basename "$block")" --arg arm "$arm" \
      --arg start "$(cat "$d/start" 2>/dev/null || echo 0)" \
      --arg result "$(tail -n 1 "$d/grade.txt" | cut -d' ' -f2)" \
      --arg reports "$(grep '^reports: ' "$d/grade.txt" | cut -d' ' -f2- || true)" \
      --arg project "$(grep '^project: ' "$d/grade.txt" | cut -d' ' -f2- || true)" \
      --arg lines "$(if [ -f "$d/main.ml" ]; then grep -c '' "$d/main.ml"; else echo 0; fi)" \
      --argjson program "$program" --argjson budget "$budget" \
      --slurpfile sent "$sent" --slurpfile phases "$d/phases.json" \
      '{ block: $block, arm: $arm, start: ($start | tonumber),
         seconds: $phases[0].total, model_seconds: $phases[0].model_s, turns: $phases[0].turns,
         output_tokens: ([ $sent[].output ] | add), reasoning_tokens: ([ $sent[].reasoning ] | add),
         calls: ([ $sent[].parts[] | select(has("call")) ] | length),
         passed: ($result == "pass"), reports: $reports, project_unchanged: ($project == "unchanged"),
         program_tokens: $program, program_lines: ($lines | tonumber),
         where_the_tokens_went: $budget }'
    [ -f "$d/sent.jsonl" ] || rm -f "$sent"
  done
done | jq -L "$here" -s --args '
  include "stats";
  $ARGS.positional as $arms
  | . as $all
  | ([ $all | group_by(.block)[] | { block: .[0].block, order: (sort_by(.start) | map(.arm)),
                                     arms: (map({ key: .arm, value: del(.block, .arm, .start) }) | from_entries) } ]
     | sort_by(.block | ltrimstr("block") | tonumber)) as $blocks
  | def spread: { mean: (mean | r(10)), median: median, min: min, max: max };
    { arms: $arms, blocks: $blocks,
      by_arm:
        ($arms | map(. as $arm | [ $blocks[].arms[$arm] | select(. != null) ] as $s
          | { key: $arm,
              value: { attempts: ($s | length), passed: ([ $s[] | select(.passed) ] | length),
                       project_unchanged: ([ $s[] | select(.project_unchanged) ] | length),
                       output_tokens: ([ $s[].output_tokens ] | spread),
                       reasoning_tokens: ([ $s[].reasoning_tokens ] | spread),
                       program_tokens: ([ $s[].program_tokens ] | if any(. == null) then null else spread end),
                       program_lines: ([ $s[].program_lines ] | spread),
                       seconds: ([ $s[].seconds ] | spread),
                       turns_median: ([ $s[].turns ] | median), calls_median: ([ $s[].calls ] | median),
                       where_the_tokens_went:
                         (if ($s | any(.where_the_tokens_went == null)) or ($s | length) == 0 then null
                          else ($s[0].where_the_tokens_went | keys_unsorted
                                | map(. as $key | { key: $key, value: ([ $s[].where_the_tokens_went[$key] ] | median) }) | from_entries) end) } })
         | from_entries),
      # Each step is one arm against the next, within the blocks where both passed.
      steps:
        [ range(0; ($arms | length) - 1) as $i | $arms[$i] as $from | $arms[$i + 1] as $to
          | [ $blocks[] | select(.arms[$from].passed and .arms[$to].passed) ] as $ok
          | { from: $from, to: $to,
              output_tokens_saved: ([ $ok[] | .arms[$from].output_tokens - .arms[$to].output_tokens ] | interval),
              program_tokens_saved:
                ([ $ok[] | select(.arms[$from].program_tokens != null and .arms[$to].program_tokens != null)
                   | .arms[$from].program_tokens - .arms[$to].program_tokens ] | if length > 0 then interval else null end),
              reasoning_tokens_saved: ([ $ok[] | .arms[$from].reasoning_tokens - .arms[$to].reasoning_tokens ] | interval),
              seconds_saved: ([ $ok[] | .arms[$from].seconds - .arms[$to].seconds ] | interval),
              fewer_tokens_in: ([ $ok[] | select(.arms[$to].output_tokens < .arms[$from].output_tokens) ] | length),
              ratio_of_mean_tokens: (([ $ok[] | .arms[$to].output_tokens ] | mean) / ([ $ok[] | .arms[$from].output_tokens ] | mean) | r(10000)),
              ratio_of_mean_seconds: (([ $ok[] | .arms[$to].seconds ] | mean) / ([ $ok[] | .arms[$from].seconds ] | mean) | r(10000)) } ] }' "${arms[@]}"
