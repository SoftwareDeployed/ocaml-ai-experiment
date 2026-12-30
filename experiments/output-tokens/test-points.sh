#!/bin/bash
# How thorough the tests are that the attempts of a Resync run left, beyond the
# five behaviours that results.sh counts: as JSON, for each arm, the recorded
# lines and how many tests look at three further points of the task. A point is
# read in the source of the test, by the name that a test of it has to use:
#   custom_path         routes under a path of one's own (~path)
#   missing_middleware  a server without the middleware (Failure)
#   redirect            a guard that redirects (redirect_to)
# So it says that a test deals with the point, not how well.
# Usage: test-points.sh RUN ARM...   (an archive that archive.sh wrote)
set -euo pipefail
run=$(cd "$1" && pwd); shift
for arm in "$@"; do
  for d in "$run"/block*/"$arm"; do
    source=$(awk '/^diff --git /{on = ($0 ~ /\/test[^\/]*\/[^\/ ]*[.](re|ml)$/)} on && /^[+]/ && !/^[+][+][+]/ {print substr($0, 2)}' "$d/agent.patch")
    lines=$(awk '/^diff --git /{on = ($0 ~ /[.]expected$/)} on && /^[+]/ && !/^[+][+][+]/ {n++} END {print n + 0}' "$d/agent.patch")
    has() { if grep -q -E "$1" <<< "$source"; then echo true; else echo false; fi; }
    jq -c -n --arg arm "$arm" --arg block "$(basename "$(dirname "$d")")" --argjson lines "$lines" \
      --argjson custom_path "$(has '~path\b')" --argjson missing_middleware "$(has '\bFailure\b')" --argjson redirect "$(has '\bredirect_to\b')" \
      '{ $block, $arm, $lines, $custom_path, $missing_middleware, $redirect }'
  done
done | jq -s 'group_by(.arm) | map({ key: .[0].arm, value: (sort_by(.block | ltrimstr("block") | tonumber) as $s
    | { attempts: ($s | length), lines: [ $s[].lines ] }
      + ([ "custom_path", "missing_middleware", "redirect" ] | map(. as $k
          | { key: $k, value: { tests: ([ $s[] | select(.[$k]) ] | length), without: [ $s[] | select(.[$k] | not) | .block ] } }) | from_entries)) }) | from_entries'
