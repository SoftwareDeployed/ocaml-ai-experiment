#!/bin/bash
# Summarize a run of pairs.sh as JSON: one entry per pair and the paired
# statistics. Usage: results.sh RUN_DIR
#   saved_s = plain - ocai and speedup = plain / ocai, as in the other
#   benchmarks. Only pairs in which both submissions pass are compared.
set -euo pipefail
run=$1
here=$(cd "$(dirname "$0")" && pwd)
for pair in "$run"/pair*; do
  for arm in plain ocai; do
    d="$pair/$arm"
    [ -f "$d/grade.txt" ] || continue
    wall=$(echo "$(cat "$d/end") - $(cat "$d/start")" | bc)
    calls=$(jq -r -s -f "$here/calls.jq" "$d/summary.jsonl")
    # Counted from the full commands in the raw events, not the shortened list.
    use=$(jq -c -s -f "$here/cli-use.jq" "$d/events.jsonl")
    inferred=$(jq -r 'select(.type == "tool_execution_end") | .result.content[]? | select(.type == "text") | .text' "$d/events.jsonl" \
      | grep -c 'no interface file. Inferred by the compiler' || true)
    jq -c --arg pair "$(basename "$pair")" --arg arm "$arm" --arg wall "$wall" \
      --arg start "$(cat "$d/start")" \
      --arg result "$(tail -n 1 "$d/grade.txt" | cut -d' ' -f2)" \
      --arg calls "$(printf '%s\n' "$calls" | grep -c . || true)" \
      --argjson use "$use" --arg inferred "$inferred" \
      --arg lint "$(grep -oE 'auth package: [0-9]+' "$d/grade.txt" | grep -oE '[0-9]+$')" \
      '{pair: $pair, arm: $arm, start: ($start | tonumber), seconds: ($wall | tonumber | . * 10 | round / 10),
        passed: ($result == "pass"), model_s, tool_s, turns, calls: ($calls | tonumber),
        output_tokens, lint_findings: ($lint | tonumber)}
       + $use + {inferred_signatures_shown: ($inferred | tonumber)}' "$d/phases.json"
  done
done | jq -s '
  def median: sort | if length == 0 then null
    elif length % 2 == 1 then .[(length - 1) / 2]
    else (.[length / 2 - 1] + .[length / 2]) / 2 end;
  def r(n): if . == null then null else . * n | round / n end;
  [ group_by(.pair)[]
    | (map(select(.arm == "plain")) | first) as $plain
    | (map(select(.arm == "ocai")) | first) as $ocai
    | { pair: .[0].pair,
        first: (if $plain == null or $ocai == null then null
                elif $plain.start < $ocai.start then "plain" else "ocai" end),
        plain: ($plain | del(.pair, .arm, .start)),
        ocai: ($ocai | del(.pair, .arm, .start)) }
    | if .plain != null and .ocai != null and .plain.passed and .ocai.passed
      then . + { saved_s: ((.plain.seconds - .ocai.seconds) | r(10)),
                 speedup: ((.plain.seconds / .ocai.seconds) | r(1000)) }
      else . end ] as $pairs
  | [ $pairs[] | select(.speedup != null) ] as $ok
  | { pairs: $pairs,
      summary: {
        pairs: ($pairs | length),
        comparable_pairs: ($ok | length),
        ocai_faster_in: ([ $ok[] | select(.saved_s > 0) ] | length),
        median_plain_s: ([ $ok[].plain.seconds ] | median | r(10)),
        median_ocai_s: ([ $ok[].ocai.seconds ] | median | r(10)),
        median_saved_s: ([ $ok[].saved_s ] | median | r(10)),
        median_speedup: ([ $ok[].speedup ] | median | r(1000)),
        median_turns: { plain: ([ $ok[].plain.turns ] | median), ocai: ([ $ok[].ocai.turns ] | median) },
        median_output_tokens: { plain: ([ $ok[].plain.output_tokens ] | median), ocai: ([ $ok[].ocai.output_tokens ] | median) } } }'
