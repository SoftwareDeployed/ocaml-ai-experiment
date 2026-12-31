The pi package is a commit of its own, with the files of the package and no
others. The next one follows on what is published.

  $ export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
  $ mkdir -p project/bin project/pi-extension project/experiments && cd project && git init -q .
  $ for f in package.json dune-project README.md bin/a.ml pi-extension/a.ts experiments/b.ml; do echo $f > $f; done && echo _build_pi/ > .gitignore
  $ git add . && git commit -q -m first && short() { sed 's/[0-9a-f]\{40\}/COMMIT/'; }
  $ ocamlrun ../../../bin/package.bc | short
  git:github.com/SoftwareDeployed/ocaml-ai-experiment@COMMIT
  $ git ls-tree -r --name-only pi && git log --format=%s pi | short
  .gitignore
  bin/a.ml
  dune-project
  package.json
  pi-extension/a.ts
  The pi package of COMMIT
  $ git update-ref refs/remotes/origin/pi pi && ocamlrun ../../../bin/package.bc HEAD | short && git rev-list --count pi
  git:github.com/SoftwareDeployed/ocaml-ai-experiment@COMMIT
  2
  $ ocamlrun ../../../bin/package.bc nothing 2> /dev/null
  [1]

A commit that lacks a part of the package makes none.

  $ git rm -q package.json && git commit -q -m second && ocamlrun ../../../bin/package.bc > said 2>&1; echo "exit $?" && short < said && git rev-list --count pi
  exit 1
  package: COMMIT has no package.json
  2
