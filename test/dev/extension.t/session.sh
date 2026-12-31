#!/bin/sh
# One session of pi in the current directory, with the extension and with a
# model that follows the script on standard input (scripted.ts). It needs no
# model and no network. Prints the tool results as the model was given them,
# without the sentence in which pi's own write and edit say how they ended,
# since that is pi's to change.
# A session that has not ended after 20 seconds is ended, and that is said: no
# session here has a reason to take a quarter of that, and the check's own limit
# is 120.
# Usage: session.sh FEATURES [codemode|staged|blind|forced]... < SCRIPT.json
#   FEATURES is the value of OCAI_PI, or - to leave it unset. Their program is
#   then the ./ocai of the project. With project instead, the session has what
#   the project's .pi/settings.json installs, as pi finds it, and builds its
#   program. With codemode it has pi's tool of that name too, whose scripts can
#   call the others, with staged a `write` and an `edit` that only propose, and
#   the tools of an editor (staged.ts), with blind the same but for the one that
#   reads a proposal. With forced an extension that is loaded before has replaced
#   the whole prompt (forced.ts).
#   An empty list in the script ends an answer, and the next prompt follows.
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
case $1 in -|project) unset OCAI_PI ;; *) export OCAI_PI="$1" ;; esac
case $1 in project) unset OCAI_PROGRAM ;; *) export OCAI_PROGRAM=./ocai ;; esac
tools=read,bash,edit,write
case $1 in *put*|-|project) tools=$tools,put ;; esac
features=$1; shift
if [ "$features" = project ]; then extension=--approve; else extension="--no-extensions -e $here/../../../pi-extension/ocai.ts"; fi
for with in "$@"; do
  shift
  case $with in
    codemode) tools=$tools,codemode; set -- "$@" -e builtin:codemode ;;
    staged) tools=$tools,accept,read_ide_draft; set -- "$@" -e "$here/staged.ts" ;;
    blind) tools=$tools,accept; set -- "$@" -e "$here/staged.ts" ;;
    forced) extension="--no-extensions -e $here/forced.ts${extension#--no-extensions}" ;;
  esac
done
next=
case $(cat "$work/script.json") in *'[]'*) next='Go on.' ;; esac
status=0
PI_CODING_AGENT_DIR="$work/agent" SCRIPT="$work/script.json" SEEN="$work/seen" \
  timeout --foreground -k 1 20 \
  pi --print --no-session --no-context-files --no-skills --no-mcp --offline $extension "$@" -e "$here/scripted.ts" \
    --tools "$tools" --model scripted/script 'Follow the script.' ${next:+"$next"} < /dev/null > "$work/out" 2>&1 || status=$?
case $status in
  0) ;;
  124|137) echo "the session with $features did not end"; exit 1 ;;
  *) cat "$work/out"; exit 1 ;;
esac
grep -v '^Done\.$' "$work/out" || true
grep -v -e '^  Successfully ' -e '^  Could not find ' "$work/seen" || true
