#!/bin/bash
# The long forms that a lint for tokens would name, in the .re and .ml files
# that archived attempts created: every line of such a file is the attempt's
# own. A search by five regular expressions. It prints each match with its
# attempt, to be read, since a pattern cannot tell whether the short form
# would mean the same, and then how often each pattern matched.
# Usage: long-forms.sh RUN...   (archives beside this script, as archive.sh
#   writes them: RUN/blockN/ARM/agent.patch)
# Needs perl.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ "$#" -gt 0 ] || { echo 'Usage: long-forms.sh RUN...' >&2; exit 2; }
matches=$(
  for run in "$@"; do
    for patch in "$here/$run"/block*/*/agent.patch; do
      attempt=${patch#"$here/"}; attempt=${attempt%/agent.patch}
      awk '/^diff --git /{source = ($0 ~ /[.](re|ml)$/); on = 0}
           /^--- /{on = (source && $0 == "--- /dev/null")}
           on && /^[+]/ && !/^[+][+][+]/ {print substr($0, 2)}' "$patch" \
        | ATTEMPT=$attempt perl -0ne '
            my $id = qr/[a-z_][A-Za-z0-9_\x27]*/;
            my @rules = (
              # x => switch (x) { ... } and fun x -> match x with ...: function
              ["a function that only matches on its argument",
               qr/\b($id)\s*=>\s*switch\s*\(\s*\1\s*\)|\bfun\s+($id)\s*->\s*match\s+\2\s+with\b/],
              # ~a=a and ~a:a as a whole argument: ~a
              ["a label that repeats its name", qr/~($id)\s*[=:]\s*\1\s*(?=[,)])/],
              # {a: a} and { a = a }: {a}
              ["a record field that repeats its name", qr/[{,;]\s*($id)\s*[:=]\s*\1\s*[,;}]/],
              # Lwt.bind(a, f) and Lwt.map(f, a): >>= and >|=, or let*
              ["Lwt.bind or Lwt.map written out", qr/\bLwt\.(?:bind|map)\b/],
              # x => f(a, x) and (fun x -> f a x) where the call is the whole body,
              # not a case of a switch: f(a), or f
              ["a lambda that only passes its argument on",
               qr/(?<![|] )(?<![|])\b($id)\s*=>\s*[A-Za-z_.]+\((?:[^()]*,\s*)?\1\s*\)\s*(?=[,);\]])|\bfun\s+($id)\s*->\s*(?!match\b|if\b|let\b|function\b|fun\b)[A-Za-z_.]+(?:\s+[^()\s]+)*\s+\2\s*\)/],
            );
            for my $rule (@rules) {
              my ($name, $rx) = @$rule;
              while (/$rx/g) { my $m = $&; $m =~ s/\s+/ /g; print "$name\t$ENV{ATTEMPT}\t$m\n" }
            }'
    done
  done | sort)
[ -z "$matches" ] || printf '%s\n' "$matches"
echo
echo 'Matches of each pattern, and the attempts they are in:'
for name in 'a function that only matches on its argument' 'a label that repeats its name' 'a record field that repeats its name' \
            'Lwt.bind or Lwt.map written out' 'a lambda that only passes its argument on'; do
  printf '%4d in %2d  %s\n' "$(printf '%s\n' "$matches" | grep -c "^$name	" || true)" \
    "$(printf '%s\n' "$matches" | grep "^$name	" | cut -f2 | sort -u | grep -c . || true)" "$name"
done
