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

Batch related queries in one process, preserving the requested order. A query
that names nothing is reported before any answer and fails the command, and
the other queries are still answered: one wrong name should not cost the batch.

  $ echo 'val size : int' > src/bar.mli
  $ ../bin/ocai.exe show Bar,Foo.make src
  (* Bar: src/bar.mli *)
  val size : int
  (* Foo.make: src/foo.mli *)
  val make :
    unit -> t
  $ ../bin/ocai.exe show Bar,Foo.unknown src
  ocai: unknown symbol: Foo.unknown
  (* Bar: src/bar.mli *)
  val size : int
  [1]
  $ ../bin/ocai.exe show Nope,Bar,Foo.unknown,Foo.t src 2>/dev/null
  (* Bar: src/bar.mli *)
  val size : int
  (* Foo.t: src/foo.mli *)
  type t
  [1]

A name that does not exist comes back with the ones it could have meant: those
that contain it, or else those within two edits of it.

  $ printf '%s\n' 'val session_field : string -> string option' 'val set_session_field : string -> string -> unit' 'val invalidate_session : unit -> unit' 'val redirect : string -> unit' > src/web.mli
  $ ../bin/ocai.exe show Web.session,Web.redirect src
  ocai: unknown symbol: Web.session. Close names in Web: session_field, set_session_field, invalidate_session
  (* Web.redirect: src/web.mli *)
  val redirect : string -> unit
  [1]
  $ ../bin/ocai.exe show Web.redirct src
  ocai: unknown symbol: Web.redirct. Close names in Web: redirect
  [1]
  $ ../bin/ocai.exe show Web.cookie src
  ocai: unknown symbol: Web.cookie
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
