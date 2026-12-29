---
name: ocai
description: Run ./ocai brief first to print a Dune project's sources, build files and interfaces in one call, then look up declarations, query Merlin and run checks with ./ocai.
---

Start with `./ocai brief [DIR]` from the project root, unless AGENTS.md already carries the generated summary. One call lists the sources with sizes and prints the Dune files, interfaces and modules without an interface in full, up to 8 KB; what does not fit is summarized by symbol. Work from those interfaces before opening an implementation. For another declaration use `./ocai show Foo,Bar.t [DIR]` with module names from `brief` or `./ocai map`, not unwrapped library names. For installed APIs use `./ocai show In_channel.input_line "$(ocamlc -where)"`.

Keep each interface sufficient on its own, so nobody has to open the implementation. Give every library module an `.mli`. Document each public value: what it does, its edge cases and how it fails. Return `option` or `result` for expected failures and write `Raises` in the doc for the rest. Take the file system, clock, randomness and standard streams as arguments, or mark the one module that owns them with `[@@@ocai.edge]`. `./ocai lint [DIR]` checks this from syntax, one module at a time. After changing an interface run `./ocai sync` to rewrite the generated summary in AGENTS.md; `./ocai verify` fails while it is stale.

`./ocai check` builds dependencies. Then use `./ocai type|definition|refs FILE LINE:COL` (one command, lines from 1, byte columns from 0) or `./ocai holes FILE`. These queries need Merlin and Yojson; `refs` also needs ocaml-index and a buildable project. `brief`, `map`, `show`, `lint` and `sync` need only OCaml and Dune. See `./ocai help`. Run `./ocai test` for tests or `./ocai verify` for build and tests.
