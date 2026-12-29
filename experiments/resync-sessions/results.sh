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
    activity=$(jq -c -s -f "$here/activity.jq" "$d/events.jsonl")
    written=$(jq -c -s -f "$here/written.jq" "$d/events.jsonl")
    # Lines the submission adds to test sources.
    test_lines=$(awk '/^diff --git / { test = ($0 ~ /\/test[^\/]*\/|_test\.|Test\./) && ($0 !~ /\/dune$/) }
                      test && /^\+/ && !/^\+\+\+/ { n++ } END { print n + 0 }' "$d/agent.patch")
    inferred=$(jq -r 'select(.type == "tool_execution_end") | .result.content[]? | select(.type == "text") | .text' "$d/events.jsonl" \
      | grep -c 'no interface file. Inferred by the compiler' || true)
    jq -c --arg pair "$(basename "$pair")" --arg arm "$arm" --arg wall "$wall" \
      --arg start "$(cat "$d/start")" \
      --arg result "$(tail -n 1 "$d/grade.txt" | cut -d' ' -f2)" \
      --arg calls "$(printf '%s\n' "$calls" | grep -c . || true)" \
      --arg before "$(printf '%s\n' "$calls" | awk -F'\t' '{n++; split($3, w, " ")} (w[1] == "edit" || w[1] == "write") && !f {f = 1; print n - 1}')" \
      --arg first "$(printf '%s\n' "$calls" | awk -F'\t' '{split($3, w, " ")} (w[1] == "edit" || w[1] == "write") && !f {f = 1; print $1}')" \
      --argjson use "$use" --argjson activity "$activity" --argjson written "$written" \
      --arg inferred "$inferred" --arg test_lines "$test_lines" \
      --arg read "$(jq -s '[ .[] | select(.type == "message_end" and .role == "toolResult") | .parts[]? | select(startswith("text ")) | capture("text (?<n>[0-9]+) chars").n | tonumber ] | add // 0' "$d/summary.jsonl")" \
      --arg lint "$(grep -oE 'auth package: [0-9]+' "$d/grade.txt" | grep -oE '[0-9]+$')" \
      '{pair: $pair, arm: $arm, start: ($start | tonumber), seconds: ($wall | tonumber | . * 10 | round / 10),
        passed: ($result == "pass"), model_s, tool_s, turns, calls: ($calls | tonumber),
        calls_before_first_edit: ($before | tonumber? // null), first_edit_s: ($first | tonumber? // null),
        output_tokens, lint_findings: ($lint | tonumber)}
       + $use + {inferred_signatures_shown: ($inferred | tonumber),
                 tool_output_chars: ($read | tonumber), activity: $activity,
                 test_lines_added: ($test_lines | tonumber)} + $written' "$d/phases.json"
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
        median_calls: { plain: ([ $ok[].plain.calls ] | median), ocai: ([ $ok[].ocai.calls ] | median) },
        median_calls_before_first_edit: { plain: ([ $ok[].plain.calls_before_first_edit ] | median), ocai: ([ $ok[].ocai.calls_before_first_edit ] | median) },
        median_first_edit_s: { plain: ([ $ok[].plain.first_edit_s ] | median | r(10)), ocai: ([ $ok[].ocai.first_edit_s ] | median | r(10)) },
        median_calls_using_cli: ([ $ok[].ocai.calls_using_cli ] | median),
        median_calls_into_deriver_sources: { plain: ([ $ok[].plain.calls_into_deriver_sources ] | median), ocai: ([ $ok[].ocai.calls_into_deriver_sources ] | median) },
        sessions_going_back_into_deriver_sources:
          { plain: ([ $ok[] | select(.plain.calls_into_deriver_sources_after_first_edit > 0) ] | length),
            ocai: ([ $ok[] | select(.ocai.calls_into_deriver_sources_after_first_edit > 0) ] | length) },
        median_searches_of_dream: { plain: ([ $ok[].plain.searches_of_dream ] | median), ocai: ([ $ok[].ocai.searches_of_dream ] | median) },
        sessions_printing_generated_code_by_hand:
          { plain: ([ $ok[] | select(.plain.calls_printing_generated_code > 0) ] | length),
            ocai: ([ $ok[] | select(.ocai.calls_printing_generated_code > 0) ] | length) },
        median_reads_of_library_sources: { plain: ([ $ok[].plain.reads_of_library_sources ] | median), ocai: ([ $ok[].ocai.reads_of_library_sources ] | median) },
        median_output_tokens: { plain: ([ $ok[].plain.output_tokens ] | median), ocai: ([ $ok[].ocai.output_tokens ] | median) },
        median_tool_output_chars: { plain: ([ $ok[].plain.tool_output_chars ] | median), ocai: ([ $ok[].ocai.tool_output_chars ] | median) },
        median_seconds_by_activity:
          ([ "writing", "reading", "building", "other" ]
           | map(. as $k | { key: $k, value: { plain: ([ $ok[].plain.activity[$k].seconds ] | median | r(10)),
                                               ocai: ([ $ok[].ocai.activity[$k].seconds ] | median | r(10)) } })
           | from_entries),
        median_tool_s: { plain: ([ $ok[].plain.tool_s ] | median | r(10)), ocai: ([ $ok[].ocai.tool_s ] | median | r(10)) },
        median_seconds_written:
          ([ "interfaces", "implementations", "tests", "build_files" ]
           | map(. as $k | { key: $k, value: { plain: ([ $ok[].plain.written[$k].seconds ] | median | r(10)),
                                               ocai: ([ $ok[].ocai.written[$k].seconds ] | median | r(10)) } })
           | from_entries),
        median_given_in_the_request:
          { seconds: ([ $ok[] | .plain.given_in_the_request.seconds, .ocai.given_in_the_request.seconds ] | median | r(10)),
            tokens: ([ $ok[] | .plain.given_in_the_request.tokens, .ocai.given_in_the_request.tokens ] | median) },
        median_test_lines_added: { plain: ([ $ok[].plain.test_lines_added ] | median), ocai: ([ $ok[].ocai.test_lines_added ] | median) },
        sessions_opening_the_converters_at_first_edit:
          { plain: ([ $ok[] | select(.plain.opens_the_converters_at_first_edit) ] | length),
            ocai: ([ $ok[] | select(.ocai.opens_the_converters_at_first_edit) ] | length) },
        sessions_with_a_build_failing_on_a_converter:
          { plain: ([ $ok[] | select(.plain.builds_failing_on_a_converter > 0) ] | length),
            ocai: ([ $ok[] | select(.ocai.builds_failing_on_a_converter > 0) ] | length) },
        show_commands: ([ $ok[].ocai.show_commands ] | add),
        show_cut_down: ([ $ok[].ocai.show_cut_down ] | add) } }'
