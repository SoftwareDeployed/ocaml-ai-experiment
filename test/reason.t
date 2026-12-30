Reason sources are read like OCaml ones: an .rei file is an interface, an .re
file an implementation, and refmt supplies the syntax tree. A line holding only
~ stands for a blank line.

  $ mkdir -p app/js
  $ echo '(library (name auth_js))' > app/js/dune
  $ sed 's/^~$//' > app/js/Auth.rei <<'EOF'
  > /** Sign-in state shared by server and client. */;
  > ~
  > /** A signed-in person. */
  > type user = {
  >   id: string,
  >   role: string,
  > };
  > ~
  > type t;
  > ~
  > /** The current user, if any. */
  > let user: t => option(user);
  > ~
  > let require: t => user;
  > EOF
  $ cat > app/js/Auth.re <<'EOF'
  > type user = {id: string, role: string};
  > type t = option(user);
  > let user = t => t;
  > let require = t =>
  >   switch (t) {
  >   | Some(u) => u
  >   | None => failwith("anonymous")
  >   };
  > let greet = t => print_endline(require(t).id);
  > EOF

The brief prints the interface as written and only lists the implementation
behind it.

  $ ../bin/ocai.exe brief app | sed 's/^$/~/'
  Sources in bytes (hidden and build directories skipped):
    app/js/  Auth.re 219  Auth.rei 223  dune 25
  In full below, up to 8000 bytes: Dune files, interfaces, modules without an interface. Other implementations are listed only.
  == app/js/dune
  (library (name auth_js))
  == app/js/Auth.rei
  /** Sign-in state shared by server and client. */;
  ~
  /** A signed-in person. */
  type user = {
    id: string,
    role: string,
  };
  ~
  type t;
  ~
  /** The current user, if any. */
  let user: t => option(user);
  ~
  let require: t => user;

Declarations are listed by name and shown in Reason syntax with their
documentation comments.

  $ ../bin/ocai.exe map app
  Auth (app/js/Auth.rei)  type user  type t  val user  val require
  $ ../bin/ocai.exe show Auth.user app
  /** A signed-in person. */
  type user = {
    id: string,
    role: string,
  };
  /** The current user, if any. */
  let user: t => option(user);
  $ ../bin/ocai.exe show Auth.require,Auth.t app
  /* Auth.require: app/js/Auth.rei */
  let require: t => user;
  /* Auth.t: app/js/Auth.rei */
  type t;

The lint applies the same rules and names the edge marker in Reason syntax.

  $ ../bin/ocai.exe lint app
  app/js/Auth.re:9: Auth uses print_endline directly. Take it as an argument, or mark the module as an edge with [@ocai.edge];
  app/js/Auth.rei:14: Auth.require has no documentation; it can raise (failwith).
  [1]
  $ { echo '[@ocai.edge];'; cat app/js/Auth.re; } > Auth.tmp && mv Auth.tmp app/js/Auth.re
  $ sed 's|^let require: t => user;|/** The user. Raises [Failure] when nobody is signed in. */\nlet require: t => user;|' app/js/Auth.rei > Auth.tmp && mv Auth.tmp app/js/Auth.rei
  $ ../bin/ocai.exe lint app
  ocai lint: 1 interface, no findings

A file refmt cannot parse stops the command.

  $ echo 'let x: = ;' > app/js/Bad.rei
  $ ../bin/ocai.exe map app 2>&1 | tail -n 1
  ocai: app/js/Bad.rei: invalid Reason syntax
  $ ../bin/ocai.exe map app 2> /dev/null
  [1]

A deriver on a Reason type is reported the same way.

  $ rm app/js/Bad.rei
  $ printf '%s\n' '[@deriving json]' 'type page = {title: string};' > app/js/Page.rei
  $ ../bin/ocai.exe lint app | grep Page
  app/js/Page.rei:2: Page.page derives json, which adds public values that are written nowhere. Document the type, or write their signatures out.

