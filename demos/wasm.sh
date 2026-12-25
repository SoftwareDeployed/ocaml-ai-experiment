#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dune build --profile demos demos/bridge/bridge.bc
mkdir -p demos/dist/web
wasm_of_ocaml --effects=cps -o demos/dist/web/switchyard.js _build/default/demos/bridge/bridge.bc
cp demos/bridge/index.html demos/dist/web/
echo 'Serve with python3 -m http.server 8080 --bind 127.0.0.1 --directory demos/dist/web'
