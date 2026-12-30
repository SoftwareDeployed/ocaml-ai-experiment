#!/bin/bash
# Copy what a run of blocks.sh with invoice.sh or registration.sh produced
# into this directory, without the project copies and raw event streams.
# Usage: invoice-archive.sh RUN_DIR NAME ARM...
#   Writes NAME/results.json, NAME/request-ARM.md and, for each attempt, the
#   grade, phase summary, call list, versions, what the model sent and which
#   calls failed; for the invoice task the program it returned and the listing
#   of the project before and after, for the registration task its patch and
#   what its tests print on the implementation the task started from.
#   Absolute paths of the machine are replaced by $PROJECT, $SWITCH, $WORK
#   and $HOME.
# Environment: RESULTS, the script that summarizes the run (default:
#   invoice-results.sh; registration-results.sh for the registration task).
set -euo pipefail
run=$(cd "$1" && pwd); name=$2; shift 2
arms=("$@")
here=$(cd "$(dirname "$0")" && pwd)
resync="$here/../resync-sessions"
results=${RESULTS:-$here/invoice-results.sh}
dest="$here/$name"
[ ! -e "$dest" ] || { echo "$dest exists" >&2; exit 2; }
switch=${OCAI_SWITCH_BIN:-$HOME/.cache/ocaml-ai-experiment/opam/ocai/bin}; switch=${switch%/bin}
clean() {
  sed -e "s#$run/block[0-9]*/[a-z_]*/project#\$PROJECT#g" -e "s#$switch#\$SWITCH#g" \
      -e "s#$(dirname "$run")#\$WORK#g" -e "s#$HOME#\$HOME#g"
}
mkdir -p "$dest"
for arm in "${arms[@]}"; do
  # Every block of a run sends the same request to an arm.
  [ "$(cat "$run"/block*/"$arm"/request | sha256sum)" = "$(for d in "$run"/block*/"$arm"; do cat "$run/block1/$arm/request"; done | sha256sum)" ] \
    || { echo "requests differ between blocks for $arm" >&2; exit 1; }
  clean < "$run/block1/$arm/request" > "$dest/request-$arm.md"
done
for d in "$run"/block*/*/; do
  arm=$(basename "$d"); block=$(basename "$(dirname "$d")")
  out="$dest/$block/$arm"
  mkdir -p "$out"
  clean < "$d/grade.txt" > "$out/grade.txt"
  clean < "$d/versions.txt" > "$out/versions.txt"
  cp "$d/phases.json" "$out/phases.json"
  cp "$d/start" "$out/start"
  jq -r -s -f "$resync/calls.jq" "$d/summary.jsonl" | clean > "$out/calls.tsv"
  jq -c -f "$resync/sent.jq" "$d/events.jsonl" | clean > "$out/sent.jsonl"
  jq -c -s -f "$here/outcomes.jq" "$d/summary.jsonl" > "$out/outcomes.first"
  jq -c -n --slurpfile sent "$out/sent.jsonl" --slurpfile outcomes "$out/outcomes.first" -f "$here/put-calls.jq" > "$out/outcomes.jsonl"
  rm -f "$out/outcomes.first"
  [ ! -f "$d/main.ml" ] || cp "$d/main.ml" "$out/main.ml"
  [ ! -f "$d/agent.patch" ] || clean < "$d/agent.patch" > "$out/agent.patch"
  # What the tests of the attempt print on the implementation the task started from.
  [ ! -f "$d/original.log" ] || clean < "$d/original.log" > "$out/original.log"
  # The files of the project with their hashes, before and after the session.
  [ ! -f "$d/before.sha256" ] || cp "$d/before.sha256" "$d/after.sha256" "$out/"
done
if grep -rIl -e "$HOME" -e "$(dirname "$run")" "$dest" | head -n 5 | grep .; then
  echo 'absolute paths left in the files above' >&2; exit 1
fi
# The summary is made from the archive, so that the archive reproduces it.
# Where the tokens went is then counted on shortened paths. Everything else
# has to be what the run itself gives.
bash "$results" "$dest" "${arms[@]}" > "$dest/results.json"
bash "$results" "$run" "${arms[@]}" | jq -S 'del(.by_arm[].where_the_tokens_went, .blocks[].arms[].where_the_tokens_went)' > "$dest/.check.json"
jq -S 'del(.by_arm[].where_the_tokens_went, .blocks[].arms[].where_the_tokens_went)' "$dest/results.json" | cmp -s - "$dest/.check.json" \
  || { echo 'the archive does not give the summary of the run' >&2; exit 1; }
rm -f "$dest/.check.json"
du -sh "$dest" | cut -f1
