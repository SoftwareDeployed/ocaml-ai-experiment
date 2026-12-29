#!/bin/bash
# Freeze every input of the Resync sessions trial in one directory, so each
# arm of each pair gets the same task, grader and CLI.
# Usage: snapshot.sh SNAP COMMIT
#   COMMIT is a commit of this repository. Its CLI is what the ocai arm
#   installs, and its copy of this directory supplies the task and the suites.
# Environment: RESYNC_ENV (script to source for the Resync toolchain),
#   RESYNC_NODE_MODULES (an installed node_modules of Resync, for tilia),
#   OCAI_SWITCH_BIN (bin directory of the OCaml 5.3 switch that builds this
#   repository).
set -euo pipefail
snap=$1; commit=$2
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
RESYNC_ENV=${RESYNC_ENV:-$HOME/.local/share/resync/poker-5.5.2/env.sh}
RESYNC_NODE_MODULES=${RESYNC_NODE_MODULES:-$HOME/projects/resync-auth/node_modules}
OCAI_SWITCH_BIN=${OCAI_SWITCH_BIN:-$HOME/.cache/ocaml-ai-experiment/opam/ocai/bin}
[ ! -e "$snap" ] || { echo "$snap exists" >&2; exit 2; }
mkdir -p "$snap/cli" "$snap/tool"

git -C "$repo" rev-parse "$commit^{commit}" > "$snap/commit"
git -C "$repo" archive "$(cat "$snap/commit")" | tar -x -C "$snap/cli"
inputs="$snap/cli/experiments/resync-sessions"
cp "$inputs/base" "$inputs/task.md" "$inputs/reference.patch" "$inputs/summary.jq" "$inputs/phases.jq" "$snap/"
cp -R "$inputs/acceptance-native" "$inputs/acceptance-js" "$snap/"

# One installed copy of the CLI, built with the Resync toolchain, for the
# grader's lint. The arms get their own copy from the same commit.
(
  export PATH="$OCAI_SWITCH_BIN:$PATH" CAML_LD_LIBRARY_PATH="${OCAI_SWITCH_BIN%/bin}/lib/stublibs" DUNE_CACHE=disabled
  cd "$snap/cli" && ./ocai bootstrap "$snap/tool"
)
( . "$RESYNC_ENV"; cd "$snap/tool"; echo '(lang dune 3.12)' > dune-project; echo 'val x : int' > x.mli; ./ocai map . > /dev/null )
test -f "$snap/tool/.agents/skills/ocai/_build/default/bin/ocai.bc"

# The one npm package the browser build of Auth imports when Node loads it.
cp -RL "$RESYNC_NODE_MODULES/tilia" "$snap/tilia"
test -f "$snap/tilia/dist/index.mjs"

( cd "$snap" && sha256sum base task.md reference.patch acceptance-native/* acceptance-js/* ) > "$snap/inputs.sha256"
echo "snapshot ready at commit $(cat "$snap/commit")"
