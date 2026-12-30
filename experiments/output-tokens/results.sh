#!/bin/bash
# Summarize a run of blocks.sh as JSON: every attempt, and for each pair of
# arms next to each other on the command line the mean difference within
# blocks, with its 95% interval.
# Usage: results.sh RUN_DIR ARM...
#   RUN_DIR is what blocks.sh wrote, or its archive. The measure is the output
#   tokens the API reported. The gates are read from each attempt: the grade,
#   whether the two interfaces the task gives are in the result word for word,
#   and what the agent's own test checks.
# Environment: OCAI_TOKENS, the tokens executable of this repository (default:
#   the one in _build), adds where the tokens went; it needs the vocabulary.
set -euo pipefail
run=$(cd "$1" && pwd); shift
arms=("$@")
here=$(cd "$(dirname "$0")" && pwd)
resync="$here/../resync-sessions"
tokens=${OCAI_TOKENS:-$here/../../_build/default/bin/tokens.exe}
auth=packages/universal-reason-react/auth
middleware=packages/reason-realtime/dream-middleware

# What the reference adds to a file, one paragraph per line, white space removed.
given() { awk -v file="$1" '/^diff --git /{on = ($0 ~ file)} on && /^\+/ && !/^\+\+\+/ {print substr($0, 2)}' "$resync/reference.patch" | awk 'BEGIN { RS = "" } { gsub(/[[:space:]]/, ""); print }'; }
as_given() { # FILE PARAGRAPHS: true or false
  [ -f "$1" ] || { echo false; return; }
  local have paragraph result=true
  have=$(tr -d '[:space:]' < "$1")
  while IFS= read -r paragraph; do
    case $have in *"$paragraph"*) ;; *) result=false ;; esac
  done <<< "$2"
  echo "$result"
}
# What a test of the attempt checks is read from its source and from the
# output it recorded. A guard is checked when a route other than the sign-in
# answers 401, and the role guard when a route made with require_role
# answers 403: a 401 for a refused sign-in is not a guard.
# Lines the attempt adds to files that match a pattern.
added() { awk -v file="$1" '/^diff --git /{on = ($0 ~ file)} on && /^\+/ && !/^\+\+\+/ {print substr($0, 2)}' "$2"; }
has() { if grep -qE "$1"; then echo true; else echo false; fi; }

