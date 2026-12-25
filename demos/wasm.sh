#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dune build --profile demos demos/bridge/bridge.bc
mkdir -p demos/dist/web
wasm_of_ocaml --effects=cps -o demos/dist/web/switchyard.js _build/default/demos/bridge/bridge.bc
cp demos/bridge/index.html demos/dist/web/
echo 'Serve demos/dist/web/ over local HTTP with application/wasm for .wasm files.'
