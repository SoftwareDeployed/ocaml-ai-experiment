---
name: ocai
description: Use the repository's ocai CLI to inspect OCaml interfaces, query types, definitions, project occurrences and holes with Merlin, check edits with Dune, and run tests.
---

Work from the repository root. Implement tooling and its tests in OCaml, not in a second scripting language. Keep shell wrappers to command dispatch and build steps. Use the smallest command that answers your question:

- `./ocai brief [DIR]` is the first call for an area. It lists the Dune and OCaml sources with sizes, then prints Dune files, interfaces and modules without an interface in full, up to 8 KB. Larger interfaces are summarized by symbol; implementations behind an interface are listed only. It replaces a directory listing and several reads, each of which would cost a model turn.
- `./ocai lint [DIR]` checks that interfaces are sufficient on their own: every public value is documented, a value that can raise says so (or returns `option` or `result`), and a module behind an interface takes the file system, clock, randomness and standard streams as arguments unless it is marked `[@@@ocai.edge]`. It reads syntax, one module at a time, and follows helpers in the same file only. Run it on interfaces you add or change.
- `./ocai sync [--check] [FILE]` writes the `brief` for the current directory into a generated block in `AGENTS.md`, where agents load it without a call, and keeps the rest of the file. `--check` fails if the block is stale. The block states whether the lint is clean, so agents know when an interface can be trusted.
- `./ocai map [DIR]` lists public symbols declared in `.mli` files. Use module names from `map`, not the Dune library name. A library with `(wrapped false)` exposes its modules directly.
- `./ocai show MODULE[.symbol] [DIR]` prints a declared signature. Batch related queries with commas: `./ocai show User,User_service.register example/lib` scans the tree once.
- Check unfamiliar standard-library calls against the active compiler before using them. For example, `./ocai show In_channel.input_line "$(ocamlc -where)"` checks one signature; omit `.input_line` to see the available alternatives.
- `./ocai type FILE LINE:COL` prints the innermost enclosing type.
- `./ocai definition FILE LINE:COL` locates a name's implementation. Query a use, e.g. `./ocai definition example/lib/user_service.ml 35:22` for `User.create`.
- `./ocai refs FILE LINE:COL` builds `@ocaml-index` and lists project occurrences, including definitions and declarations. Try `./ocai refs example/lib/user_service.ml 31:5` for `register`.
- `./ocai holes FILE` lists expected types for expression holes (`_`), not wildcard patterns. No output means Merlin reported no holes.
- `./ocai check` runs `dune build @check`.
- `./ocai test` runs `dune runtest example/test`. For Switchyard, use `./ocai test demo` for routing, screen and interaction tests.
- `./ocai verify` runs `dune build @all && dune runtest`.
- `./ocai demo reconcile` runs both saved invoice CLIs on the sample, or pass `both INVOICES.csv PAYMENTS.csv` to compare local exports. This is separate from timed agent runs.
- `./ocai benchmark replay` regrades the original invoice trials offline. Pass `experiments/reconcile/sheet` for the latest run, or `experiments/reconcile/audited` for the last one with the original skill-first instructions. `./ocai benchmark run --help` describes fresh timed pairs. Use `--pi PROVIDER/MODEL` for a separate, context-checked Pi process per attempt; do not solve a timed attempt in the operator session. Follow `experiments/reconcile/README.md` for isolation and grading; a replay verifies correctness, not agent speed. `./ocai benchmark test` exercises the offline suite; `./ocai benchmark grade EXE` checks one compiled solution.
- `./ocai bootstrap /path/to/project` uses the OCaml installer to copy a standalone `./ocai` and usage-only `.agents/skills/ocai/` into an existing directory. It leaves local instructions alone and refuses conflicting files. In that project `./ocai test` runs all workspace tests.

Start with `brief` to identify the public contract; where it summarizes, follow with `map` and `show`. Read the relevant implementation and tests before editing. Only `brief`, `map`, `show`, `lint` and `sync` use the parser. The four Merlin commands read saved files and require Yojson and Merlin. Positions use **1-based lines and 0-based byte columns**. Run `./ocai check` first to build dependencies; after inserting a hole, query it before rebuilding. `refs` requires ocaml-index and a buildable project. If the index cannot build, use file search for potential callers and verify them after fixing the build.

For Switchyard, inspect `./ocai map demos` and `./ocai show Trip demos`. `Apple_screen` defines AppKit/UIKit controls; `Switchyard` handles the Android/browser pixel view. Both native entry points are indexed by default. The optional WebAssembly bridge requires the `demos` profile and `js_of_ocaml`: run `DUNE_PROFILE=demos ./ocai check` and prefix `refs`, `type`, and `definition` with the same environment. `refs` finds OCaml identifiers, not string-based FFI registrations; check both hosts with `rg 'switchyard_(frame|window)' demos`. Run `./ocai demo wasm`, `./ocai demo macos`, `./ocai demo ios` or `./ocai demo android` in the matching toolchain after testing. These are separate from `verify`. Distinguish a successful build from a device test.

When tooling gets in the way, follow `skills/ocai-improve/SKILL.md` from the repository root. Use web search when available and permitted to check version-specific upstream documentation, releases and issues. Search only sanitized public terms. Cite the sources and confirm the fix locally; if offline, state that limitation. During a controlled trial follow the operator's network policy and defer tooling changes until after grading.

Keep changes within the task's scope. Check the first relevant diagnostic, fix it, then rerun the failing command. Run the relevant tests and verify before handoff when possible. Report what ran, failures, and any skipped checks.