for block in "$run"/block*; do
  for arm in "${arms[@]}"; do
    d="$block/$arm"
    grep -q '^RESULT' "$d/grade.txt" 2>/dev/null || continue   # not there, or still being graded
    # A live run keeps the project; an archive keeps the two files.
    final="$d/final"; [ -d "$d/project" ] && final="$d/project"
    # An arm whose name ends in _ml has the interface in OCaml syntax.
    case $arm in
      *_ml) name=AuthSession.mli; module=AuthSession.ml
            given_interface=$(awk 'BEGIN { RS = "" } { gsub(/[[:space:]]/, ""); print }' "$resync/given-ml/AuthSession.mli") ;;
      *) name=AuthSession.rei; module=AuthSession.re; given_interface=$(given 'dream/AuthSession[.]rei$') ;;
    esac
    interface="$final/$auth/dream/$name"; [ -f "$interface" ] || interface="$final/$name"
    declarations="$final/$middleware/src/server_builder.mli"; [ -f "$declarations" ] || declarations="$final/server_builder.mli"
    # The module the task asks for, as the attempt left it: a new file, so
    # the patch has all of it.
    module_tokens=null
    written=$(added "dream/${module//./[.]}\$" "$d/agent.patch")
    if [ -n "$written" ] && [ -x "$tokens" ] && n=$(printf '%s\n' "$written" | "$tokens" 2>/dev/null); then module_tokens=$n; fi
    test_source=$(added '/test[^/]*/[^/ ]*[.](re|ml)$' "$d/agent.patch")
    recorded=$(added '[.]expected$' "$d/agent.patch")
    own="$test_source"$'\n'"$recorded"
    if [ -f "$d/sent.jsonl" ]; then sent="$d/sent.jsonl"; else sent=$(mktemp); jq -c -f "$resync/sent.jq" "$d/events.jsonl" > "$sent"; fi
    # Which calls failed, with ./ocai put looked for in the whole command as it was sent.
    outcomes=$(mktemp)
    if [ -f "$d/outcomes.jsonl" ]; then first="$d/outcomes.jsonl"; else first=$(mktemp); jq -c -s -f "$here/outcomes.jq" "$d/summary.jsonl" > "$first"; fi
    jq -c -n --slurpfile sent "$sent" --slurpfile outcomes "$first" -f "$here/put-calls.jq" > "$outcomes"
    [ -f "$d/outcomes.jsonl" ] || rm -f "$first"
    budget=null
    if [ -x "$tokens" ] && b=$("$tokens" --session --json "$sent" 2>/dev/null); then budget=$(printf '%s' "$b" | jq -c '.tokens'); fi
    # What the agent sent for that module with the write and edit tools: the
    # text of each file written and the new text of each edit. The formatter
    # may add to it afterwards.
    module_sent=null
    if [ -x "$tokens" ]; then
      total=0; any=0
      while IFS= read -r text; do
        any=1; n=$(printf '%s' "$text" | base64 -d | "$tokens" 2>/dev/null) || { any=0; break; }
        total=$((total + n))
      done < <(jq -r --arg file "dream/$module" '
                 .parts[] | select(has("call")) | select((.arguments.path // "") | endswith($file))
                 | if .call == "write" then .arguments.content
                   elif .call == "edit" then (.arguments.edits // [ { newText: (.arguments.newText // "") } ])[].newText
                   else empty end
                 | select(. != null and . != "") | @base64' "$sent")
      [ "$any" -eq 0 ] || module_sent=$total
    fi
    jq -c -n --arg block "$(basename "$block")" --arg arm "$arm" \
      --arg start "$(cat "$d/start" 2>/dev/null || echo 0)" \
      --arg result "$(tail -n 1 "$d/grade.txt" | cut -d' ' -f2)" \
      --arg lint "$(grep -oE 'auth package: [0-9]+' "$d/grade.txt" | grep -oE '[0-9]+$')" \
      --arg unformatted "$(grep -oE 'sources left unformatted: [0-9]+' "$d/grade.txt" | grep -oE '[0-9]+$' || echo null)" \
      --argjson interface "$(as_given "$interface" "$given_interface")" \
      --argjson declarations "$(as_given "$declarations" "$(given 'src/server_builder[.]mli$')")" \
      --argjson module_tokens "$module_tokens" --argjson module_sent "$module_sent" \
      --arg test_lines "$(printf '%s\n' "$test_source" | grep -c . || true)" \
      --arg observations "$(printf '%s\n' "$recorded" | grep -c . || true)" \
      --argjson codecs "$(printf '%s' "$test_source" | has '_of_json|_to_json')" \
      --argjson guard_401 "$(printf '%s' "$own" | grep -E '401|Unauthorized' | { grep -v -E 'sign-in|sign_in|denied' || true; } | has .)" \
      --argjson guard_403 "$(if printf '%s' "$test_source" | grep -q 'require_role' && printf '%s' "$own" | grep -qE '403|Forbidden'; then echo true; else echo false; fi)" \
      --argjson sign_out "$(printf '%s' "$own" | has 'sign-out|sign_out')" \
      --argjson cross_site "$(printf '%s' "$own" | has '(^|[^0-9])400([^0-9]|$)|Bad_Request')" \
      --argjson budget "$budget" \
      --slurpfile sent "$sent" --slurpfile phases "$d/phases.json" --slurpfile outcomes "$outcomes" \
      '{ block: $block, arm: $arm, start: ($start | tonumber),
         seconds: $phases[0].total, model_seconds: $phases[0].model_s, turns: $phases[0].turns,
         output_tokens: ([ $sent[].output ] | add), reasoning_tokens: ([ $sent[].reasoning ] | add),
         calls: ([ $sent[].parts[] | select(has("call")) ] | length),
         calls_by_tool: ([ "write", "edit", "read", "bash" ] | map(. as $t | { key: $t, value: ([ $outcomes[] | select(.tool == $t) ] | length) }) | from_entries),
         put_calls: ([ $outcomes[] | select(.put) ] | length),
         put_calls_failed: ([ $outcomes[] | select(.put and .failed) ] | length),
         calls_failed: ([ $outcomes[] | select(.failed) ] | length),
         passed: ($result == "pass"), lint_findings: ($lint | tonumber),
         # An older harness does not say; then it is not known.
         sources_left_unformatted: (if $unformatted == "null" then null else ($unformatted | tonumber) end),
         as_given: { interface: $interface, declarations: $declarations },
         module_tokens: $module_tokens, module_tokens_sent: $module_sent,
         own_test: { lines: ($test_lines | tonumber), observations: ($observations | tonumber), codecs: $codecs,
                     guard_401: $guard_401, guard_403: $guard_403, sign_out: $sign_out, cross_site: $cross_site },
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
  | { arms: $arms, blocks: $blocks,
      by_arm:
        ($arms | map(. as $arm | [ $blocks[].arms[$arm] | select(. != null) ] as $s
          | { key: $arm,
              value: { attempts: ($s | length), passed: ([ $s[] | select(.passed) ] | length),
                       output_tokens: { mean: ([ $s[].output_tokens ] | mean | round), median: ([ $s[].output_tokens ] | median),
                                        min: ([ $s[].output_tokens ] | min), max: ([ $s[].output_tokens ] | max) },
                       seconds: { mean: ([ $s[].seconds ] | mean | r(10)), median: ([ $s[].seconds ] | median | r(10)),
                                  min: ([ $s[].seconds ] | min), max: ([ $s[].seconds ] | max) },
                       turns_median: ([ $s[].turns ] | median), calls_median: ([ $s[].calls ] | median),
                       calls_by_tool_median: ([ "write", "edit", "read", "bash" ] | map(. as $t | { key: $t, value: ([ $s[].calls_by_tool[$t] ] | median) }) | from_entries),
                       put_calls: ([ $s[].put_calls ] | sort), put_calls_failed: ([ $s[].put_calls_failed ] | add),
                       calls_failed_median: ([ $s[].calls_failed ] | median),
                       lint_findings: ([ $s[].lint_findings ] | sort),
                       sources_left_unformatted: ([ $s[].sources_left_unformatted ] | if any(. == null) then null else add end),
                       interface_as_given: ([ $s[] | select(.as_given.interface) ] | length),
                       declarations_as_given: ([ $s[] | select(.as_given.declarations) ] | length),
                       module_tokens: ([ $s[].module_tokens ] | if any(. == null) then null else { median: median, min: min, max: max } end),
                       module_tokens_sent: ([ $s[].module_tokens_sent ] | if length == 0 or any(. == null) then null else { median: median, min: min, max: max } end),
                       own_test: { wrote_one: ([ $s[] | select(.own_test.lines > 0) ] | length),
                                   lines_median: ([ $s[].own_test.lines ] | median),
                                   codecs: ([ $s[] | select(.own_test.codecs) ] | length),
                                   guard_401: ([ $s[] | select(.own_test.guard_401) ] | length),
                                   guard_403: ([ $s[] | select(.own_test.guard_403) ] | length),
                                   sign_out: ([ $s[] | select(.own_test.sign_out) ] | length),
                                   cross_site: ([ $s[] | select(.own_test.cross_site) ] | length) },
                       where_the_tokens_went:
                         (if ($s | map(.where_the_tokens_went) | all(. != null)) and ($s | length) > 0
                          then ($s[0].where_the_tokens_went | keys_unsorted
                                | map(. as $k | { key: $k, value: ([ $s[].where_the_tokens_went[$k] ] | median) }) | from_entries)
                          else null end) } })
         | from_entries),
      # Each arm against the one before it, within blocks in which both passed.
      steps:
        [ range(1; $arms | length) as $i
          | $arms[$i - 1] as $from | $arms[$i] as $to
          | [ $blocks[] | select(.arms[$from].passed and .arms[$to].passed) ] as $ok
          | { from: $from, to: $to,
              output_tokens_saved: ([ $ok[] | .arms[$from].output_tokens - .arms[$to].output_tokens ] | interval),
              seconds_saved: ([ $ok[] | .arms[$from].seconds - .arms[$to].seconds ] | interval),
              # The code alone, where both attempts of a block have it counted.
              implementation_code_saved:
                ([ $ok[] | select(.arms[$from].where_the_tokens_went != null and .arms[$to].where_the_tokens_went != null)
                   | .arms[$from].where_the_tokens_went["implementation code"] - .arms[$to].where_the_tokens_went["implementation code"] ]
                 | if length > 0 then interval else null end),
              module_tokens_saved:
                ([ $ok[] | select(.arms[$from].module_tokens != null and .arms[$to].module_tokens != null)
                   | .arms[$from].module_tokens - .arms[$to].module_tokens ]
                 | if length > 0 then interval else null end),
              module_tokens_sent_saved:
                ([ $ok[] | select(.arms[$from].module_tokens_sent != null and .arms[$to].module_tokens_sent != null)
                   | .arms[$from].module_tokens_sent - .arms[$to].module_tokens_sent ]
                 | if length > 0 then interval else null end),
              fewer_tokens_in: ([ $ok[] | select(.arms[$from].output_tokens > .arms[$to].output_tokens) ] | length),
              ratio_of_mean_tokens: (([ $ok[] | .arms[$to].output_tokens ] | mean) / ([ $ok[] | .arms[$from].output_tokens ] | mean) | r(10000)),
              ratio_of_mean_seconds: (([ $ok[] | .arms[$to].seconds ] | mean) / ([ $ok[] | .arms[$from].seconds ] | mean) | r(10000)) } ] }' "${arms[@]}"
