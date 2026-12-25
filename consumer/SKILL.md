---
name: ocai
description: Inspect OCaml interfaces and query types, definitions, references and holes with the project's ./ocai CLI. Check builds and run Dune tests.
---

Run commands from the project root with the project's OCaml toolchain active.

- `./ocai map [DIR]` lists top-level declarations in `.mli` files. Narrow the directory to disambiguate repeated module names. Use module names from `map`, not the Dune library name. A library with `(wrapped false)` exposes its modules directly.
- `./ocai show MODULE[.symbol] [DIR]` shows a declared interface or signature. These two commands parse source rather than expanding includes or inferring types. The parser builds separately with Dune 3.12+ and OCaml 5.3.
- Check unfamiliar standard-library calls against the active compiler before using them. For example, `./ocai show In_channel.input_line "$(ocamlc -where)"` checks one signature; omit `.input_line` to see the available alternatives.
- `./ocai check` runs `dune build @check`. Build dependencies before querying saved source with Merlin.
- `./ocai type FILE LINE:COL` shows the innermost enclosing type.
- `./ocai definition FILE LINE:COL` locates the implementation of a name at its use.
- `./ocai refs FILE LINE:COL` builds `@ocaml-index` and lists project occurrences including definitions and declarations. Check other profiles and foreign callers separately. If indexing fails, search the source and confirm matches after the build is fixed.
- `./ocai holes FILE` lists expression holes (`_`) and expected types, not wildcard patterns. Query before rebuilding with a hole.
- `./ocai test` runs `dune runtest` across the workspace.
- `./ocai verify` runs `dune build @all && dune runtest` for the active profile.

Merlin queries need Python 3 and Merlin; references also need ocaml-index. Positions use **1-based lines and 0-based byte columns**. Use the same Dune profile for builds and queries.
