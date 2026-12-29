expand shows what derivers generated in a source file: the values by type, or
the code for one type. It reads the tree Dune preprocessed at the last build,
so it answers how a derived codec treats a field without a look into the
deriver's own sources.

  $ mkdir -p app/lib _build/default/app/lib
  $ echo 'type user = { id : string } [@@deriving json]' > app/lib/user.ml
  $ cat > _build/default/app/lib/user.pp.ml <<'END'
  > type user = { id : string }[@@deriving json]
  > include
  >   struct
  >     let _ = fun (_ : user) -> ()
  >     let rec user_of_json =
  >       fun x -> match x with
  >         | `Assoc fields -> { id = string_of_json (List.assoc "id" fields) }
  >         | _ -> failwith "expected a JSON object"
  >     let _ = user_of_json
  >     let user_to_json = fun (x : user) -> `Assoc [ ("id", string_to_json x.id) ]
  >     let _ = user_to_json
  >   end[@@ocaml.doc "@inline"][@@merlin.hide ]
  > type plain = int
  > let other = 1
  > module Admin = struct
  >   type t = { level : int }[@@deriving json]
  >   include struct let to_json = fun (x : t) -> `Int x.level end[@@merlin.hide ]
  > end
  > END
  $ ../bin/ocai.exe expand app/lib/user.ml
  user: user_of_json, user_to_json
  Admin.t: to_json
  $ ../bin/ocai.exe expand app/lib/user.ml user
  (* generated for user, _build/default/app/lib/user.pp.ml *)
  let rec user_of_json x =
    match x with
    | `Assoc fields -> { id = (string_of_json (List.assoc "id" fields)) }
    | _ -> failwith "expected a JSON object"
  let user_to_json (x : user) = `Assoc [("id", (string_to_json x.id))]

A type inside a module is named with the module, or alone.

  $ ../bin/ocai.exe expand app/lib/user.ml Admin.t
  (* generated for Admin.t, _build/default/app/lib/user.pp.ml *)
  let to_json (x : t) = `Int (x.level)
  $ ../bin/ocai.exe expand app/lib/user.ml t | head -n 1
  (* generated for Admin.t, _build/default/app/lib/user.pp.ml *)

A type without derived code, and a name that is no type of the file.

  $ ../bin/ocai.exe expand app/lib/user.ml plain
  ocai: nothing was generated for type plain in app/lib/user.ml
  [1]
  $ ../bin/ocai.exe expand app/lib/user.ml usr
  ocai: no type usr in app/lib/user.ml. Close names: user
  [1]

An interface is expanded the same way.

  $ echo 'type user [@@deriving json]' > app/lib/user.mli
  $ cat > _build/default/app/lib/user.pp.mli <<'END'
  > type user[@@deriving json]
  > include
  >   sig
  >     [@@@ocaml.warning "-32"]
  >     val user_of_json : Yojson.Basic.t -> user
  >     val user_to_json : user -> Yojson.Basic.t
  >   end[@@ocaml.doc "@inline"][@@merlin.hide ]
  > END
  $ ../bin/ocai.exe expand app/lib/user.mli user
  (* generated for user, _build/default/app/lib/user.pp.mli *)
  val user_of_json : Yojson.Basic.t -> user
  val user_to_json : user -> Yojson.Basic.t

A Reason source of a Melange library keeps its tree in a hidden directory,
under the name of the source.

  $ mkdir -p web _build/default/web/.melange_src
  $ printf '%s\n' '[@deriving json]' 'type page = {title: string};' > web/Page.re
  $ cat > _build/default/web/.melange_src/Page.re.pp.ml <<'END'
  > type page = { title : string }[@@deriving json]
  > include struct let page_to_json = fun (x : page) -> x.title end[@@merlin.hide ]
  > END
  $ ../bin/ocai.exe expand web/Page.re
  page: page_to_json

It says when the source is newer than what was built, when nothing was built,
and when the library runs no preprocessor.

  $ touch -d '+1 hour' web/Page.re
  $ ../bin/ocai.exe expand web/Page.re
  (* web/Page.re changed after _build/default/web/.melange_src/Page.re.pp.ml was built. Build again for the current code. *)
  page: page_to_json
  $ mkdir -p new && echo 'let x = 1' > new/x.ml
  $ ../bin/ocai.exe expand new/x.ml
  ocai: new has not been built. Run dune build new first.
  [1]
  $ echo 'let y = 1' > app/lib/y.ml
  $ ../bin/ocai.exe expand app/lib/y.ml
  ocai: no preprocessed tree for app/lib/y.ml under _build/default/app/lib. Its library runs no preprocessor, or the file has not been built since it was added.
  [1]
  $ ../bin/ocai.exe expand app/lib/missing.ml
  ocai: app/lib/missing.ml: No such file or directory
  [1]
  $ ../bin/ocai.exe expand app/lib
  ocai: expected an OCaml or Reason source, got app/lib
  [1]
  $ ../bin/ocai.exe expand ./app/lib/user.ml
  user: user_of_json, user_to_json
  Admin.t: to_json
  $ ../bin/ocai.exe expand "$PWD/app/lib/user.ml" 2>&1 | sed "s#$PWD#ROOT#"
  ocai: give ROOT/app/lib/user.ml relative to the project root, where _build is
