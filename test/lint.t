Check that each interface is sufficient on its own, so a reader never needs the
implementation: every public value is documented, a value that can raise says
so, and a module behind an interface does not reach for the file system, clock,
randomness or standard streams by itself. Entry points without an interface
are exempt. A line holding only ~ stands for a blank line in the fixtures.

  $ mkdir -p app/lib
  $ echo 'let () = print_endline (List.hd (Array.to_list Sys.argv))' > app/main.ml
  $ sed 's/^~$//' > app/lib/store.mli <<'EOF'
  > (** Key-value store. *)
  > ~
  > type t
  > ~
  > val create : unit -> t
  > (** A new empty store. *)
  > ~
  > val get : t -> string -> string
  > (** The value for a key. *)
  > ~
  > val find : t -> string -> string option
  > (** The value for a key, or [None] if it is absent. *)
  > ~
  > val load : string -> t
  > ~
  > val drop : t -> string -> unit
  > ~
  > val size : t -> int
  > (** Number of keys. Raises [Failure] if the store is corrupt. *)
  > EOF
  $ cat > app/lib/store.ml <<'EOF'
  > type t = (string, string) Hashtbl.t
  > let create () = Hashtbl.create 16
  > let lookup t key = Hashtbl.find t key
  > let get t key = lookup t key
  > let find t key = Hashtbl.find_opt t key
  > let load path =
  >   let t = create () in
  >   In_channel.with_open_bin path (fun ic ->
  >     In_channel.fold_lines (fun () line -> Hashtbl.replace t line line) () ic);
  >   t
  > let drop t key = if not (Hashtbl.mem t key) then invalid_arg "absent"; Hashtbl.remove t key
  > let size t = if Hashtbl.length t < 0 then failwith "corrupt" else Hashtbl.length t
  > EOF
  $ ../bin/ocai.exe lint app
  app/lib/store.ml:8: Store uses In_channel.with_open_bin directly. Take it as an argument, or mark the module as an edge with [@@@ocai.edge]
  app/lib/store.mli:8: Store.get can raise (Hashtbl.find) but its documentation does not say so. Return an option or result, or document it.
  app/lib/store.mli:14: Store.load has no documentation.
  app/lib/store.mli:16: Store.drop has no documentation; it can raise (invalid_arg).
  [1]

Document the values, say how they fail and mark the one module that owns the
file system.

  $ sed 's/^~$//' > app/lib/store.mli <<'EOF'
  > (** Key-value store. *)
  > ~
  > type t
  > ~
  > val create : unit -> t
  > (** A new empty store. *)
  > ~
  > val get : t -> string -> string
  > (** The value for a key. Raises [Not_found] if it is absent. *)
  > ~
  > val find : t -> string -> string option
  > (** The value for a key, or [None] if it is absent. *)
  > ~
  > val load : string -> t
  > (** Read one key per line from a file. *)
  > ~
  > val drop : t -> string -> unit
  > (** Remove a key. @raise Invalid_argument if it is absent. *)
  > ~
  > val size : t -> int
  > (** Number of keys. Raises [Failure] if the store is corrupt. *)
  > EOF
  $ { echo '[@@@ocai.edge]'; cat app/lib/store.ml; } > store.tmp && mv store.tmp app/lib/store.ml
  $ ../bin/ocai.exe lint app
  ocai lint: 1 interface, no findings

Marking a module as an edge does not excuse an undocumented failure.

  $ sed 's/ Raises \[Failure\] if the store is corrupt\.//' app/lib/store.mli > store.tmp && mv store.tmp app/lib/store.mli
  $ ../bin/ocai.exe lint app/lib
  app/lib/store.mli:20: Store.size can raise (failwith) but its documentation does not say so. Return an option or result, or document it.
  [1]

A deriver in an interface adds public values that are written nowhere. The
documentation of the type is the one place to describe them.

  $ mkdir derive && echo '(library (name derive))' > derive/dune
  $ printf '%s\n' 'type user = { id : string } [@@deriving json, show]' '' '(** A point. Its JSON is [[x, y]]. *)' 'type point = int * int [@@deriving json]' 'type plain = int' > derive/shape.mli
  $ ../bin/ocai.exe lint derive
  derive/shape.mli:1: Shape.user derives (json, show), which adds public values that are written nowhere. Document the type, or write their signatures out.
  [1]
