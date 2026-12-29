#!/bin/sh
# Exercise an installed copy, not this repository's own Dune targets.
set -eu
repo=$PWD
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Neither installing nor running the customer CLI should invoke Python.
mkdir "$work/block"
printf '%s\n' '#!/bin/sh' 'echo "Unexpected Python invocation" >&2' 'exit 99' > "$work/block/python3"
chmod +x "$work/block/python3"
ln -s python3 "$work/block/python"
export PATH="$work/block:$PATH"
app="$work/other project"
mkdir -p "$app/lib" "$app/.agents/skills/local"
cd "$app"
echo 'Local policy' > AGENTS.md
echo 'Other skill' > .agents/skills/local/SKILL.md
echo '(lang dune 3.12)' > dune-project
# The library label is not a public module when wrapping is disabled.
printf '%s\n' '(library (name counters) (wrapped false) (modules counter))' \
    '(test (name run) (modules run) (libraries counters))' > lib/dune
echo 'val next : int -> int' > lib/counter.mli
echo 'let next n = n + 1' > lib/counter.ml
echo 'let () = assert (Counter.next 4 = 5)' > lib/run.ml

"$repo/ocai" bootstrap .
skill=.agents/skills/ocai/SKILL.md
grep -qx 'name: ocai' "$skill"
if grep -Ei 'ocai-improve|self-improv|experiment|Switchyard|selftest|example/' "$skill"; then
    echo 'Repository-specific guidance leaked into the project' >&2; exit 1
fi
test ! -e .agents/skills/ocai-improve
test "$(cat AGENTS.md)" = 'Local policy'
test "$(cat .agents/skills/local/SKILL.md)" = 'Other skill'
test "$(./ocai map lib)" = 'Counter (lib/counter.mli)  val next'
# One call covers the listing, build files, interfaces and the test entry point.
brief=$(./ocai brief)
for line in '== dune-project' '== lib/dune' '== lib/counter.mli' 'val next : int -> int' \
    '== lib/run.ml' '(library (name counters) (wrapped false) (modules counter))'; do
    printf '%s\n' "$brief" | grep -Fxq -- "$line" || { echo "brief lacks: $line" >&2; exit 1; }
done
if printf '%s\n' "$brief" | grep -Eq 'let next n|AGENTS|Local policy|agents/|Other skill'; then
    echo 'brief printed a hidden implementation, instructions or skill files' >&2; exit 1
fi
# A cold CLI lookup must not need a native link or build the user's app.
test -f .agents/skills/ocai/_build/default/bin/ocai.bc
test ! -f .agents/skills/ocai/_build/default/bin/ocai.exe
test ! -f .agents/skills/ocai/_build/default/bin/merlin_query.bc
test ! -e .agents/skills/ocai/merlin_query.py
test ! -e _build
test "$(./ocai show Counter.next)" = 'val next : int -> int'
test "$(./ocai show Counter,Counter.next lib)" = '(* Counter: lib/counter.mli *)
val next : int -> int
(* Counter.next: lib/counter.mli *)
val next : int -> int'
if ./ocai show Counters lib 2>"$work/error"; then
    echo 'Unexpected interface for an unwrapped library name' >&2; exit 1
fi
grep -Fq 'ocai: unknown module: Counters.' "$work/error"
# Resolve the installed OCaml API, not one assumed from a newer release.
grep -Fq '$(ocamlc -where)' "$skill"
stdlib=$(ocamlc -where)
./ocai show In_channel.input_line "$stdlib" | grep -Fq 'val input_line : t -> string option'
./ocai check
test "$(./ocai type lib/counter.ml 1:5)" = 'int -> int'
test "$(./ocai definition lib/run.ml 1:26)" = 'lib/counter.ml:1:4'
refs=$(./ocai refs lib/counter.ml 1:5)
printf '%s\n' "$refs" | grep -q '^lib/run.ml:'
empty=$(./ocai holes lib/counter.ml)
test -z "$empty"
printf '(* é *) let x : int = _\r\n' > 'with hole.ml'
holes=$(./ocai holes "$app/with hole.ml")
test "$holes" = 'with hole.ml:1:23: int'
for pos in 0:1 1:-1 1:25 3:0 1:1:1; do
    status=0
    ./ocai type 'with hole.ml' "$pos" 2>"$work/error" || status=$?
    test "$status" -eq 2
    grep -Eq 'position outside file|expected LINE:COL' "$work/error"
done
rm 'with hole.ml'
./ocai test
./ocai verify
# The lint reads syntax only. The opt-in summary keeps local instructions, and
# verify fails while it is stale.
lint=$(./ocai lint lib) && { echo 'lint accepted an undocumented value' >&2; exit 1; }
test "$lint" = 'lib/counter.mli:1: Counter.next has no documentation.'
./ocai sync
test "$(sed -n '1p' AGENTS.md)" = 'Local policy'
grep -Fxq 'val next : int -> int' AGENTS.md
grep -Fq '`./ocai lint` reports 1 finding' AGENTS.md
./ocai verify
printf '%s\n' '(** The successor. Never raises. *)' 'val next : int -> int' > lib/counter.mli
if ./ocai verify 2>"$work/error"; then
    echo 'verify accepted a stale summary' >&2; exit 1
fi
grep -Fq 'AGENTS.md is out of date; run ./ocai sync' "$work/error"
./ocai sync
./ocai verify
grep -Fq '`./ocai lint` is clean' AGENTS.md
test "$(grep -c 'BEGIN ocai sync' AGENTS.md)" = 1
test "$(./ocai lint lib)" = 'ocai lint: 1 interface, no findings'
"$repo/ocai" bootstrap "$app"

# Refuse conflicts before installing anything; do not follow a shared skills link.
reject() {
    if "$repo/ocai" bootstrap "$1" 2>/dev/null; then
        echo "Unexpectedly installed over a conflict in $1" >&2; exit 1
    fi
}
# A file that is still what an earlier version installed is brought up to date.
manifest=.agents/skills/ocai/.installed
grep -q "  $skill\$" "$manifest"
cp "$skill" "$work/current-skill"
echo 'Text of an older release' >> "$skill"
older=$(md5sum < "$skill" | cut -d' ' -f1)
grep -v "  $skill\$" "$manifest" > "$work/manifest"
printf '%s  %s\n' "$older" "$skill" >> "$work/manifest"
cp "$work/manifest" "$manifest"
"$repo/ocai" bootstrap .
cmp "$skill" "$work/current-skill"
test ! -e "$skill.ocai-new"
"$repo/ocai" bootstrap .
test "$(./ocai map lib)" = 'Counter (lib/counter.mli)  val next'
# The same for the launcher, which has to stay executable.
echo '# older launcher' >> ocai
older=$(md5sum < ocai | cut -d' ' -f1)
grep -v '  ocai$' "$manifest" > "$work/manifest"
printf '%s  %s\n' "$older" ocai >> "$work/manifest"
cp "$work/manifest" "$manifest"
"$repo/ocai" bootstrap .
cmp ocai "$repo/consumer/ocai" && test -x ocai
# An edit made after installing is never overwritten, and neither is a copy
# from before installations were recorded.
echo 'Local edit' >> "$skill"
reject .
grep -qx 'Local edit' "$skill"
if "$repo/ocai" bootstrap . 2>"$work/error"; then exit 1; fi
grep -Fq 'To reinstall, remove' "$work/error"
cp "$work/current-skill" "$skill"
mv "$manifest" "$work/manifest"
echo 'Unrecorded older text' >> "$skill"
reject .
grep -qx 'Unrecorded older text' "$skill"
cp "$work/current-skill" "$skill"
"$repo/ocai" bootstrap .
test -f "$manifest"
echo 'Local edit' >> "$skill"
reject .
grep -qx 'Local edit' "$skill"
mkdir "$work/conflict"
echo 'Unrelated command' > "$work/conflict/ocai"
reject "$work/conflict"
test ! -e "$work/conflict/.agents"
mkdir "$work/linked" "$work/shared"
ln -s "$work/shared" "$work/linked/.agents"
reject "$work/linked"
test ! -e "$work/linked/ocai" && test ! -e "$work/shared/skills"
ln -s "$work/shared" "$work/project-link"
reject "$work/project-link/"
test ! -e "$work/shared/.agents"
ln -s missing "$work/shared/ocai"
reject "$work/shared"
test ! -e "$work/shared/.agents"
# The application fixture stays identical; only the enhanced arm gets tools.
cd "$repo"
TMPDIR="$work" sh experiments/prepare.sh >/dev/null
set -- "$work"/ocai-pair.*
pair=$1
diff -r "$pair/start" "$pair/baseline"
for item in ocai .agents skills scripts bin test; do
    test ! -e "$pair/start/$item"
done
diff -r "$pair/start/example" "$pair/enhanced/example"
test -x "$pair/enhanced/ocai"
test -f "$pair/enhanced/$skill"
printf 'Verified standalone installation, project queries, conflicts and trial setup.\n'
