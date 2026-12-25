#!/bin/sh
# Run with a trusted copy of the grading files and a disposable trial snapshot.
set -eu
if [ "$#" -ne 1 ] || [ ! -f "$1/example/lib/user_service.ml" ]; then
    echo 'Usage: sh experiments/grade.sh TRIAL_ROOT' >&2
    exit 2
fi

# Compile against the trial's interface and source, without its build cache.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$1"/example/lib/user.mli "$1"/example/lib/user.ml \
   "$1"/example/lib/user_service.mli "$1"/example/lib/user_service.ml \
   "$(dirname "$0")/acceptance.ml" "$work/"
cd "$work"
ocamlc -o acceptance user.mli user.ml user_service.mli user_service.ml acceptance.ml
./acceptance
