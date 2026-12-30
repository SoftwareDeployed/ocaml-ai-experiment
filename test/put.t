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
  Usage: [--no-format] [--no-build] [--texts DIR] [--state DIR] PATH... | --look DIR PATH... | --formatters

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
  compiles: js, native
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
  compiles: js, js/both.ml in native
  Errors in other files, because of the change or from before it:
  File native/before.ml, line 1:
  $ echo 'let both = 1 + true' > js/both.ml && ../bin/ocai.exe put --after js/both.ml 2>&1 | head -n 2
  does not compile: js/both.ml, js/both.ml in native
  File "js/both.ml", line 1, characters 15-19:

A directory that Dune is told to leave out compiles nothing, and does not keep
the others from being looked at.

  $ rm native/before.ml && echo 'let both = 1' > js/both.ml
  $ echo '(dirs :standard \ out)' > dune && echo '(library (name out))' > out/dune && echo 'let x = 1' > out/x.ml
  $ ../bin/ocai.exe put --after js/both.ml out/x.ml
  compiles: js, native
  not checked, since Dune compiles them nowhere: out/x.ml

The modules of a stanza that Dune does not know them by, here those of an
`include`, are judged by what it says of the directory.

  $ mkdir inc && echo '(include more.inc)' > inc/dune && echo '(library (name inc))' > inc/more.inc && echo 'let a = 1' > inc/a.ml && echo 'let b = Nowhere.b' > inc/b.ml
  $ ../bin/ocai.exe put --after inc/a.ml 2>&1 | plain | head -n 3
  compiles: inc/a.ml
  Errors in other files, because of the change or from before it:
  File inc/b.ml, line 1:
  $ ../bin/ocai.exe put --after inc/b.ml 2>&1 | plain | head -n 2
  does not compile: inc/b.ml
  File inc/b.ml, line 1:

A stanza can name its modules, and leave out a file that lies beside them or is
copied there. That Dune is content with the directory says nothing of such a
file then.

  $ mkdir named && echo '(library (name named) (modules kept))' > named/dune && echo '(copy_files ../js/*.ml)' >> named/dune && echo 'let kept = 1' > named/kept.ml
  $ echo 'let new_ = 1 + "a"' > named/new.ml && ../bin/ocai.exe put --after js/both.ml named/kept.ml named/new.ml
  compiles: js, named, native
  not checked, since Dune compiles them nowhere: named/new.ml
  $ rm -r named

A module in a subdirectory goes by a longer name where the names are qualified.

  $ mkdir -p tree/some/where && echo '(include_subdirs qualified) (library (name tree))' > tree/dune
  $ echo 'let leaf = 1' > tree/some/where/leaf.ml && echo 'let other = Nowhere.b' > tree/other.ml
  $ ../bin/ocai.exe put --after tree/some/where/leaf.ml 2>&1 | plain | head -n 3
  compiles: tree/some/where/leaf.ml in tree
  Errors in other files, because of the change or from before it:
  File tree/other.ml, line 1:
  $ rm -r tree

An interface is checked with its implementation, also where only one of the two
begins with a capital.

  $ mkdir pair && echo '(library (name pair))' > pair/dune && echo 'let a = 1' > pair/some.ml && echo 'val a : string' > pair/Some.mli
  $ ../bin/ocai.exe put --after pair/Some.mli 2>&1 | plain | head -n 2
  does not compile: pair/Some.mli
  File pair/some.ml, line 1:
  $ rm -r pair

