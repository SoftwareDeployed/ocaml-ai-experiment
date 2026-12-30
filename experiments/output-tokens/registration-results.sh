#!/bin/bash
# Summarize a run of blocks.sh with registration.sh as JSON: every attempt, and
# for each pair of arms next to each other on the command line the mean
# difference within blocks, with its 95% interval.
# Usage: registration-results.sh RUN_DIR ARM...
#   RUN_DIR is what blocks.sh wrote, or its archive. The measure is the output
#   tokens the API reported. The gate is the grade of registration.sh.
# Environment: OCAI_TOKENS, the tokens executable of this repository (default:
#   the one in _build), adds where the tokens went; it needs the vocabulary.
set -euo pipefail
run=$(cd "$1" && pwd); shift
arms=("$@")
here=$(cd "$(dirname "$0")" && pwd)
resync="$here/../resync-sessions"
tokens=${OCAI_TOKENS:-$here/../../_build/default/bin/tokens.exe}
# Lines the attempt adds to files that match a pattern.
added() { awk -v file="$1" '/^diff --git /{on = ($0 ~ file)} on && /^\+/ && !/^\+\+\+/ {print substr($0, 2)}' "$2"; }
line() { sed -n "s/^$1: //p" "$2/grade.txt"; }

for block in "$run"/block*; do
  for arm in "${arms[@]}"; do
    d="$block/$arm"
    grep -q '^RESULT' "$d/grade.txt" 2>/dev/null || continue   # not there, or still being graded
    if [ -f "$d/sent.jsonl" ]; then sent="$d/sent.jsonl"; else sent=$(mktemp); jq -c -f "$resync/sent.jq" "$d/events.jsonl" > "$sent"; fi
    # Which calls failed, with ./ocai put looked for in the whole command as it was sent.
    outcomes=$(mktemp)
    if [ -f "$d/outcomes.jsonl" ]; then first="$d/outcomes.jsonl"; else first=$(mktemp); jq -c -s -f "$here/outcomes.jq" "$d/summary.jsonl" > "$first"; fi
    jq -c -n --slurpfile sent "$sent" --slurpfile outcomes "$first" -f "$here/put-calls.jq" > "$outcomes"
    [ -f "$d/outcomes.jsonl" ] || rm -f "$first"
    budget=null
    if [ -x "$tokens" ] && b=$("$tokens" --session --json "$sent" 2>/dev/null); then budget=$(printf '%s' "$b" | jq -c '.tokens'); fi
    jq -c -n --arg block "$(basename "$block")" --arg arm "$arm" \
      --arg start "$(cat "$d/start" 2>/dev/null || echo 0)" \
      --arg result "$(tail -n 1 "$d/grade.txt" | cut -d' ' -f2)" \
      --arg scope "$(line scope "$d")" --arg signatures "$(line signatures "$d")" --arg tests "$(line 'build and tests' "$d")" \
      --arg acceptance "$(line acceptance "$d")" --arg original "$(line 'its tests on the original' "$d")" \
      --arg unrelated "$(line 'unrelated checks' "$d")" \
      --arg test_lines "$(added 'example/test/test_user_service[.]ml$' "$d/agent.patch" | grep -c . || true)" \
      --arg code_lines "$(added 'example/lib/user_service[.]ml$' "$d/agent.patch" | grep -c . || true)" \
      --argjson budget "$budget" \
      --slurpfile sent "$sent" --slurpfile phases "$d/phases.json" --slurpfile outcomes "$outcomes" \
      '{ block: $block, arm: $arm, start: ($start | tonumber),
         seconds: $phases[0].total, model_seconds: $phases[0].model_s, turns: $phases[0].turns,
         output_tokens: ([ $sent[].output ] | add), reasoning_tokens: ([ $sent[].reasoning ] | add),
         calls: ([ $sent[].parts[] | select(has("call")) ] | length),
         calls_by_tool: ([ "write", "edit", "read", "bash" ] | map(. as $t | { key: $t, value: ([ $outcomes[] | select(.tool == $t) ] | length) }) | from_entries),
         put_calls: ([ $outcomes[] | select(.put) ] | length),
         calls_failed: ([ $outcomes[] | select(.failed) ] | length),
         passed: ($result == "pass"),
         gates: { scope: ($scope == "only the three files"), signatures: ($signatures == "unchanged"), tests: ($tests == "ok"),
                  acceptance: ($acceptance == "ok"), fails_on_the_original: ($original | startswith("fail")),
                  unrelated_checks_kept: ($unrelated == "kept") },
         lines_added: { implementation: ($code_lines | tonumber), tests: ($test_lines | tonumber) },
         where_the_tokens_went: $budget }'
    [ -f "$d/sent.jsonl" ] || rm -f "$sent"
    rm -f "$outcomes"
  done
done | jq -L "$here" -s --args '
  include "stats";
  $ARGS.positional as $arms
  | . as $all
  | ([ $all | group_by(.block)[] | { block: .[0].block, order: (sort_by(.start) | map(.arm)),
                                     arms: (map({ key: .arm, value: del(.block, .arm, .start) }) | from_entries) } ]
     | sort_by(.block | ltrimstr("block") | tonumber)) as $blocks
  | def spread: { mean: (mean | r(10)), median: median, min: min, max: max };
    def code: .where_the_tokens_went["implementation code"];
    def tests: .where_the_tokens_went["test code"];
    { arms: $arms, blocks: $blocks,
      by_arm:
        ($arms | map(. as $arm | [ $blocks[].arms[$arm] | select(. != null) ] as $s
          | { key: $arm,
              value: { attempts: ($s | length), passed: ([ $s[] | select(.passed) ] | length),
                       gates: ([ "scope", "signatures", "tests", "acceptance", "fails_on_the_original", "unrelated_checks_kept" ]
                               | map(. as $g | { key: $g, value: ([ $s[] | select(.gates[$g]) ] | length) }) | from_entries),
                       output_tokens: ([ $s[].output_tokens ] | spread),
                       reasoning_tokens: ([ $s[].reasoning_tokens ] | spread),
                       seconds: ([ $s[].seconds ] | spread),
                       turns_median: ([ $s[].turns ] | median), calls_median: ([ $s[].calls ] | median),
                       calls_by_tool_median: ([ "write", "edit", "read", "bash" ] | map(. as $t | { key: $t, value: ([ $s[].calls_by_tool[$t] ] | median) }) | from_entries),
                       put_calls: ([ $s[].put_calls ] | sort), calls_failed_median: ([ $s[].calls_failed ] | median),
                       lines_added: { implementation: ([ $s[].lines_added.implementation ] | median), tests: ([ $s[].lines_added.tests ] | median) },
                       where_the_tokens_went:
                         (if ($s | any(.where_the_tokens_went == null)) or ($s | length) == 0 then null
                          else ($s[0].where_the_tokens_went | keys_unsorted
                                | map(. as $key | { key: $key, value: ([ $s[].where_the_tokens_went[$key] ] | median) }) | from_entries) end) } })
         | from_entries),
      # Each step is one arm against the next, within the blocks where both passed.
      steps:
        [ range(0; ($arms | length) - 1) as $i | $arms[$i] as $from | $arms[$i + 1] as $to
          | [ $blocks[] | select(.arms[$from].passed and .arms[$to].passed) ] as $ok
          | [ $ok[] | select(.arms[$from].where_the_tokens_went != null and .arms[$to].where_the_tokens_went != null) ] as $counted
          | { from: $from, to: $to,
              output_tokens_saved: ([ $ok[] | .arms[$from].output_tokens - .arms[$to].output_tokens ] | interval),
              implementation_code_saved: ([ $counted[] | (.arms[$from] | code) - (.arms[$to] | code) ] | if length > 0 then interval else null end),
              test_code_saved: ([ $counted[] | (.arms[$from] | tests) - (.arms[$to] | tests) ] | if length > 0 then interval else null end),
              calls_saved: ([ $ok[] | .arms[$from].calls - .arms[$to].calls ] | interval),
              seconds_saved: ([ $ok[] | .arms[$from].seconds - .arms[$to].seconds ] | interval),
              fewer_tokens_in: ([ $ok[] | select(.arms[$to].output_tokens < .arms[$from].output_tokens) ] | length),
              ratio_of_mean_tokens: (([ $ok[] | .arms[$to].output_tokens ] | mean) / ([ $ok[] | .arms[$from].output_tokens ] | mean) | r(10000)),
              ratio_of_mean_seconds: (([ $ok[] | .arms[$to].seconds ] | mean) / ([ $ok[] | .arms[$from].seconds ] | mean) | r(10000)) } ] }' "${arms[@]}"
