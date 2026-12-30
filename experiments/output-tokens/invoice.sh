#!/bin/bash
# One clean-context attempt at the invoice task of ../reconcile: one OCaml
# file against two supplied modules, returned as text and graded by 48 hidden
# reports. Usage: invoice.sh SNAP OUT ARM [LIMIT_SECONDS]
#   SNAP is a directory written by invoice-snapshot.sh. ARM is one of
#     ocai   the CLI and the summary that ./ocai sync generates, as the
#            enhanced arm of ../reconcile
#     less   the same, with the section on writing less (./ocai sync --less)
#   The request is the one the runner of ../reconcile sends to its enhanced
#   arm, with the project instructions of this attempt, and the agent has
#   that runner's tools: read, bash and ls.
# TRIAL_CHECK tests the harness without calling a model:
#   answer:FILE   take FILE as the last message of the agent
#   finish        summarize and grade an attempt in OUT/ARM whose session ran
#                 and whose grading did not; nothing of the session is redone
# Environment: OCAI_SWITCH_BIN (bin directory of the OCaml 5.3 switch that
#   builds this repository), TRIAL_MODEL.
# Needs jq and bc.
set -euo pipefail
snap=$(cd "$1" && pwd); out=$2; arm=$3; limit=${4:-240}
OCAI_SWITCH_BIN=${OCAI_SWITCH_BIN:-$HOME/.cache/ocaml-ai-experiment/opam/ocai/bin}
model=${TRIAL_MODEL:-openai-codex/gpt-6.3-astra}
check=${TRIAL_CHECK:-}
cli="$snap/cli"
inputs="$cli/experiments/reconcile"
# The summaries of the events come with this script: in a run, from the
# snapshot it is started from.
events="$(cd "$(dirname "$0")" && pwd)/../resync-sessions"
benchmark="$cli/_build/default/experiments/reconcile/benchmark.exe"
case $arm in
  ocai) section= ;;
  less) section=--less ;;
  *) echo "unknown arm: $arm" >&2; exit 2 ;;
esac
mkdir -p "$out"
run=$(cd "$out" && pwd)/$arm
project="$run/project"
if [ "$check" = finish ]; then
  [ -s "$run/events.jsonl" ] && [ -d "$project" ] && [ -s "$run/before.sha256" ] || { echo "$run has no session to finish" >&2; exit 2; }
  ! grep -q '^RESULT' "$run/grade.txt" 2>/dev/null || { echo "$run is graded" >&2; exit 2; }
else
  [ ! -e "$run" ] || { echo "$run exists" >&2; exit 2; }
  mkdir -p "$run"
fi

toolchain() { ( export PATH="$OCAI_SWITCH_BIN:$PATH" CAML_LD_LIBRARY_PATH="${OCAI_SWITCH_BIN%/bin}/lib/stublibs" DUNE_CACHE=disabled DUNE_PROFILE=dev; "$@" ); }
# The files of a directory with their hashes, build output left out.
listing() { ( cd "$1" && find . -name _build -prune -o ! -type d -print0 | sort -z | xargs -0 sha256sum ); }

