#!/bin/bash
# Run the test that an attempt wrote against the reference feature, to see
# whether what it recorded is a property of the feature or of that attempt.
# Usage: replay.sh SNAP ATTEMPT_DIR OUT
#   SNAP is a directory written by ../resync-sessions/snapshot.sh.
#   ATTEMPT_DIR is an archived attempt, such as run3/block4/less_given, whose
#   patch adds one test, in OCaml or Reason, with its recorded output.
#   Prints the output of the test on the reference and how it differs from
#   what the attempt recorded on its own implementation.
# Environment: as for trial.sh.
set -euo pipefail
snap=$1; attempt=$(cd "$2" && pwd); out=$3
RESYNC_ENV=${RESYNC_ENV:-$HOME/.local/share/resync/poker-5.5.2/env.sh}
auth=packages/universal-reason-react/auth
[ ! -e "$out" ] || { echo "$out exists" >&2; exit 2; }
TRIAL_CHECK=reference bash "$snap/cli/experiments/resync-sessions/trial.sh" "$snap" "$out" plain > /dev/null
project="$out/plain/project"
# The files the attempt added for its test, by the paths its patch names.
added() { awk -v file="$1" '/^diff --git /{on = ($0 ~ file)} on && /^\+/ && !/^\+\+\+/ {print substr($0, 2)}' "$attempt/agent.patch"; }
source=$(grep -E '^\+\+\+ b/.*/test[^/]*/[^/]*\.(re|ml)$' "$attempt/agent.patch" | head -n 1 | sed 's#^+++ b/##')
dir=$(dirname "$source"); name=$(basename "$source"); name=${name%.*}; extension=${source##*.}
mkdir -p "$project/$dir"
added "${source//./[.]}\$" > "$project/$dir/replay_test.$extension"
added "$dir/$name[.]expected\$" > "$out/recorded-by-the-attempt.txt"
# Its stanza, under another name, as an executable beside the tests that are there.
added "$dir/dune\$" | sed "s/$name/replay_test/g; s/^(test\$/(executable/" >> "$project/$dir/dune"
( . "$RESYNC_ENV"; cd "$project"; dune build "$dir/replay_test.exe" 2>&1 | head -n 20; "./_build/default/$dir/replay_test.exe" ) > "$out/on-the-reference.txt" 2>&1
cat "$out/on-the-reference.txt"
echo '--- lines that differ from what the attempt recorded (< attempt, > reference):'
diff "$out/recorded-by-the-attempt.txt" "$out/on-the-reference.txt" || true
