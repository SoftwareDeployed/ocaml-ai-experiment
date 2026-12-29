A module without an interface file has no written contract, but after a build
the compiler knows its signature. show prints that one and says where it is
from.

  $ mkdir -p app/lib app/other
  $ cat > app/lib/store.ml <<'END'
  > type t = { mutable count : int }
  > exception Empty
  > let make () = { count = 0 }
  > let bump t = t.count <- t.count + 1; t.count
  > let first = function [] -> raise Empty | x :: _ -> x
  > END
  $ ../bin/ocai.exe show Store app
  ocai: unknown module: Store. A module without an interface file is shown from its last build, so build the project first.
  [1]

Dune keeps compiled interfaces in hidden object directories of its build tree,
one per mode. They count once.

  $ objs=_build/default/app/lib/.lib.objs
  $ mkdir -p $objs/byte $objs/melange
  $ ocamlc -c -o $objs/byte/store.cmo app/lib/store.ml
  $ cp $objs/byte/store.cmi $objs/melange/store.cmi
  $ ../bin/ocai.exe show Store app
  (* Store: no interface file. Inferred by the compiler, _build/default/app/lib/.lib.objs/byte/store.cmi *)
  type t = { mutable count : int; }
  exception Empty
  val make : unit -> t
  val bump : t -> int
  val first : 'a list -> 'a
  $ ../bin/ocai.exe show Store.bump,Store.t app
  (* Store.bump: no interface file. Inferred by the compiler, _build/default/app/lib/.lib.objs/byte/store.cmi *)
  val bump : t -> int
  (* Store.t: no interface file. Inferred by the compiler, _build/default/app/lib/.lib.objs/byte/store.cmi *)
  type t = { mutable count : int; }
  $ ../bin/ocai.exe show Store.nope app
  ocai: unknown symbol: Store.nope
  [1]

A written interface wins, since it is the contract and carries the
documentation.

  $ echo 'type t' > app/lib/store.mli
  $ ../bin/ocai.exe show Store app
  type t
  $ rm app/lib/store.mli

A module of a wrapped library is found by the end of its compiled name. The
same module name in two libraries is ambiguous until the directory says which.

  $ mkdir -p _build/default/app/other/.other.objs/byte
  $ cp $objs/byte/store.cmi _build/default/app/other/.other.objs/byte/other__Store.cmi
  $ ../bin/ocai.exe show Store app
  ocai: ambiguous module Store: _build/default/app/lib/.lib.objs/byte/store.cmi, _build/default/app/other/.other.objs/byte/other__Store.cmi
  [1]
  $ ../bin/ocai.exe show Store.make app/other
  (* Store.make: no interface file. Inferred by the compiler, _build/default/app/other/.other.objs/byte/other__Store.cmi *)
  val make : unit -> t

An installed library keeps its compiled interfaces in its own directory.

  $ mkdir inst && cp $objs/byte/store.cmi inst/store.cmi
  $ ../bin/ocai.exe show Store.first inst
  (* Store.first: no interface file. Inferred by the compiler, inst/store.cmi *)
  val first : 'a list -> 'a

A file this compiler cannot read is reported, not printed.

  $ echo junk > inst/junk.cmi
  $ ../bin/ocai.exe show Junk inst
  ocai: inst/junk.cmi cannot be read by this compiler; rebuild the project
  [1]

A written interface does not write out what an include or a preprocessor adds.
The compiled interface has those names, so show answers from it and says so.
Names the interface does write are still shown as written.

  $ mkdir -p kit _build/default/kit/.kit.objs/byte
  $ printf '%s\n' 'module type S = sig' '  val check : int -> bool' '  val run : unit -> unit' 'end' > kit/kit_s.ml
  $ printf '%s\n' 'include Kit_s.S' '' '(** How many checks ran. *)' 'val count : unit -> int' > kit/kit.mli
  $ ocamlc -c -o _build/default/kit/.kit.objs/byte/kit_s.cmo kit/kit_s.ml
  $ ocamlc -c -I _build/default/kit/.kit.objs/byte -o _build/default/kit/.kit.objs/byte/kit.cmi kit/kit.mli
  $ ../bin/ocai.exe show Kit.check,Kit.count kit
  (* Kit.check: not written in kit/kit.mli, where an include or a preprocessor adds it. Inferred by the compiler, _build/default/kit/.kit.objs/byte/kit.cmi *)
  val check : int -> bool
  (* Kit.count: kit/kit.mli *)
  (** How many checks ran. *)
  val count : unit -> int
  $ ../bin/ocai.exe show Kit.chek kit
  ocai: unknown symbol: Kit.chek. Close names in Kit: check
  [1]
