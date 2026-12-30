The pi extension, in real sessions of pi with a model that follows a script.
What is printed is what the model was given as the results of its calls.

  $ pi() { sh "$OLDPWD/session.sh" "$1"; }
  $ mkdir -p project/lib && cd project
  $ echo '(lang dune 3.12)' > dune-project && echo '(library (name core))' > lib/dune
  $ echo 'let one = 1' > lib/a.ml
  $ cp ../../../../bin/ocai.exe ocai

`check` looks at what the calls of a message changed once, after the last of
them, however many files they wrote.

  $ pi check <<'END'
  > [[{"call": "write", "arguments": {"path": "lib/b.ml", "content": "let two = C.two\n"}},
  >   {"call": "write", "arguments": {"path": "lib/c.ml", "content": "let two = A.one + 1\n"}}]]
  > END
  write
  write
    After the changes of this message:
    built: lib

The first error comes with the result, and the call itself has not failed: the
file is written.

  $ pi check <<'END'
  > [[{"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "1", "newText": "true"}]}}],
  >  [{"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "true", "newText": "1"}]}}]]
  > END
  edit
    After the changes of this message:
    dune build lib failed:
    File "lib/c.ml", line 1, characters 10-15:
    1 | let two = A.one + 1
                  ^^^^^
    Error: The value "A.one" has type "bool" but an expression was expected of type
             "int"
  edit
    After the changes of this message:
    built: lib

A file that the formatter cannot read is named. A result that is not of a
write carries the check when its call was the message's last. A file that is
not a source, a call that failed and a message without a change bring no check.

  $ pi check <<'END'
  > [[{"call": "write", "arguments": {"path": "lib/d.re", "content": "let x = (;\n"}},
  >   {"call": "bash", "arguments": {"command": "echo looked"}}],
  >  [{"call": "bash", "arguments": {"command": "rm lib/d.re"}}],
  >  [{"call": "write", "arguments": {"path": "notes.md", "content": "Nothing.\n"}}],
  >  [{"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "no such text", "newText": "x"}]}}]]
  > END
  write
  bash
    looked
    After the changes of this message:
    refmt could not format:
    File "lib/d.re", line 1, characters 9-10:
    Error: Unclosed "(" (opened line 1, column 8)
    dune build lib failed:
    File "lib/d.re", line 1, characters 9-10:
    Error: Unclosed "(" (opened line 1, column 8)
  bash
    (no output)
  write
  edit failed

The calls of a message with a `put` run one after the other. Here the first file
needs the second, so a build between the two would report a module that is only
not written yet. A file that a message wrote and then removed is not looked for.

  $ pi check,put <<'END'
  > [[{"call": "write", "arguments": {"path": "lib/g.ml", "content": "let g = H.h\n"}},
  >   {"call": "write", "arguments": {"path": "lib/h.ml", "content": "let h = 1\n"}},
  >   {"call": "put", "arguments": {"changes": "== notes.md\nStill nothing."}}],
  >  [{"call": "write", "arguments": {"path": "lib/i.ml", "content": "let i = 1\n"}},
  >   {"call": "bash", "arguments": {"command": "rm lib/g.ml lib/h.ml lib/i.ml"}},
  >   {"call": "put", "arguments": {"changes": "== notes.md\nNothing at all."}}]]
  > END
  write
  write
  put
    notes.md: replaced
    After the changes of this message:
    built: lib
  write
  bash
    (no output)
  put
    notes.md: replaced

`put` as a tool: the changes are its argument, and a call fails when `put`
does, with what it said.

  $ pi put <<'END'
  > [[{"call": "put", "arguments": {"changes": "a=lib\n== $a/a.ml @ one\nlet one = 10\n== $a/e.ml\nlet three = A.one + 2"}}],
  >  [{"call": "put", "arguments": {"changes": "== $b/a.ml\nlet one = 1"}}],
  >  [{"call": "put", "arguments": {"changes": "== lib/e.ml\nlet three = A.none"}}],
  >  [{"call": "put", "arguments": {"changes": "== lib/e.ml\nlet three = A.one"}},
  >   {"call": "write", "arguments": {"path": "lib/e.ml", "content": "let three = A.none\n"}}]]
  > END
  put
    lib/a.ml: one replaced
    lib/e.ml: created
    built: lib
  put failed
    ocai: $b/a.ml: no line b=DIRECTORY comes before the first section
    ocai: nothing was written
  put failed
    lib/e.ml: replaced
    dune build lib failed:
    File "lib/e.ml", line 1, characters 12-18:
    1 | let three = A.none
                    ^^^^^^
    Error: Unbound value "A.none"
    Hint: Did you mean "one"?
  put
    lib/e.ml: replaced
    built: lib
  write

The last message wrote a file that does not build, and nothing said so: of the
three features only `put` was on.

  $ cat lib/a.ml lib/e.ml && rm lib/e.ml
  let one = 10
  let three = A.none

`protect` refuses a change of a listed file by any of the three tools and under
any name of it, and leaves other files alone.

  $ printf '%s\n' '# given by the task' '' 'lib/a.ml' > .ocai-protected
  $ ln -s lib link && ln -s lib/a.ml alias.ml
  $ sed "s|HERE|$PWD|" <<'END' | pi - | sed "s|$PWD|HERE|"
  > [[{"call": "write", "arguments": {"path": "lib/a.ml", "content": "let one = 2\n"}},
  >   {"call": "edit", "arguments": {"path": "./lib/../lib/a.ml", "edits": [{"oldText": "10", "newText": "2"}]}},
  >   {"call": "edit", "arguments": {"path": "HERE/lib/a.ml", "edits": [{"oldText": "10", "newText": "2"}]}},
  >   {"call": "edit", "arguments": {"path": "link/a.ml", "edits": [{"oldText": "10", "newText": "2"}]}},
  >   {"call": "edit", "arguments": {"path": "alias.ml", "edits": [{"oldText": "10", "newText": "2"}]}}],
  >  [{"call": "put", "arguments": {"changes": "d=link\n== ${d}/a.ml ~\n10\n==>\n2\n== lib/f.ml\nlet f = 1"}}],
  >  [{"call": "write", "arguments": {"path": "lib/f.ml", "content": "let f = A.one\n"}}]]
  > END
  write failed
    lib/a.ml is listed in .ocai-protected and is not to be changed.
  edit failed
    lib/a.ml is listed in .ocai-protected and is not to be changed.
  edit failed
    lib/a.ml is listed in .ocai-protected and is not to be changed.
  edit failed
    lib/a.ml is listed in .ocai-protected and is not to be changed.
  edit failed
    lib/a.ml is listed in .ocai-protected and is not to be changed.
  put failed
    Nothing was written: lib/a.ml is listed in .ocai-protected and is not to be changed.
  write
    After the changes of this message:
    built: lib
  $ cat lib/a.ml && ls lib
  let one = 10
  a.ml
  b.ml
  c.ml
  dune
  f.ml

Without `./ocai` in the project the tool says so, and the check stays silent.

  $ rm ocai .ocai-protected
  $ pi - <<'END'
  > [[{"call": "put", "arguments": {"changes": "== lib/a.ml\nlet one = 1"}}],
  >  [{"call": "write", "arguments": {"path": "lib/f.ml", "content": "let f = 1\n"}}]]
  > END
  put failed
    There is no ./ocai in this project. Install it with `ocai bootstrap DIRECTORY`, then call put again.
  write