if [ "$check" != finish ]; then
  # Untimed setup, as the runner does it: the starter, the CLI installed in it,
  # and the summary written by the operator's build, so that the installed CLI
  # is still unbuilt when the agent starts.
  cp -R "$inputs/documented" "$project"
  ( cd "$cli" && toolchain ./ocai bootstrap "$project" ) > "$run/setup.log" 2>&1
  # shellcheck disable=SC2086
  ( cd "$project" && toolchain "$cli/_build/default/bin/ocai.exe" sync $section ) >> "$run/setup.log" 2>&1
  ( cd "$cli" && "$benchmark" request ocai "$project/AGENTS.md" ) > "$run/request"
  listing "$project" > "$run/before.sha256"
  { echo "commit $(cat "$snap/commit")"; echo "inputs $(sha256sum < "$snap/inputs.sha256" | cut -d' ' -f1)"
    echo "request $(sha256sum < "$run/request" | cut -d' ' -f1)"; echo "model $model"; echo "limit $limit"; } > "$run/versions.txt"

  drop=()
  for name in $(compgen -e); do
    case $name in
      PI_SESSION_*|PI_IDE_*|PI_NVIM_*|NVIM*|OLDPWD|PI_TERMINAL_MUX|VIM|VIMRUNTIME|DUNE_BUILD_DIR|DUNE_SOURCEROOT|TRIAL_*)
        drop+=(-u "$name") ;;
    esac
  done

  date +%s.%N > "$run/start"
  case $check in
    answer:*) cp "${check#answer:}" "$run/answer.txt" ;;
    '')
      ( cd "$project"
        toolchain env "${drop[@]}" timeout "$limit" pi --print --mode json --no-session --no-context-files \
          --no-skills --no-mcp --no-extensions --offline --tools read,bash,ls \
          --model "$model" --thinking medium < "$run/request" ) \
        | jq -c '. + {_t: now}' > "$run/events.jsonl" || echo "agent pipeline exit $?" > "$run/agent-exit" ;;
    *) echo "unknown TRIAL_CHECK: $check" >&2; exit 2 ;;
  esac
  date +%s.%N > "$run/end"
fi

session='not run'
if [ -s "$run/events.jsonl" ]; then
  jq -c -s --arg start "$(cat "$run/start")" -f "$events/summary.jq" "$run/events.jsonl" > "$run/summary.jsonl"
  jq -c -s -f "$events/phases.jq" "$run/summary.jsonl" > "$run/phases.json"
  # The last message of the agent is its answer.
  jq -r -s '[ .[] | select(.type == "message_end" and .message.role == "assistant") ] | last
            | [ .message.content[]? | select(.type == "text") | .text ] | join("")' "$run/events.jsonl" > "$run/answer.txt"
  # A session of its own, not continued from another, whose one prompt is the request.
  session=no
  if jq -e -s --rawfile request "$run/request" '
       def trim: gsub("\\A\\s+|\\s+\\z"; "");
       [ .[] | select(.type == "message_end" and .message.role == "user") ] as $prompts
       | .[0].type == "session" and (.[0].parentSession // null) == null and ($prompts | length) == 1
         and ($prompts[0].message.content
              | if type == "string" then . else map(select(.type == "text") | .text) | join("") end | trim) == ($request | trim)' \
       "$run/events.jsonl" > /dev/null; then session=yes; fi
fi

{
  status=pass
  echo "session of its own with the request as its one prompt: $session"
  [ "$session" != no ] || status=fail
  if [ -f "$run/answer.txt" ] && ( cd "$cli" && "$benchmark" answer ) < "$run/answer.txt" > "$run/main.ml" 2> "$run/answer.err"; then
    echo "answer: one program"
  else
    echo "answer: $(head -n 1 "$run/answer.err" 2>/dev/null || echo none)"; status=fail; rm -f "$run/main.ml"
  fi
  listing "$project" > "$run/after.sha256"
  if cmp -s "$run/before.sha256" "$run/after.sha256"; then echo "project: unchanged"; else echo "project: CHANGED"; status=fail; fi
  if [ -f "$run/main.ml" ]; then
    # Built in a fresh copy of the starter, never in the project of the agent.
    rm -rf "$run/build"
    cp -R "$inputs/documented" "$run/build"
    cp "$run/main.ml" "$run/build/main.ml"
    if ( cd "$run/build" && toolchain dune build --root . main.exe ) > "$run/build.log" 2>&1; then
      echo "build: ok"
      if report=$( cd "$cli" && toolchain "$benchmark" grade "$run/build/_build/default/main.exe" 2>&1 ); then echo "reports: $report"
      else echo "reports: $report"; status=fail; fi
    else
      echo "build: FAILED"; status=fail
    fi
    echo "program: $("$cli/_build/default/bin/tokens.exe" "$run/main.ml" 2>/dev/null || echo '?') tokens, $(grep -c '' "$run/main.ml") lines"
  fi
  echo "RESULT $status"
} > "$run/grade.txt"
wall=$(echo "$(cat "$run/end") - $(cat "$run/start")" | bc)
echo "=== $arm: wall $wall s; $(tail -n 1 "$run/grade.txt")"
cat "$run/grade.txt"
