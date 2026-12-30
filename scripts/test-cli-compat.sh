#!/bin/sh
# Build the CLI as ./ocai bootstrap installs it and run its Cram tests with the
# toolchain on PATH, in a temporary copy. The copy is what lands in projects
# that use another compiler than this repository does.
set -eu
repo=$PWD
[ -f "$repo/bin/consumer.dune" ] || { echo 'Run from the repository root' >&2; exit 2; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
cp "$repo/bin/after.ml" "$repo/bin/ocai.ml" "$repo/bin/merlin_query.ml" "$work/bin/"
cp "$repo/bin/consumer.dune" "$work/bin/dune"
cp -R "$repo/test" "$work/test"
# Tests of tools that are not installed.
rm -rf "$work/test/dev"
echo '(lang dune 3.12)' > "$work/dune-project"
cd "$work"
export DUNE_CACHE=disabled
dune build ./bin/ocai.exe ./bin/ocai.bc
dune test test
printf 'Installed CLI builds and passes its tests on OCaml %s.\n' "$(ocamlc -version)"
