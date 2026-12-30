#!/bin/bash
# Run one arm from two snapshots in alternation, to tell a change of the
# tooling from a change of the day.
# Usage: control.sh OLD_SNAP NEW_SNAP OUT FIRST LAST LIMIT_SECONDS ARM
#   Each snapshot runs its own trial.sh. Attempts go to OUT/blockN/old/ARM
#   and OUT/blockN/new/ARM; odd blocks run the old snapshot first.
set -uo pipefail
old=$1; new=$2; out=$3; first=$4; last=$5; limit=$6; arm=$7
for i in $(seq "$first" "$last"); do
  if [ $((i % 2)) -eq 1 ]; then order='old new'; else order='new old'; fi
  echo "##### block $i: $order"
  for which in $order; do
    if [ "$which" = old ]; then snap=$old; else snap=$new; fi
    bash "$snap/cli/experiments/resync-sessions/trial.sh" "$snap" "$out/block$i/$which" "$arm" "$limit" || echo "block $i $which: harness exit $?"
  done
done
