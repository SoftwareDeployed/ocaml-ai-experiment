#!/bin/bash
# What the shell commands of a run were for, by arm, as JSON: the tokens of
# each kind that ./ocai tokens --commands sorts them into, and the difference
# between two arms within blocks, with its 95% interval, in what they spend on
# Dune and on formatters. That is what a check by the harness can take over.
# Usage: commands.sh RUN_DIR ARM_A ARM_B
#   RUN_DIR is an archive of archive.sh, or what blocks.sh wrote.
# Environment: OCAI_TOKENS, as in results.sh.
set -euo pipefail
run=$(cd "$1" && pwd); a=$2; b=$3
here=$(cd "$(dirname "$0")" && pwd)
resync="$here/../resync-sessions"
tokens=${OCAI_TOKENS:-$here/../../_build/default/bin/tokens.exe}
for arm in "$a" "$b"; do
  for d in "$run"/block*/"$arm"; do
    if [ -f "$d/sent.jsonl" ]; then sent="$d/sent.jsonl"
    else sent=$(mktemp); jq -c -f "$resync/sent.jq" "$d/events.jsonl" > "$sent"; fi
    "$tokens" --commands --json "$sent" \
      | jq -c --arg arm "$arm" --arg block "$(basename "$(dirname "$d")")" '{ $block, $arm, calls, tokens }'
    [ -f "$d/sent.jsonl" ] || rm -f "$sent"
  done
done | jq -L "$here" -s --arg a "$a" --arg b "$b" '
  include "stats";
  def upkeep: .tokens.dune + .tokens.formatters;
  . as $all
  | { by_arm: ([ $a, $b ] | map(. as $arm | [ $all[] | select(.arm == $arm) ] as $s
        | { key: $arm, value: { shell_calls_median: ([ $s[].calls ] | median),
                                dune_and_formatters: { mean: ([ $s[] | upkeep ] | mean | r(10)), each: [ $s[] | upkeep ] },
                                tokens_median: ($s[0].tokens | keys_unsorted | map(. as $k | { key: $k, value: ([ $s[].tokens[$k] ] | median) }) | from_entries) } })
      | from_entries),
      dune_and_formatters_saved:
        ([ $all | group_by(.block)[] | (map({ key: .arm, value: upkeep }) | from_entries) | .[$a] - .[$b] ] | interval) }'
