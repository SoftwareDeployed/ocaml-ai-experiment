#!/bin/bash
# Run paired trials one after another, alternating which arm goes first.
# Usage: pairs.sh SNAP OUT FIRST LAST [LIMIT_SECONDS]
set -uo pipefail
snap=$1; out=$2; first=$3; last=$4; limit=${5:-1800}
here=$(cd "$(dirname "$0")" && pwd)
for i in $(seq "$first" "$last"); do
  if [ $((i % 2)) -eq 1 ]; then order='plain ocai'; else order='ocai plain'; fi
  echo "##### pair $i: $order"
  for arm in $order; do
    bash "$here/trial.sh" "$snap" "$out/pair$i" "$arm" "$limit" || echo "pair $i $arm: harness exit $?"
  done
done
