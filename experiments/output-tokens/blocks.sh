#!/bin/bash
# Run blocks of trials one after another: in each block every arm once, and
# the order rotates from block to block.
# Usage: blocks.sh SNAP OUT FIRST LAST LIMIT_SECONDS ARM...
#   The arms are those of ../resync-sessions/trial.sh. Each attempt goes to
#   OUT/blockN/ARM.
# Environment: TRIAL, another script for one attempt that takes the same
#   arguments, such as invoice.sh.
set -uo pipefail
snap=$1; out=$2; first=$3; last=$4; limit=$5; shift 5
arms=("$@")
here=$(cd "$(dirname "$0")" && pwd)
trial=${TRIAL:-$here/../resync-sessions/trial.sh}
for i in $(seq "$first" "$last"); do
  order=()
  for k in $(seq 0 $((${#arms[@]} - 1))); do order+=("${arms[$(((k + i - 1) % ${#arms[@]}))]}"); done
  echo "##### block $i: ${order[*]}"
  for arm in "${order[@]}"; do
    bash "$trial" "$snap" "$out/block$i" "$arm" "$limit" || echo "block $i $arm: harness exit $?"
  done
done
