---
name: ocai
description: Use the repository's ocai CLI to inspect declared OCaml interfaces, check edits with Dune, and run tests.
---

Work from the repository root. Use the smallest command that answers your question:

- `./ocai map [DIR]` lists public symbols declared in `.mli` files.
- `./ocai show MODULE[.symbol] [DIR]` prints a declared signature. For example, run `./ocai show User_service.register example/lib`.
- `./ocai check` runs `dune build @check`.
- `./ocai test` runs `dune runtest example/test`.
- `./ocai verify` runs `dune build @all && dune runtest`.

Start with `map` and `show` to identify the public contract. Read the relevant implementation and tests before editing. Interface lookup uses the OCaml parser on `.mli` files, not type inference or reference search. Use ordinary file search for callers and direct Dune commands for other targets.

Keep changes within the task's scope. Check the first relevant diagnostic, fix it, then rerun the failing command. Run the relevant tests and verify before handoff when possible. Report what ran, failures, and any skipped checks.
