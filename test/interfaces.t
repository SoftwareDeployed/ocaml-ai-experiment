Index only declared public symbols. Never read implementations or traverse
hidden directories, build output, installed packages, or symlink loops.

  $ mkdir -p src/_build src/_opam src/.hidden
  $ ln -s . src/loop
  $ touch src/_build/foo.mli src/_opam/foo.mli src/.hidden/foo.mli
  $ echo 'let private_function () = ()' > src/foo.ml
  $ printf '%s\n' 'type t' '(* val hidden : t *)' 'val make :' '  unit -> t' > src/foo.mli
  $ ../bin/ocai.exe map src
  Foo (src/foo.mli)  type t  val make
  $ ../bin/ocai.exe show Foo.make src
  val make :
    unit -> t
  $ ../bin/ocai.exe show Foo.t src
  type t
  $ ../bin/ocai.exe show Foo.private_function src
  ocai: unknown symbol: Foo.private_function
  [1]
  $ ../bin/ocai.exe show Bar src
  ocai: unknown module: Bar. A module without an interface file is shown from its last build, so build the project first.
  [1]

Batch related queries in one process, preserving the requested order. Do not
print partial results when a later query fails.

  $ echo 'val size : int' > src/bar.mli
  $ ../bin/ocai.exe show Bar,Foo.make src
  (* Bar: src/bar.mli *)
  val size : int
  (* Foo.make: src/foo.mli *)
  val make :
    unit -> t
  $ ../bin/ocai.exe show Bar,Foo.unknown src
  ocai: unknown symbol: Foo.unknown
  [1]

Report ambiguous names rather than silently choosing a file.

  $ mkdir src/other
  $ touch src/other/foo.mli
  $ ../bin/ocai.exe show Foo src
  ocai: ambiguous module Foo: src/foo.mli, src/other/foo.mli
  [1]

Surface parse errors with a source location and nonzero status.

  $ echo 'val x :' > src/other/broken.mli
  $ ../bin/ocai.exe show Broken src/other
  ocai: src/other/broken.mli:2:1: invalid interface syntax
  [1]
