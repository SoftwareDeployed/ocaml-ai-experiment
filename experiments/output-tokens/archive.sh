#!/bin/bash
# Copy what a run of blocks.sh produced into this directory, without the
# project copies and raw event streams. Usage: archive.sh RUN_DIR NAME ARM...
#   Writes NAME/results.json, NAME/request-ARM.md and, for each attempt, the
#   grade, phase summary, call list, versions, patch, what the model sent,
#   which calls failed, how each call of put ended (puts.jsonl, where there
#   was one), what each check by the pi extension said (checks.jsonl, where
#   there was one) and the two files the task gives as the attempt left them.
#   Absolute paths of the machine are replaced by $PROJECT, $SWITCH, $WORK
#   and $HOME.
set -euo pipefail
run=$(cd "$1" && pwd); name=$2; shift 2
arms=("$@")
here=$(cd "$(dirname "$0")" && pwd)
resync="$here/../resync-sessions"
dest="$here/$name"
[ ! -e "$dest" ] || { echo "$dest exists" >&2; exit 2; }
switch=${OPAM_SWITCH_PREFIX_OF_TRIAL:-$HOME/.local/share/resync/poker-5.5.2/opam/pi}
auth=packages/universal-reason-react/auth
middleware=packages/reason-realtime/dream-middleware
clean() {
  sed -e "s#$run/block[0-9]*/[a-z_]*/project#\$PROJECT#g" \
      -e "s#$(dirname "$run")/[a-z0-9_-]*/block[0-9]*/[a-z_/]*/project#\$PROJECT#g" -e "s#$switch#\$SWITCH#g" \
      -e "s#$(dirname "$run")#\$WORK#g" -e "s#$(dirname "$(dirname "$run")")#\$WORK/..#g" -e "s#$HOME#\$HOME#g"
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
  mkdir -p "$out/final"
  clean < "$d/grade.txt" > "$out/grade.txt"
  clean < "$d/versions.txt" > "$out/versions.txt"
  cp "$d/phases.json" "$out/phases.json"
  cp "$d/start" "$out/start"
  jq -r -s -f "$resync/calls.jq" "$d/summary.jsonl" | clean > "$out/calls.tsv"
  clean < "$d/agent.patch" > "$out/agent.patch"
  jq -c -f "$resync/sent.jq" "$d/events.jsonl" | clean > "$out/sent.jsonl"
  jq -c -s -f "$here/outcomes.jq" "$d/summary.jsonl" > "$out/outcomes.first"
  jq -c -n --slurpfile sent "$out/sent.jsonl" --slurpfile outcomes "$out/outcomes.first" -f "$here/put-calls.jq" > "$out/outcomes.jsonl"
  rm -f "$out/outcomes.first"
  # How each call of put ended, by what put itself said: the status of a
  # shell command is that of its last part, which is often not put.
  jq -c -s -f "$here/puts.jq" "$d/events.jsonl" > "$out/puts.jsonl"
  [ -s "$out/puts.jsonl" ] || rm -f "$out/puts.jsonl"
  # And what each check by the extension said, where the session had one.
  jq -c -s -f "$here/checks.jq" "$d/events.jsonl" | clean > "$out/checks.jsonl"
  [ -s "$out/checks.jsonl" ] || rm -f "$out/checks.jsonl"
  for file in "$auth/dream/AuthSession.rei" "$auth/dream/AuthSession.mli" "$middleware/src/server_builder.mli"; do
    [ ! -f "$d/project/$file" ] || cp "$d/project/$file" "$out/final/$(basename "$file")"
  done
done
if grep -rIl -e "$HOME" -e "$(dirname "$run")" "$dest" | head -n 5 | grep .; then
  echo 'absolute paths left in the files above' >&2; exit 1
fi
# The summary is made from the archive, so that the archive reproduces it.
# Where the tokens went is then counted on shortened paths. Everything else
# has to be what the run itself gives.
bash "$here/results.sh" "$dest" "${arms[@]}" > "$dest/results.json"
bash "$here/results.sh" "$run" "${arms[@]}" | jq -S 'del(.by_arm[].where_the_tokens_went, .blocks[].arms[].where_the_tokens_went)' > "$dest/.check.json"
jq -S 'del(.by_arm[].where_the_tokens_went, .blocks[].arms[].where_the_tokens_went)' "$dest/results.json" | cmp -s - "$dest/.check.json" \
  || { echo 'the archive does not give the summary of the run' >&2; exit 1; }
rm -f "$dest/.check.json"
du -sh "$dest" | cut -f1
