#!/bin/bash
# Freeze the inputs of the invoice trial in one directory: the CLI the arms
# install, the starter, the task and its grader, all from one commit of this
# repository and built once.
# Usage: invoice-snapshot.sh SNAP COMMIT
# Environment: OCAI_SWITCH_BIN (bin directory of the OCaml 5.3 switch that
#   builds this repository).
set -euo pipefail
snap=$1; commit=$2
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
OCAI_SWITCH_BIN=${OCAI_SWITCH_BIN:-$HOME/.cache/ocaml-ai-experiment/opam/ocai/bin}
[ ! -e "$snap" ] || { echo "$snap exists" >&2; exit 2; }
mkdir -p "$snap/cli"

git -C "$repo" rev-parse "$commit^{commit}" > "$snap/commit"
git -C "$repo" archive "$(cat "$snap/commit")" | tar -x -C "$snap/cli"
(
  export PATH="$OCAI_SWITCH_BIN:$PATH" CAML_LD_LIBRARY_PATH="${OCAI_SWITCH_BIN%/bin}/lib/stublibs" DUNE_CACHE=disabled
  cd "$snap/cli" && dune build bin/ocai.exe bin/bootstrap.bc bin/tokens.exe experiments/reconcile/benchmark.exe
)
( cd "$snap/cli/experiments/reconcile" && sha256sum prompt.md grade.ml cases/batches.json documented/* ) > "$snap/inputs.sha256"
echo "snapshot ready at commit $(cat "$snap/commit")"
