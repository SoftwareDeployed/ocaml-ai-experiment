#!/bin/sh
# Materialize a pair of clean trials without Git history, cached artifacts or
# grading files. Run from the repository root with the toolchain activated.
set -eu
if [ "$#" -ne 0 ] || [ ! -f example/lib/user_service.ml ]; then
    echo 'Usage (from repository root): sh experiments/prepare.sh' >&2
    exit 2
fi

root=$(mktemp -d "${TMPDIR:-/tmp}/ocai-pair.XXXXXXXX")
mkdir "$root/start"
cp -R .gitignore dune-project ocaml_ai_experiment.opam example bin test ocai scripts skills "$root/start/"
cp -R "$root/start" "$root/baseline"
cp -R "$root/start" "$root/enhanced"
printf 'Start:    %s/start\nBaseline: %s/baseline\nEnhanced: %s/enhanced\n' "$root" "$root" "$root"
