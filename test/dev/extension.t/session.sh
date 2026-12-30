#!/bin/sh
# One session of pi in the current directory, with the extension and with a
# model that follows the script on standard input (scripted.ts). It needs no
# model and no network. Prints the tool results as the model was given them,
# without the sentence in which pi's own write and edit say how they ended,
# since that is pi's to change.
# Usage: session.sh FEATURES < SCRIPT.json
#   FEATURES is the value of OCAI_PI, or - to leave it unset.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/script.json"
: > "$work/seen"
# The settings and the session of whoever runs the test are not its business.
for name in $(env | sed -n 's/^\(PI_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$name"; done
# Where colours are forced, Dune forces them on the compiler too, whose messages
# then have colours in place of quotes.
unset CLICOLOR_FORCE OCAML_COLOR
if [ "$1" = - ]; then unset OCAI_PI; else export OCAI_PI="$1"; fi
tools=read,bash,edit,write
case ${OCAI_PI-put} in *put*) tools=$tools,put ;; esac
if ! PI_CODING_AGENT_DIR="$work/agent" SCRIPT="$work/script.json" SEEN="$work/seen" \
  pi --print --no-session --no-context-files --no-skills --no-mcp --no-extensions --offline \
    -e "$here/../../../pi-extension/ocai.ts" -e "$here/scripted.ts" \
    --tools "$tools" --model scripted/script 'Follow the script.' < /dev/null > "$work/out" 2>&1
then cat "$work/out"; exit 1; fi
grep -v '^Done\.$' "$work/out" || true
grep -v -e '^  Successfully ' -e '^  Could not find ' "$work/seen" || true
