`put` applies every change of a step in one call: a directory is named once,
a file is written whole, and a definition or a Dune stanza is replaced by its
name, so no text to find has to be written.

  $ echo '(lang dune 3.12)' > dune-project
  $ mkdir -p lib/core
  $ printf '%s\n' '(library (name core))' '' '(test (name old_test) (libraries core))' > lib/core/dune
  $ printf '%s\n' 'type user = { id : string }' '' '(** Who it is. *)' 'let name user = user.id' '' 'let rec even n = n = 0 || odd (n - 1)' 'and odd n = n <> 0 && even (n - 1)' > lib/core/user.ml
  $ printf '%s\n' 'val name : user -> string' '(** Who it is. *)' > lib/core/user.mli
  $ ../bin/ocai.exe put --no-format --no-build <<'END'
  > c=lib/core
  > == $c/user.ml @ name
  > let name user = "user " ^ user.id
  > == $c/user.ml @ odd
  > and odd n = not (even n)
  > == $c/user.ml +
  > let anonymous = { id = "" }
  > == $c/role.ml
  > type role = Admin | Member
  > == $c/dune @ old_test
  > (test (name user_test) (libraries core alcotest))
  > == $c/user.mli ~
  > (** Who it is. *)
  > ==>
  > (** The name to show. *)
  > == notes/todo.md
  > Nothing.
  > END
  lib/core/user.ml: name replaced
  lib/core/user.ml: odd replaced
  lib/core/user.ml: added to
  lib/core/role.ml: created
  lib/core/dune: old_test replaced
  lib/core/user.mli: text replaced
  notes/todo.md: created
  $ sed 's/^$/~/' lib/core/user.ml
  type user = { id : string }
  ~
  (** Who it is. *)
  let name user = "user " ^ user.id
  ~
  let rec even n = n = 0 || odd (n - 1)
  and odd n = not (even n)
  let anonymous = { id = "" }
  $ cat lib/core/dune lib/core/user.mli lib/core/role.ml notes/todo.md | sed 's/^$/~/'
  (library (name core))
  ~
  (test (name user_test) (libraries core alcotest))
  val name : user -> string
  (** The name to show. *)
  type role = Admin | Member
  Nothing.

Nothing is written unless every section applies, and each one that does not
is named.

  $ ../bin/ocai.exe put --no-format --no-build <<'END'
  > == lib/core/role.ml
  > type role = Guest
  > == lib/core/user.ml @ anonymus
  > let anonymus = 1
  > == lib/core/dune @ nothing
  > (rule)
  > == lib/core/user.mli ~
  > not there
  > ==>
  > x
  > == lib/core/missing.ml @ x
  > let x = 1
  > == lib/core/user.ml @
  > END
  ocai: no definition of anonymus in lib/core/user.ml. Close names: anonymous
  ocai: no stanza with (name nothing) in lib/core/dune
  ocai: lib/core/user.mli: the text to find is not in it
  ocai: lib/core/missing.ml does not exist, so x cannot be replaced in it
  ocai: == lib/core/user.ml @: expected PATH, PATH @ NAME, PATH + or PATH ~
  ocai: nothing was written
  [1]
  $ cat lib/core/role.ml
  type role = Admin | Member
  $ echo 'x' | ../bin/ocai.exe put
  ocai: put: expected NAME=DIRECTORY or a section that starts with ==, got "x"
  [1]

After writing it builds the directories it changed and prints the first
error, so the step needs no second call.

  $ ../bin/ocai.exe put --no-format <<'END'
  > == lib/core/dune
  > (library (name core))
  > == lib/core/user.mli
  > type user = { id : string }
  > val name : user -> string
  > val even : int -> bool
  > val odd : int -> bool
  > val anonymous : user
  > END
  lib/core/dune: replaced
  lib/core/user.mli: replaced
  built: lib/core
  $ ../bin/ocai.exe put --no-format <<'END' 2>&1 | head -n 4
  > == lib/core/user.ml @ name
  > let name user = user.nme
  > END
  lib/core/user.ml: name replaced
  dune build lib/core failed:
  File "lib/core/user.ml", line 4, characters 21-24:
  4 | let name user = user.nme
