#!/bin/sh
# End-to-end checks of the agent-facing commands, not only their backends.
set -eu
for tool in dune ocamlmerlin ocaml-index python3; do
    command -v "$tool" >/dev/null || { echo "Missing $tool (see README.md)" >&2; exit 1; }
done
for skill in ocai ocai-improve; do
    path=".agents/skills/$skill/SKILL.md"
    grep -qx "name: $skill" "$path"
    grep -q "skills/$skill/SKILL.md" AGENTS.md
done

# Discover positions from ASCII source, so inserting a line doesn't break CI.
position() {
    awk -v target="$2" 'index($0, target) {print NR ":" index($0, target)-1; found=1; exit} END {if (!found) exit 1}' "$1"
}
expect() {
    if ! printf '%s\n' "$1" | grep -Fq "$2"; then
        printf 'Expected %s in:\n%s\n' "$2" "$1" >&2; exit 1
    fi
}

sh scripts/test-bootstrap.sh
sh scripts/test-simulator.sh

export DUNE_PROFILE=demos
./ocai check
api=$(./ocai show Switchyard.tap demos)
expect "$api" 'val tap : t -> int -> int -> t'
source=demos/core/switchyard.ml
pos=$(position "$source" 'tap s px py')
kind=$(./ocai type "$source" "$pos")
expect "$kind" 't -> int -> int -> t'
uses=$(./ocai refs "$source" "$pos")
for client in demos/native/entry.ml demos/bridge/bridge.ml; do
    expect "$uses" "$client:"
    at=$(position "$client" 'tap ')
    location=$(./ocai definition "$client" "$at")
    expect "$location" "$source:$pos"
done
expect "$uses" 'demos/core_test/test_transit.ml:'
# Apple controls dispatch actions rather than synthetic screen taps.
apple=demos/core/apple_screen.ml
views=$(./ocai refs "$apple" "$(position "$apple" 'view ~compact')")
expect "$views" 'demos/native/apple_entry.ml:'
updates=$(./ocai refs demos/core/trip.ml "$(position demos/core/trip.ml 'update action')")
expect "$updates" "$apple:"
expect "$updates" "$source:"
if ./ocai type "$source" 0:1 >/dev/null 2>&1; then
    echo 'Invalid line number was accepted' >&2; exit 1
fi
printf 'Verified skills, inferred type and native, browser and test references.\n'
sh demos/native-smoke.sh
