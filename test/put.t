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
  ocai: no stanza with (name nothing) in lib/core/dune. It has: core, user_test
  ocai: lib/core/user.mli: the text to find is not in it
  ocai: lib/core/missing.ml does not exist, so x cannot be replaced in it
  ocai: == lib/core/user.ml @: expected PATH, PATH @ NAME, PATH + or PATH ~
  ocai: nothing was written
  [1]
  $ cat lib/core/role.ml
  type role = Admin | Member
  $ echo 'x' | ../bin/ocai.exe put
  ocai: put: expected NAME=DIRECTORY or a section that begins with "== ", got "x"
  [1]

A path stays inside the current directory, and a file is one file however its
path is spelled. A name that is not defined at the top is refused, and so is a
bare word, which is more likely a line of a text than a file.

  $ ../bin/ocai.exe put --no-format --no-build <<'END'
  > == ../outside.ml
  > let x = 1
  > == /tmp/absolute.ml
  > let x = 1
  > == .git/config
  > x
  > == $missing/x.ml
  > let x = 1
  > == word
  > x
  > END
  ocai: ../outside.ml is outside this directory
  ocai: /tmp/absolute.ml is outside this directory: write a relative path
  ocai: .git/config is inside .git
  ocai: $missing/x.ml: no line missing=DIRECTORY comes before the first section
  ocai: == word: there is no file word. Write ./word to create it. A line of a text cannot begin with "== "
  ocai: nothing was written
  [1]
  $ ../bin/ocai.exe put --no-format --no-build <<'END'
  > c=lib/core
  > == $c/role.ml
  > type role = Guest
  > == ./lib//core/../core/role.ml +
  > let default = Guest
  > END
  lib/core/role.ml: replaced
  lib/core/role.ml: added to
  $ cat lib/core/role.ml
  type role = Guest
  let default = Guest

A file and a directory cannot have one name, and that is found before
anything is written.

  $ ../bin/ocai.exe put --no-format --no-build <<'END'
  > == lib/core/role.ml
  > type role = Nobody
  > == ./plain
  > a file
  > == plain/inside.ml
  > let x = 1
  > == lib
  > not a directory
  > == notes/todo.md/deeper.md
  > x
  > END
  ocai: lib/core/role.ml: this call also writes lib as a file
  ocai: plain/inside.ml: this call also writes plain as a file
  ocai: lib is a directory
  ocai: notes/todo.md/deeper.md: notes/todo.md is a file, not a directory
  ocai: nothing was written
  [1]
  $ cat lib/core/role.ml; ls plain 2>&1 | sed 's/.*: //'
  type role = Guest
  let default = Guest
  No such file or directory

A stanza is found by its own `(name ...)` field: not by a name in a comment,
in a string or in a deeper field.

  $ printf '%s\n' '(library ; (name wrong)' ' (name real))' '(rule (action (echo "(name wrong)")))' '(rule (action (run x (name wrong))))' > notes/dune
  $ ../bin/ocai.exe put --no-format --no-build <<'END'
  > == notes/dune @ wrong
  > (library (name replaced))
  > END
  ocai: no stanza with (name wrong) in notes/dune. It has: real
  ocai: nothing was written
  [1]
  $ rm notes/dune

Text is taken out by a replacement with nothing after the line `==>`, whole
lines with their line breaks. Windows line breaks in the input are not written.

  $ printf 'keep\ndrop\nlast one\n' > notes/list.md
  $ printf '== notes/list.md ~\r\ndrop\r\n==>\r\n== notes/list.md ~\r\n one\r\n==>\r\n== notes/crlf.md\r\nline\r\n' | ../bin/ocai.exe put
  notes/list.md: text replaced
  notes/list.md: text replaced
  notes/crlf.md: created
  $ cat notes/list.md notes/crlf.md | tr '\r' '!'
  keep
  last
  line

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

`put --after` does that last part alone, for files that something else has
just written: a tool of the agent's harness can call it after a write. It
takes relative paths of files in this directory.

  $ printf '%s\n' 'type user = { id : string }' 'let name user = user.id' 'let rec even n = n = 0 || odd (n - 1)' 'and odd n = n <> 0 && even (n - 1)' 'let anonymous = { id = "" }' > lib/core/user.ml
  $ ../bin/ocai.exe put --no-format --after ./lib/core/user.ml lib/core/user.mli
  built: lib/core
  $ printf '%s\n' 'let name user = user.nme' >> lib/core/user.ml
  $ ../bin/ocai.exe put --no-format --after lib/core/user.ml 2>&1 | head -n 2
  dune build lib/core failed:
  File "lib/core/user.ml", line 6, characters 21-24:
  $ ../bin/ocai.exe put --no-format --no-build --after lib/core/user.ml
  $ ../bin/ocai.exe put --after lib/core/missing.ml
  ocai: put --after: lib/core/missing.ml is not a file
  [1]
  $ ../bin/ocai.exe put --after ../outside.ml
  ocai: put --after: ../outside.ml is not a file in this directory
  [1]
  $ ../bin/ocai.exe put --after 2>&1 | head -n 1
  Usage: [--no-format] [--no-build] [--before DIR] PATH... | --formatters

A link that leads out of the directory is not followed.

  $ outside=$(mktemp -d) && printf '%s\n' 'let  x=1' > "$outside/x.ml" && ln -s "$outside" lib/link
  $ ../bin/ocai.exe put --no-build --after lib/link/x.ml
  ocai: put --after: lib/link/x.ml leads out of this directory
  [1]
  $ cat "$outside/x.ml" && rm -r "$outside" lib/link
  let  x=1

A source is built where it is compiled. That can be another directory, which
copies it, or one above that takes in its subdirectories, and it can be several.
Building only its own would say that it builds where nothing was compiled. The
patterns are those of Dune.

  $ mkdir -p ../shared && cd ../shared && echo '(lang dune 3.12)' > dune-project
  $ mkdir -p common js native deep/inner none
  $ echo '(library (name js) (modules both))' > js/dune && echo 'let both = 1' > js/both.ml
  $ printf '%s\n' '; the sources of the other build' '(copy_files#' ' (files ../js/*.{ml,mli}))' '(copy_files ../common/one.ml)' '(library (name native) (flags (:standard -w -a)))' > native/dune
  $ echo 'let one = Both.both' > common/one.ml && echo 'let two = 2' > common/two.ml
  $ echo '(include_subdirs unqualified) (library (name deep))' > deep/dune && echo 'let three = 3' > deep/inner/three.ml
  $ ../bin/ocai.exe put --after js/both.ml
  built: js native
  $ ../bin/ocai.exe put --after common/one.ml common/two.ml
  built: native
  not built, since no Dune file here compiles them: common/two.ml
  $ ../bin/ocai.exe put --after deep/inner/three.ml
  built: deep
  $ echo 'let both = "1"' > js/both.ml && echo 'let one = Both.both + 1' > common/one.ml
  $ ../bin/ocai.exe put --after js/both.ml 2>&1 | head -n 3
  dune build js native failed:
  File "native/one.ml", line 1, characters 10-19:
  1 | let one = Both.both + 1
