#!/bin/sh
# Run the archived OCaml solutions on the same two exports. No agent or grader.
set -eu
src=experiments/reconcile
usage() {
    echo 'Usage: ./ocai demo reconcile [both|plain|ocai] [INVOICES.csv PAYMENTS.csv]'
}
mode=both
case ${1:-} in
    -h|--help) usage; exit 0 ;;
    both|plain|ocai) mode=$1; shift ;;
esac
case $# in
    0) set -- "$src/sample/invoices.csv" "$src/sample/payments.csv" ;;
    2) ;;
    *) usage >&2; exit 2 ;;
esac
for path in "$@"; do
    if [ ! -f "$path" ] || [ ! -r "$path" ]; then
        echo "ocai: not a readable CSV file: $path" >&2
        exit 1
    fi
done

case $mode in
    plain) exec dune exec "$src/plain.exe" -- "$@" ;;
    ocai) exec dune exec "$src/with_ocai.exe" -- "$@" ;;
esac

# Hold both reports until the programs have exited successfully and agree.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
dune exec "$src/plain.exe" -- "$@" > "$tmp/plain.csv"
dune exec "$src/with_ocai.exe" -- "$@" > "$tmp/ocai.csv"
if ! cmp -s "$tmp/plain.csv" "$tmp/ocai.csv"; then
    echo 'ocai: the two reconciliation reports differ; run plain and ocai separately' >&2
    exit 1
fi
cat "$tmp/plain.csv"