A name of a recursive group of types prints its own declaration and comment,
as in OCaml sources.

  $ sed 's/^~$//' > app/js/Wire.rei <<'EOF'
  > /** What a client sent. */
  > type request = message(client)
  > ~
  > /** What the server answers.
  >     It can be long. */
  > and response = message(server)
  > ~
  > and message('a)
  > and client
  > and server;
  > EOF
  $ ../bin/ocai.exe show Wire.request,Wire.response,Wire.server app
  /* Wire.request: app/js/Wire.rei */
  /** What a client sent. */
  type request = message(client)
  /* Wire.response: app/js/Wire.rei */
  /** What the server answers.
      It can be long. */
  and response = message(server)
  /* Wire.server: app/js/Wire.rei */
  and server;

`put` replaces a definition of a Reason source by its name.

  $ mkdir web && printf '%s\n' '[@deriving json]' 'type user = {id: string};' '' 'let name = user => user.id;' '' 'let other = 1;' > web/User.re
  $ ../bin/ocai.exe put --no-format --no-build <<'END'
  > == web/User.re @ name
  > let name = user => "user " ++ user.id;
  > == web/User.re @ user
  > [@deriving json]
  > type user = {id: string, role: string};
  > END
  web/User.re: name replaced
  web/User.re: user replaced
  $ sed 's/^$/~/' web/User.re
  [@deriving json]
  type user = {id: string, role: string};
  ~
  let name = user => "user " ++ user.id;
  ~
  let other = 1;

The semicolon that ends a definition may come after white space, and goes
with a definition that is taken out.

  $ printf '%s\n' 'let x = 1 ;' 'let y = 2' ';' 'let z = 3;' > web/Spaced.re
  $ ../bin/ocai.exe put --no-format --no-build <<'END'
  > == web/Spaced.re @ x
  > let x = 999;
  > == web/Spaced.re @ y
  > let y = 5
  > == web/Spaced.re @ z
  > END
  web/Spaced.re: x replaced
  web/Spaced.re: y replaced
  web/Spaced.re: z replaced
  $ sed 's/^$/~/' web/Spaced.re
  let x = 999;
  let y = 5;
  ~

Written without layout, a `switch` in Reason easily begins with `{|`, which
is the start of a string. `put` says so when the formatter fails on it.

  $ ../bin/ocai.exe put --no-build <<'END'
  > == web/Trap.re
  > let f = x => switch (x) {|None => 0|Some(n) => n};
  > END
  web/Trap.re: created
  refmt could not format:
  File "web/Trap.re", line 1, characters 24-26:
  Error: String literal not terminated
  In Reason {| begins a string: write { | with a space.
  $ ../bin/ocai.exe put --no-build <<'END'
  > == web/Trap.re
  > let f = x => switch (x) { |None => 0|Some(n) => n};
  > END
  web/Trap.re: replaced
  formatted with refmt: 1
  $ cat web/Trap.re
  let f = x =>
    switch (x) {
    | None => 0
    | Some(n) => n
    };

A string that is meant as one does not bring the hint.

  $ ../bin/ocai.exe put --no-build <<'END' 2>&1 | grep -c 'begins a string'
  > == web/Text.re
  > let json = {|{"id": 1}|}; let broken = (;
  > END
  0
  [1]

The formatter stops at the first file it cannot read. The files after it are
formatted all the same, one by one, so that a mistake in one file does not
leave the others without their layout.

  $ ../bin/ocai.exe put --no-build <<'END'
  > == web/First.re
  > let  a=1;
  > == web/Middle.re
  > let b = (;
  > == web/Third.re
  > let  c=3;
  > END
  web/First.re: created
  web/Middle.re: created
  web/Third.re: created
  formatted with refmt: 2
  refmt could not format:
  File "web/Middle.re", line 1, characters 9-10:
  Error: Unclosed "(" (opened line 1, column 8)
  $ cat web/First.re web/Third.re
  let a = 1;
  let c = 3;

Each file that the formatter cannot read is named with what is wrong in it.

  $ ../bin/ocai.exe put --no-build <<'END'
  > == web/One.re
  > let a = (;
  > == web/Two.re
  > let  b=2;
  > == web/Three.re
  > let c = [;
  > END
  web/One.re: created
  web/Two.re: created
  web/Three.re: created
  formatted with refmt: 1
  refmt could not format:
  File "web/One.re", line 1, characters 9-10:
  Error: Unclosed "(" (opened line 1, column 8)
  refmt could not format:
  File "web/Three.re", line 1, characters 9-10:
  Error: Unclosed "[" (opened line 1, column 8)
  $ cat web/Two.re
  let b = 2;

A source is formatted if it is new, or was in the formatter's layout at the last
commit. One with a layout of its own keeps it, since formatting it would bury the
change in lines that nobody meant to touch.

  $ mkdir ../kept && cd ../kept && git init -q .
  $ commit() { git add -A && git -c user.name=t -c user.email=t@example.invalid commit -q -m step; }
  $ printf 'let a = 1;\n' > Formatted.re && printf 'let a=1;\n\n\nlet  b=2;\n' > Own.re && commit
  $ ../bin/ocai.exe put --no-build <<'END'
  > == ./Formatted.re +
  > let  c=3;
  > == ./Own.re +
  > let  c=3;
  > == ./New.re
  > let  c=3;
  > END
  Formatted.re: added to
  Own.re: added to
  New.re: created
  formatted with refmt: 2
  left in their own layout: Own.re
  $ cat Formatted.re && git diff Own.re | grep '^[-+][^-+]' && cat New.re
  let a = 1;
  let c = 3;
  +let  c=3;
  let c = 3;

So it is after a write by something else. What counts is the last commit, and not
the text before the change: a new file that could not be read at first is still
new.

  $ printf 'let d = (;\n' >> New.re && ../bin/ocai.exe put --no-build --after New.re Own.re
  refmt could not format:
  File "New.re", line 2, characters 9-10:
  Error: Unclosed "(" (opened line 2, column 8)
  left in their own layout: Own.re
  $ printf 'let  d=4;\n' > New.re && ../bin/ocai.exe put --no-build --after New.re Own.re
  formatted with refmt: 1
  left in their own layout: Own.re
  $ cat New.re && git diff --stat Own.re | tail -n 1
  let d = 4;
   1 file changed, 1 insertion(+)

A file that was moved is not new: it keeps the layout it had before the change,
which --texts gives. An editor that saves the file while the formatter works
keeps what it saved. What git ignores is left alone.

  $ git mv Own.re Moved.re && mkdir -p texts/before texts/after && cp Moved.re texts/before/ && printf 'let  e=5;\n' >> Moved.re && cp Moved.re texts/after/
  $ ../bin/ocai.exe put --no-build --texts texts --after Moved.re
  left in their own layout: Moved.re
  $ mkdir -p shim && printf '%s\n' '#!/bin/sh' "[ \"\$1\" = --version ] || echo '/* saved */' >> New.re" 'exec "$REFMT" "$@"' > shim/refmt && chmod +x shim/refmt
  $ printf 'let  d=5;\n' > New.re && REFMT=$(command -v refmt) PATH=$PWD/shim:$PATH ../bin/ocai.exe put --no-build --after New.re
  not formatted, since they do not hold just what was written: New.re
  $ head -n 2 New.re
  let  d=5;
  /* saved */

Nor is a file formatted that holds anything but what the change left in it, as
--texts gives that too.

  $ printf 'let  a=1;\n' > Both.re && cp Both.re texts/after/ && ../bin/ocai.exe put --no-build --texts texts --after Both.re && cat Both.re
  formatted with refmt: 1
  let a = 1;
  $ printf 'let  a=1;\nlet  theirs=2;\n' > Both.re && ../bin/ocai.exe put --no-build --texts texts --after Both.re && cat Both.re
  not formatted, since they do not hold just what was written: Both.re
  let  a=1;
  let  theirs=2;
  $ printf 'let  a=1;\n' > Unknown.re && ../bin/ocai.exe put --no-build --texts texts --after Unknown.re && rm Both.re Unknown.re
  not formatted, since they do not hold just what was written: Unknown.re

A formatted file is put in the place of the other, whole or not at all. Its mode
stays, a link stays one, and nothing is left beside it.

  $ mkdir place && printf 'let  a=1;\n' > place/Real.re && chmod 750 place/Real.re && ln -s Real.re place/Link.re
  $ ../bin/ocai.exe put --no-build --after place/Link.re && cat place/Real.re && ls -A place && stat -c %a place/Real.re && readlink place/Link.re && rm -r place
  formatted with refmt: 1
  let a = 1;
  Link.re
  Real.re
  750
  Real.re

  $ echo generated > .gitignore && mkdir generated && printf 'let  a=1;\n' > generated/G.re
  $ ../bin/ocai.exe put --after generated/G.re && cat generated/G.re
  let  a=1;

ocamlformat works by the settings of the project, which can ask for a version of
it. Where it does not work, that is said and nothing is formatted.

  $ echo 'version = 0.0.1' > .ocamlformat && printf 'let  a=1\n' > a.ml
  $ printf '%s\n' '#!/bin/sh' 'echo "ocamlformat: expected version 0.0.1 and got 0.28.1" >&2' 'exit 1' > shim/ocamlformat && chmod +x shim/ocamlformat
  $ PATH=$PWD/shim:$PATH ../bin/ocai.exe put --no-build --after a.ml && cat a.ml
  ocamlformat does not work here: ocamlformat: expected version 0.0.1 and got 0.28.1: 1 not formatted
  let  a=1
  $ REFMT=$(command -v refmt) PATH=$PWD/shim:$PATH ../bin/ocai.exe put --after --formatters
  refmt