A warning beside an error is not an error. An error in no file, such as a cycle,
is one.

  $ mkdir loud && echo '(library (name loud) (flags (:standard -w +32 -warn-error -32)))' > loud/dune
  $ echo 'let unused = 1' > loud/warned.ml && echo > loud/warned.mli && echo 'let bad = Nowhere.b' > loud/bad.ml
  $ ../bin/ocai.exe put --after loud/warned.ml 2>&1 | plain | head -n 3
  compiles: loud/warned.ml
  Errors in other files, because of the change or from before it:
  File loud/bad.ml, line 1:
  $ rm loud/* && echo '(library (name loud))' > loud/dune && echo 'let a = B.b' > loud/a.ml && echo 'let b = A.a' > loud/b.ml
  $ ../bin/ocai.exe put --after loud/a.ml 2>&1 | head -n 3
  does not compile: loud/a.ml
  Error: Dependency cycle between:
     transitive deps of loud__A.impl in _build/default/loud
  $ rm -r loud

A Dune file is looked at with its directory. In one with rules alone there is
nothing to compile.

  $ mkdir rules && echo '(rule (with-stdout-to x.txt (echo x)))' > rules/dune && ../bin/ocai.exe put --after js/dune rules/dune
  compiles: js
  nothing to compile beside: rules/dune
  $ echo '(rule (with-stdout-to x.txt (echo x))' > rules/dune && ../bin/ocai.exe put --after rules/dune 2>&1 | plain
  does not compile: rules/dune
  File rules/dune, line 2:
  Error: unclosed parenthesis at end of input
  $ rm -r rules

A checkout inside another one is a project of its own, though Dune takes the
outermost one for its root.

  $ mkdir -p .trees/one/lib && cd .trees/one && git init -q . && echo '(lang dune 3.12)' > dune-project
  $ echo '(library (name inner))' > lib/dune && echo 'let x = 1 + true' > lib/x.ml
  $ ../../../bin/ocai.exe put --after lib/x.ml 2>&1 | head -n 1
  does not compile: lib/x.ml
  $ cd ../.. && rm -rf .trees

A harness can have the errors looked up that are there before a change. What it
is told after the change is then what is new, and what was so before is left out.

  $ mkdir state && echo 'let before = Nowhere.at_all' > native/before.ml && echo 'let uses = Both.both + 1' > native/uses.ml
  $ after() { ../bin/ocai.exe put --after --state state "$@" 2>&1 | grep -v '^[0-9 ]* |\|^ *^' | plain; }
  $ ../bin/ocai.exe put --after --look state js/both.ml && cat state/* | plain
  looked
  looked
  native/before.ml: let before = Nowhere.at_all: Unbound module Nowhere
  $ echo 'let both = 3' > js/both.ml && after js/both.ml
  compiles: js, js/both.ml in native
  $ echo 'let both = "3"' > js/both.ml && after js/both.ml
  compiles: js, js/both.ml in native
  Errors in other files that Dune did not report before your changes:
  File native/uses.ml, line 1:
  Error: The value Both.both has type string
         but an expression was expected of type int
  $ printf '%s\n' '' 'let before = Nowhere.at_all' 'let more = 1' > native/before.ml && after native/before.ml
  does not compile, as before your changes: native/before.ml
  File native/before.ml, line 2:
  Error: Unbound module Nowhere
  Errors in other files that Dune did not report before your changes:
  File native/uses.ml, line 1:
  Error: The value Both.both has type string
         but an expression was expected of type int

An error that says the same of another line is another error, and so is a second
one in a file that reads the same altogether.

  $ printf '%s\n' 'let more = Nowhere.else_' 'let before = Nowhere.at_all' > native/before.ml && after native/before.ml | head -n 2
  does not compile: native/before.ml
  File native/before.ml, line 1:
  $ echo 'let both = 3' > js/both.ml && echo 'let f () = let x = 1 in 2' > native/before.ml && mkdir second && ../bin/ocai.exe put --after --look second native/uses.ml
  $ ../bin/ocai.exe put --after --state second native/uses.ml
  compiles: native/uses.ml
  $ echo 'let f () = let x = 1 in 2' >> native/before.ml && ../bin/ocai.exe put --after --state second native/uses.ml | plain | grep -v '^[0-9 ]* |\|^ *^'
  compiles: native/uses.ml
  Errors in other files that Dune did not report before your changes:
  File native/before.ml, line 1:
  Error (warning 32 [unused-value-declaration]): unused value f.
  File native/before.ml, line 1:
  Error (warning 26 [unused-var]): unused variable x.
  File native/before.ml, line 2:
  Error (warning 26 [unused-var]): unused variable x.

What a session has broken in one directory does not pass for older when it comes
to the next, which is built on the first.

  $ mkdir third one two && echo '(library (name one))' > one/dune && echo 'let a = 1' > one/a.ml && echo 'let b = A.a + 1' > one/b.ml
  $ echo '(library (name two) (libraries one))' > two/dune && echo 'let c = One.B.b' > two/c.ml
  $ ../bin/ocai.exe put --after --look third one/a.ml && echo 'let a = "1"' > one/a.ml && ../bin/ocai.exe put --after --look third two/c.ml
  $ ../bin/ocai.exe put --after --state third one/a.ml | plain | head -n 3
  compiles: one/a.ml
  Errors in other files that Dune did not report before your changes:
  File one/b.ml, line 1:
  $ rm -r one two

If the look could not be had, that is not taken for a directory without errors.

  $ mkdir fourth && without() { echo "$PATH" | tr ':' '\n' | while read -r d; do [ -x "$d/$1" ] || echo "$d"; done | paste -s -d ':' -; }
  $ PATH=$(without dune) ../bin/ocai.exe put --after --look fourth native/uses.ml
  $ ../bin/ocai.exe put --after --state fourth native/uses.ml | plain | head -n 3
  compiles: native/uses.ml
  Errors in other files, because of the change or from before it:
  File native/before.ml, line 1:

A Dune that watches the project answers for a second one, in a form of its own:
whole paths, no word Error, errors said twice, and those of all that it builds
itself, here one in `elsewhere`. It does not answer for a single module. This
stands in for one.

  $ mkdir shim && cat > shim/dune <<'END'
  > #!/bin/sh
  > case "$*" in *%{*) echo 'Error: Server returned error:'; echo 'server error (error kind: Code_error)'; exit 1;; esac
  > echo 'Warning:'
  > echo 'Your build request is being forwarded to a running Dune instance'
  > case "$*" in
  >   *both*) ;;
  >   *native*)
  >     for twice in 1 2; do
  >       printf '%s\n' "File \"$PWD/native/both.ml\", line 1, characters 11-12:" '1 | let both = "3"' '               ^^^' 'This constant has type string but an expression was expected of type' 'int'
  >     done;;
  > esac
  > printf '%s\n' "File \"$PWD/elsewhere/x.ml\", line 1, characters 13-27:" 'Unbound module Nowhere' 'Error: Build failed with 3 errors.'
  > exit 1
  > END
  $ chmod +x shim/dune && touch js/both.ml native/uses.ml && PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after js/both.ml
  does not compile: js/both.ml in native
  File "native/both.ml", line 1, characters 11-12:
  1 | let both = "3"
                 ^^^
  This constant has type string but an expression was expected of type
  int
  no error found, but errors in other files keep Dune from telling for certain: js/both.ml
  [1]
  $ PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after native/uses.ml 2>&1 | head -n 3
  no error found, but errors in other files keep Dune from telling for certain: native/uses.ml
  Errors in other files, because of the change or from before it:
  File "native/both.ml", line 1, characters 11-12:

An error that was there before is the same one, whoever says it: here Dune itself
at first and then one that watches, which leaves out some of the words.

  $ mkdir fifth && cat > shim/dune <<'END'
  > #!/bin/sh
  > printf '%s\n' "File \"$FROM""native/x.ml\", line 1, characters 4-5:" '1 | let f = 1' '        ^' "$WORD"'unused value '"$QUOTE"'f'"$QUOTE."
  > [ -z "$FROM" ] || echo 'Error: Build failed with 1 error.'
  > exit 1
  > END
  $ export FROM= WORD='Error (warning 32 [unused-value-declaration]): ' QUOTE='"' && PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after --look fifth native/uses.ml && cat fifth/*
  looked
  native/x.ml: let f = 1: unused value f.
  $ export FROM=$PWD/ WORD= QUOTE= && touch native/uses.ml && PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after --state fifth native/uses.ml
  no error found, but errors in other files keep Dune from telling for certain: native/uses.ml

Many errors are cut, and that is said.

  $ cat > shim/dune <<'END'
  > #!/bin/sh
  > for n in 1 2 3 4 5 6 7 8 9 a b c d e f g h; do printf '%s\n' "File \"native/x$n.ml\", line 1, characters 4-5:" "Error: Unbound value x$n"; done; exit 1
  > END
  $ PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after native/uses.ml | tail -n 3
  File "native/xf.ml", line 1, characters 4-5:
  Error: Unbound value xf
  ... and more

One that builds something else at the time, and does not watch, does not answer
at all. It is waited for.

  $ cat > shim/dune <<'END'
  > #!/bin/sh
  > [ -e waited ] || { touch waited; echo 'Error: Server returned error:'; echo 'Build requests require a watch-mode server. (error kind: Invalid_request)'; exit 1; }
  > END
  $ PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after js/both.ml
  compiles: js, native

A source that has the words of such an answer in it is not one.

  $ rm -r shim && echo 'let both = "Build requests require a watch-mode server." + 1' > js/both.ml && ../bin/ocai.exe put --after js/both.ml | head -n 1
  does not compile: js/both.ml, js/both.ml in native

For a harness that changes files with tools of its own `put` only works out what
each is to hold, and changes none. A text that waits for review in an editor
takes the place of the one on disk.

  $ mkdir -p ../plan/lib && cd ../plan && echo 'let one = 1' > lib/a.ml
  $ printf '%s\n' '== lib/a.ml @ one' 'let one = 2' '== lib/new.ml' 'let x = A.one' | ../bin/ocai.exe put --plan out
  ocai: out/paths: No such file or directory
  [1]
  $ mkdir out && printf '%s\n' '== lib/a.ml @ one' 'let one = 2' '== lib/new.ml' 'let x = A.one' | ../bin/ocai.exe put --plan out
  lib/a.ml: one replaced
  lib/new.ml: created
  $ cat out/paths && grep . out/*/lib/* && ls lib && cat lib/a.ml
  lib/a.ml
  lib/new.ml
  out/after/lib/a.ml:let one = 2
  out/after/lib/new.ml:let x = A.one
  out/before/lib/a.ml:let one = 1
  a.ml
  let one = 1
  $ mkdir -p next/drafts/lib && echo 'let drafted = 1' > next/drafts/lib/a.ml
  $ printf '%s\n' '== lib/a.ml @ drafted' 'let drafted = 2' | ../bin/ocai.exe put --plan next && cat next/before/lib/a.ml next/after/lib/a.ml
  lib/a.ml: drafted replaced
  let drafted = 1
  let drafted = 2

The files are named even if a section does not apply, since that can be for want
of such a text. The tools of a harness take text, so nothing else is planned.

  $ printf 'let caf\351 = 1\n' > lib/latin.ml && printf '%s\n' '== lib/latin.ml +' 'let y = 1' '== lib/a.ml ~' 'not there' '==>' 'x' | { mkdir third && ../bin/ocai.exe put --plan third; }
  ocai: lib/a.ml: the text to find is not in it
  ocai: lib/latin.ml is not UTF-8 text
  ocai: nothing was written
  [1]
  $ cat third/paths
  lib/latin.ml
  lib/a.ml

Nothing in the directory is written over, or through where it is a link.

  $ echo mine > mine.txt && mkdir linked && ln -s ../mine.txt linked/paths && for dir in out linked; do printf '%s\n' '== x.txt' 'hi' | ../bin/ocai.exe put --plan $dir; done; cat mine.txt
  ocai: put --plan: there is a plan in out. Each call needs a directory of its own
  ocai: put --plan: there is a plan in linked. Each call needs a directory of its own
  mine
