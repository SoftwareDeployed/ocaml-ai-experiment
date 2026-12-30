#!/bin/bash
# Copy what a run of pairs.sh produced into this directory, without the
# project copies and raw event streams. Usage: archive.sh RUN_DIR NAME
#   Writes NAME/results.json, NAME/request-ARM.md and, for each arm of each
#   pair, the grade, phase summary, call list, versions, patch and what the
#   model sent (sent.jsonl: every tool argument in full, no tool results).
#   Absolute paths of the machine are replaced by $PROJECT, $SWITCH, $WORK
#   and $HOME.
set -euo pipefail
run=$(cd "$1" && pwd); name=$2
here=$(cd "$(dirname "$0")" && pwd)
dest="$here/$name"
[ ! -e "$dest" ] || { echo "$dest exists" >&2; exit 2; }
switch=${OPAM_SWITCH_PREFIX_OF_TRIAL:-$HOME/.local/share/resync/poker-5.5.2/opam/pi}
clean() {
  sed -e "s#$run/pair[0-9]*/[a-z]*/project#\$PROJECT#g" -e "s#$switch#\$SWITCH#g" \
      -e "s#$(dirname "$run")#\$WORK#g" -e "s#$HOME#\$HOME#g"
}
mkdir -p "$dest"
bash "$here/results.sh" "$run" > "$dest/results.json"
for arm in plain ocai; do
  # Every pair of a run sends the same request to an arm.
  [ "$(cat "$run"/pair*/"$arm"/request | sha256sum)" = "$(for d in "$run"/pair*/"$arm"; do cat "$run/pair1/$arm/request"; done | sha256sum)" ] \
    || { echo "requests differ between pairs for $arm" >&2; exit 1; }
  clean < "$run/pair1/$arm/request" > "$dest/request-$arm.md"
done
for d in "$run"/pair*/*/; do
  arm=$(basename "$d"); pair=$(basename "$(dirname "$d")")
  mkdir -p "$dest/$pair/$arm"
  clean < "$d/grade.txt" > "$dest/$pair/$arm/grade.txt"
  clean < "$d/versions.txt" > "$dest/$pair/$arm/versions.txt"
  cp "$d/phases.json" "$dest/$pair/$arm/phases.json"
  jq -r -s -f "$here/calls.jq" "$d/summary.jsonl" | clean > "$dest/$pair/$arm/calls.tsv"
  clean < "$d/agent.patch" > "$dest/$pair/$arm/agent.patch"
  jq -c -f "$here/sent.jq" "$d/events.jsonl" | clean > "$dest/$pair/$arm/sent.jsonl"
done
if grep -rIl -e "$HOME" -e "$(dirname "$run")" "$dest" | head -n 5 | grep .; then
  echo 'absolute paths left in the files above' >&2; exit 1
fi
du -sh "$dest" | cut -f1
