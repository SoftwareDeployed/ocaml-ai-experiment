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
  compiles: lib/core
  $ ../bin/ocai.exe put --no-format <<'END' 2>&1 | head -n 4
  > == lib/core/user.ml @ name
  > let name user = user.nme
  > END
  lib/core/user.ml: name replaced
  does not compile: lib/core/user.ml
  File "lib/core/user.ml", line 4, characters 21-24:
  4 | let name user = user.nme

`put --after` does that last part alone, for files that something else has
just written: a tool of the agent's harness can call it after a write. It
takes relative paths of files in this directory.

  $ printf '%s\n' 'type user = { id : string }' 'let name user = user.id' 'let rec even n = n = 0 || odd (n - 1)' 'and odd n = n <> 0 && even (n - 1)' 'let anonymous = { id = "" }' > lib/core/user.ml
  $ ../bin/ocai.exe put --no-format --after ./lib/core/user.ml lib/core/user.mli
  compiles: lib/core
  $ printf '%s\n' 'let name user = user.nme' >> lib/core/user.ml
  $ ../bin/ocai.exe put --no-format --after lib/core/user.ml 2>&1 | head -n 2
  does not compile: lib/core/user.ml
  File "lib/core/user.ml", line 6, characters 21-24:
  $ ../bin/ocai.exe put --no-format --no-build --after lib/core/user.ml
  $ ../bin/ocai.exe put --after lib/core/missing.ml
  ocai: put --after: lib/core/missing.ml is not a file
  [1]
  $ ../bin/ocai.exe put --after ../outside.ml
  ocai: put --after: ../outside.ml is not a file in this directory
  [1]
  $ ../bin/ocai.exe put --after 2>&1 | head -n 1
  Usage: [--no-format] [--no-build] [--before DIR] [--state DIR] PATH... | --look DIR PATH... | --formatters

A link that leads out of the directory is not followed.

  $ outside=$(mktemp -d) && printf '%s\n' 'let  x=1' > "$outside/x.ml" && ln -s "$outside" lib/link
  $ ../bin/ocai.exe put --no-build --after lib/link/x.ml
  ocai: put --after: lib/link/x.ml leads out of this directory
  [1]
  $ cat "$outside/x.ml" && rm -r "$outside" lib/link
  let  x=1

A source is checked wherever it is compiled. That can be another directory,
which copies it, or one above that takes in its subdirectories, and it can be
several. Asking only for its own would say that it compiles where nothing was
compiled. The patterns are those of Dune.

  $ mkdir -p ../shared && cd ../shared && echo '(lang dune 3.12)' > dune-project
  $ mkdir -p common js native deep/inner out
  $ echo '(library (name js) (modules both) (flags -w -a))' > js/dune && echo 'let both = 1' > js/both.ml
  $ printf '%s\n' '; the sources of the other build' '(copy_files#' ' (files ../js/*.{ml,mli}))' '(copy_files ../common/one.ml)' '(library (name native))' > native/dune
  $ echo 'let one = Both.both' > common/one.ml && echo 'let two = 2' > common/two.ml
  $ echo '(include_subdirs unqualified) (library (name deep))' > deep/dune && echo 'let three = 3' > deep/inner/three.ml
  $ ../bin/ocai.exe put --after js/both.ml
  compiles: js native
  $ ../bin/ocai.exe put --after common/one.ml common/two.ml
  compiles: native
  not checked, since Dune compiles them nowhere: common/two.ml
  $ ../bin/ocai.exe put --after deep/inner/three.ml
  compiles: deep

Here a change compiles in one place and not in the other, where an unused name
is an error.

  $ echo 'let both = let unused = 1 in 2' > js/both.ml && ../bin/ocai.exe put --after js/both.ml 2>&1 | head -n 2
  does not compile: js/both.ml in native
  File "js/both.ml", line 1, characters 15-21:

If something else in the directory does not compile, that is told apart from the
change: it can be because of it, or have been so before. How a compiler puts an
error, and how much of a line it marks, differs from one to the next.

  $ plain() { sed 's/, characters [0-9-]*//; s/"//g'; }
  $ echo 'let both = 1' > js/both.ml && echo 'let before = Nowhere.at_all' > native/before.ml
  $ ../bin/ocai.exe put --after js/both.ml 2>&1 | plain | head -n 3
  compiles: js/both.ml
  Something beside it does not compile, because of the change or since before:
  File native/before.ml, line 1:
  $ echo 'let both = 1 + true' > js/both.ml && ../bin/ocai.exe put --after js/both.ml 2>&1 | head -n 2
  does not compile: js/both.ml, js/both.ml in native
  File "js/both.ml", line 1, characters 15-19:

A directory that Dune is told to leave out compiles nothing, and does not keep
the others from being looked at.

  $ rm native/before.ml && echo 'let both = 1' > js/both.ml
  $ echo '(dirs :standard \ out)' > dune && echo '(library (name out))' > out/dune && echo 'let x = 1' > out/x.ml
  $ ../bin/ocai.exe put --after js/both.ml out/x.ml
  compiles: js native
  not checked, since Dune compiles them nowhere: out/x.ml

The modules of a stanza that Dune does not know them by, here those of an
`include`, are judged by what it says of the directory.

  $ mkdir inc && echo '(include more.inc)' > inc/dune && echo '(library (name inc))' > inc/more.inc && echo 'let a = 1' > inc/a.ml && echo 'let b = Nowhere.b' > inc/b.ml
  $ ../bin/ocai.exe put --after inc/a.ml 2>&1 | plain | head -n 3
  no error in: inc/a.ml
  Something beside it does not compile, because of the change or since before:
  File inc/b.ml, line 1:
  $ ../bin/ocai.exe put --after inc/b.ml 2>&1 | plain | head -n 2
  does not compile: inc/b.ml
  File inc/b.ml, line 1:

A harness can have the errors looked up that are there before a change. What it
is told after the change is then what is new, and what was so before is left out.

  $ mkdir state && echo 'let before = Nowhere.at_all' > native/before.ml && echo 'let uses = Both.both + 1' > native/uses.ml
  $ after() { ../bin/ocai.exe put --after --state state "$@" 2>&1 | grep -v '^[0-9 ]* |\|^ *^' | plain; }
  $ ../bin/ocai.exe put --after --look state js/both.ml && plain < state/errors
  native/before.ml: Unbound module Nowhere
  $ echo 'let both = 3' > js/both.ml && after js/both.ml
  compiles: js/both.ml
  $ echo 'let both = "3"' > js/both.ml && after js/both.ml
  compiles: js/both.ml
  Something beside it compiled before the change and does not now:
  File native/uses.ml, line 1:
  Error: The value Both.both has type string
         but an expression was expected of type int
  $ echo 'let before = Nowhere.at_all let more = 1' > native/before.ml && after native/before.ml
  does not compile, and did not before the change: native/before.ml
  File native/before.ml, line 1:
  Error: Unbound module Nowhere
  Something beside it compiled before the change and does not now:
  File native/uses.ml, line 1:
  Error: The value Both.both has type string
         but an expression was expected of type int

A Dune that watches the project answers for a second one, in a form of its own:
whole paths, errors said twice, and no word of a single module. This stands in
for one.

  $ mkdir shim && cat > shim/dune <<'END'
  > #!/bin/sh
  > case "$*" in *%{*) echo 'Error: Server returned error:'; echo 'server error (error kind: Code_error)'; exit 1;; esac
  > echo 'Warning: Your build request is being forwarded to a running Dune instance'
  > for twice in 1 2; do
  >   printf '%s\n' "File \"$PWD/native/both.ml\", line 1, characters 11-12:" '1 | let both = "3"' '               ^^^' 'This constant has type string but an expression was expected of type' 'int' ''
  > done
  > printf '%s\n' "File \"$PWD/native/before.ml\", line 1, characters 13-27:" 'Unbound module Nowhere' 'Error: Build failed with 3 errors.'
  > exit 1
  > END
  $ chmod +x shim/dune && PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after js/both.ml
  does not compile: js/both.ml in native
  File "native/both.ml", line 1, characters 11-12:
  1 | let both = "3"
                 ^^^
  This constant has type string but an expression was expected of type
  int
  Something beside it does not compile, because of the change or since before:
  File "native/before.ml", line 1, characters 13-27:
  Unbound module Nowhere
  [1]
  $ PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after native/uses.ml 2>&1 | head -n 3
  no error in: native/uses.ml
  Something beside it does not compile, because of the change or since before:
  File "native/both.ml", line 1, characters 11-12:
