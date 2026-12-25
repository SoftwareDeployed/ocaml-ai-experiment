---
name: ocai
description: Inspect OCaml interfaces, query Merlin and check Dune projects with ./ocai.
---

From the project root, use the smallest lookup needed. If the modules are known, batch work in one shell call, e.g. `./ocai map && ./ocai show Foo,Bar.t`. Use module names from `map`, not unwrapped library names. Append a directory to narrow either command. For installed APIs use `./ocai show In_channel.input_line "$(ocamlc -where)"`.

`./ocai check` builds dependencies. Then use `./ocai type|definition|refs FILE LINE:COL` (one command, lines from 1, byte columns from 0) or `./ocai holes FILE`. See `./ocai help`. Run `./ocai test` for tests or `./ocai verify` for build and tests.
