---
name: ocai
description: Use the repository's ocai CLI to inspect OCaml interfaces, query types, definitions, project occurrences and holes with Merlin, check edits with Dune, and run tests.
---

Work from the repository root. Use the smallest command that answers your question:

- `./ocai map [DIR]` lists public symbols declared in `.mli` files.
- `./ocai show MODULE[.symbol] [DIR]` prints a declared signature. For example, run `./ocai show User_service.register example/lib`.
- `./ocai type FILE LINE:COL` prints the innermost enclosing type.
- `./ocai definition FILE LINE:COL` locates a name's implementation. Query a use, e.g. `./ocai definition example/lib/user_service.ml 35:22` for `User.create`.
- `./ocai refs FILE LINE:COL` builds `@ocaml-index` and lists project occurrences, including definitions and declarations. Try `./ocai refs example/lib/user_service.ml 31:5` for `register`.
- `./ocai holes FILE` lists expected types for expression holes (`_`), not wildcard patterns. No output means Merlin reported no holes.
- `./ocai check` runs `dune build @check`.
- `./ocai test` runs `dune runtest example/test`.
- `./ocai verify` runs `dune build @all && dune runtest`.

Start with `map` and `show` to identify the public contract. Read the relevant implementation and tests before editing. Only `map` and `show` use the interface parser. The four Merlin commands read saved files and require Python 3 and Merlin. Positions use **1-based lines and 0-based byte columns**. Run `./ocai check` first to build dependencies; after inserting a hole, query it before rebuilding. `refs` requires ocaml-index and a buildable project. If the index cannot build, use file search for potential callers and verify them after fixing the build.

Keep changes within the task's scope. Check the first relevant diagnostic, fix it, then rerun the failing command. Run the relevant tests and verify before handoff when possible. Report what ran, failures, and any skipped checks.
