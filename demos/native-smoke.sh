#!/bin/sh
# Check the same registered callback as both native shells, without an SDK.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sh demos/native-object.sh host "$work/switchyard.o"
runtime=$(ocamlopt -where)
cc -I"$runtime" demos/native/smoke.c "$work/switchyard.o" "$runtime/libasmrun.a" \
    -lm -lpthread -ldl -o "$work/smoke"
"$work/smoke" > "$work/frames.rgba"
if [ "$#" -eq 1 ]; then cp "$work/frames.rgba" "$1"; fi
echo 'Native callback: rendered, toggled step-free mode and restored the original frame.'
