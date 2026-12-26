---
name: ocai
description: Run ./ocai brief first to print a Dune project's sources, build files and interfaces in one call, then look up declarations, query Merlin and run checks with ./ocai.
---

Start with `./ocai brief [DIR]` from the project root. One call lists the sources with sizes and prints the Dune files, interfaces and modules without an interface in full, up to 8 KB; what does not fit is summarized by symbol. Work from those interfaces before opening an implementation. For another declaration use `./ocai show Foo,Bar.t [DIR]` with module names from `brief` or `./ocai map`, not unwrapped library names. For installed APIs use `./ocai show In_channel.input_line "$(ocamlc -where)"`.

`./ocai check` builds dependencies. Then use `./ocai type|definition|refs FILE LINE:COL` (one command, lines from 1, byte columns from 0) or `./ocai holes FILE`. These queries need Merlin and Yojson; `refs` also needs ocaml-index and a buildable project. `brief`, `map` and `show` need only OCaml and Dune. See `./ocai help`. Run `./ocai test` for tests or `./ocai verify` for build and tests.
