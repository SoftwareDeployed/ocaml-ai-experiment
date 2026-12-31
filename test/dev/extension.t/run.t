The pi extension, in real sessions of pi with a model that follows a script.
What is printed is what the model was given as the results of its calls.

  $ pi() { sh "$OLDPWD/session.sh" "$@"; }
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
    compiles: lib

The first error comes with the result, and the call itself has not failed: the
file is written. Here the change compiles, and a file that uses it does not.

  $ pi check <<'END'
  > [[{"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "1", "newText": "true"}]}}],
  >  [{"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "true", "newText": "1"}]}}]]
  > END
  edit
    After the changes of this message:
    compiles: lib/a.ml
    Errors in other files that Dune did not report before your changes:
    File "lib/c.ml", line 1, characters 10-15:
    1 | let two = A.one + 1
                  ^^^^^
    Error: The value "A.one" has type "bool" but an expression was expected of type
             "int"
  edit
    After the changes of this message:
    compiles: lib

What did not compile before is looked up ahead of the first change in a
directory, before any call of the message runs. So an old error is not taken for
a new one, in this message or a later one.

  $ echo 'let old = Nowhere.at_all' > lib/old.ml
  $ pi check <<'END'
  > [[{"call": "edit", "arguments": {"path": "lib/b.ml", "edits": [{"oldText": "C.two", "newText": "C.two + 1"}]}}],
  >  [{"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "1", "newText": "true"}]}}],
  >  [{"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "true", "newText": "1"}]}}]]
  > END
  edit
    After the changes of this message:
    compiles: lib/b.ml
  edit
    After the changes of this message:
    compiles: lib/a.ml
    Errors in other files that Dune did not report before your changes:
    File "lib/c.ml", line 1, characters 10-15:
    1 | let two = A.one + 1
                  ^^^^^
    Error: The value "A.one" has type "bool" but an expression was expected of type
             "int"
  edit
    After the changes of this message:
    compiles: lib/a.ml
  $ rm lib/old.ml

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
    does not compile: lib/d.re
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
    compiles: lib
  write
  bash
    (no output)
  put
    notes.md: replaced

The model is told of the check in its instructions, by the extension and not by a
file that other harnesses read as well. What it is told goes by the formatters
that are there. Where nothing can be built, here without `dune`, it is told
nothing and nothing is looked at.

  $ last() { printf '%s\n' '[[{"call": "write", "arguments": {"path": "lib/b.ml", "content": "let two = 2\n"}}]]'; }
  $ last | TOLD=$PWD/told pi check > /dev/null && cat told
  After the `write` and `edit` calls of a message an extension looks at the OCaml, Reason and Dune files they changed. The message's last result then says what came of it, after the words `After the changes of this message:`. Without these words nothing was looked at.
  - It type-checks those files wherever they are compiled, also where a build copies them, and shows the errors in them, and those in other files there that Dune did not report before your changes. Do not run `dune build` for that. It does not link, bundle or test, nor look at what uses them in other directories: do that yourself, once, when the work is done.
  - It formats a Reason file that is new, or has been in the formatter's layout. Do not run a formatter. Write such a file with as few line breaks and as little indentation as the syntax allows. In Reason keep the space in `{ |`, since `{|` begins a string.
  - A file with a layout of its own is left in it, and the result names it. There, write your change in the layout around it.
  $ last | TOLD=$PWD/told pi put > /dev/null && cat told
  nothing
  $ without() { echo "$PATH" | tr ':' '\n' | while read -r d; do [ -x "$d/$1" ] || echo "$d"; done | paste -s -d ':' -; }
  $ mkdir ../opam && printf '%s\n' '#!/bin/sh' "echo \"[ERROR] Command not found 'dune'\" >&2" 'exit 127' > ../opam/opam && chmod +x ../opam/opam
  $ last | PATH=$PWD/../opam:$(without dune) TOLD=$PWD/told pi check && cat told
  write
  nothing
  $ rm told

A file that was not in the formatter's layout at the last commit is left in its
own, so that a change of one line is a change of one line.

  $ git init -q . && printf 'let a=1;\n\n\nlet  b=2;\n' > lib/own.re && echo _build > .gitignore
  $ git add lib .gitignore dune-project && git -c user.name=t -c user.email=t@example.invalid commit -q -m first
  $ pi check <<'END'
  > [[{"call": "edit", "arguments": {"path": "lib/own.re", "edits": [{"oldText": "b=2", "newText": "b=3"}]}},
  >   {"call": "write", "arguments": {"path": "lib/new.re", "content": "let  c=4;\n"}}]]
  > END
  edit
  write
    After the changes of this message:
    formatted with refmt: 1
    left in their own layout: lib/own.re
    compiles: lib
  $ git diff lib/own.re | grep '^[-+][^-+]' && cat lib/new.re && rm lib/new.re
  -let  b=2;
  +let  b=3;
  let c = 4;

An extension that is loaded before this one can have replaced the whole prompt.
The model is told all the same.

  $ last | TOLD=$PWD/told pi check forced > /dev/null && head -n 1 told | cut -c1-60 && rm told
  After the `write` and `edit` calls of a message an extension

A pi that an app has started may have no `dune` on its PATH, and opam knows where
it is. What needs it runs through `opam exec --` then, and the model is told to do
the same. If that fails too, `put` says why. This stands in for opam.

  $ lacking=$PWD/../opam:$(without dune) && printf '%s\n' '[[{"call": "put", "arguments": {"changes": "== x.txt\nx"}}]]' | PATH=$lacking pi put
  put failed
    put cannot run: dune is not on the PATH, and opam exec -- dune fails: [ERROR] Command not found 'dune'. Nothing was changed.
  $ cat > ../opam/opam <<END
  > #!/bin/sh
  > [ "\$1 \$2" = "exec --" ] && shift 2 && PATH='$PATH' exec "\$@"
  > END
  $ printf '%s\n' '[[{"call": "write", "arguments": {"path": "lib/y.ml", "content": "let y = A.one\n"}}]]' | PATH=$lacking TOLD=$PWD/told pi check && grep opam told && rm -r told lib/y.ml ../opam
  write
    After the changes of this message:
    compiles: lib
  - `dune` and the formatters are not on the PATH. Run what needs them through opam, as in `opam exec -- dune build`.

Somebody else can write a file at the same time. If it holds more than the change
it is type-checked, and their part of it is not formatted. `put` has the calls of
its message run one after the other.

  $ pi check,put <<'END' && cat lib/shared.re && rm lib/shared.re
  > [[{"call": "write", "arguments": {"path": "lib/shared.re", "content": "let c = 4;\n"}}],
  >  [{"call": "edit", "arguments": {"path": "lib/shared.re", "edits": [{"oldText": "c = 4", "newText": "c=5"}]}},
  >   {"call": "bash", "arguments": {"command": "echo 'let  theirs=6;' >> lib/shared.re"}},
  >   {"call": "put", "arguments": {"changes": "== notes.md\nNothing."}}]]
  > END
  write
    After the changes of this message:
    formatted with refmt: 1
    compiles: lib
  edit
  bash
    (no output)
  put
    notes.md: replaced
    After the changes of this message:
    not formatted, since they do not hold just what was written: lib/shared.re
    compiles: lib
  let c=5;
  let  theirs=6;

Where a change is only proposed, and shown in an editor for review, the call
works and the file is as it was. Nothing is said of a build then: it would be of
the old file. If the file changes on disk it is looked at, whoever changed it.

  $ last | pi check staged
  write
    Pending review. Nothing written yet.
  $ pi check,put staged <<'END' && git checkout -q lib/a.ml
  > [[{"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "let one", "newText": ""}]}},
  >   {"call": "bash", "arguments": {"command": "echo 'let  theirs=6' >> lib/a.ml"}},
  >   {"call": "put", "arguments": {"changes": "== notes.md\nNothing."}}]]
  > END
  edit
    Pending review. Nothing written yet.
  bash
    (no output)
  put
    already so: notes.md
    After files that waited for review have changed on disk:
    compiles: lib

A change that waited for review is checked once it is on disk, together with the
others of the same prompt, since one can need the other. It is not formatted:
somebody has read it as it is.

  $ pi check staged <<'END' && cat lib/n.re && rm lib/n.re lib/m.ml
  > [[{"call": "write", "arguments": {"path": "lib/n.re", "content": "let  n=M.m;\n"}},
  >   {"call": "write", "arguments": {"path": "lib/m.ml", "content": "let m = 1\n"}}],
  >  [{"call": "accept", "arguments": {"path": "lib/n.re"}}],
  >  [{"call": "accept", "arguments": {"path": "lib/m.ml"}}]]
  > END
  write
    Pending review. Nothing written yet.
  write
    Pending review. Nothing written yet.
  accept
    lib/n.re is saved.
  accept
    lib/m.ml is saved.
    After files that waited for review have changed on disk:
    compiles: lib
  let  n=M.m;

So is a file that the agent writes again just as it was accepted, and a new one
that it changes once more while it waits.

  $ pi check,put staged <<'END' && rm lib/m.ml lib/n.ml
  > [[{"call": "write", "arguments": {"path": "lib/m.ml", "content": "let m = 1\n"}}],
  >  [{"call": "accept", "arguments": {"path": "lib/m.ml"}},
  >   {"call": "write", "arguments": {"path": "lib/m.ml", "content": "let m = 1\n"}},
  >   {"call": "put", "arguments": {"changes": "== notes.md\nNothing."}}],
  >  [{"call": "write", "arguments": {"path": "lib/n.ml", "content": "let n = 1\n"}}],
  >  [{"call": "edit", "arguments": {"path": "lib/n.ml", "edits": [{"oldText": "1", "newText": "A.none"}]}}],
  >  [{"call": "accept", "arguments": {"path": "lib/n.ml"}}]]
  > END
  write
    Pending review. Nothing written yet.
  accept
    lib/m.ml is saved.
  write
    Pending review. Nothing written yet.
  put
    already so: notes.md
    After files that waited for review have changed on disk:
    compiles: lib
  write
    Pending review. Nothing written yet.
  edit
    Pending review. Nothing written yet.
  accept
    lib/n.ml is saved.
    After files that waited for review have changed on disk:
    does not compile: lib/n.ml
    File "lib/n.ml", line 1, characters 8-14:
    1 | let n = A.none
                ^^^^^^
    Error: Unbound value "A.none"
    Hint: Did you mean "one"?

If one of them is turned down nobody says so. The others are checked when the next
prompt comes, and the model is given that with it. By then it has been told what
becomes of a change that waits for review.

  $ TOLD=$PWD/told pi check staged <<'END' && tail -n 1 told && rm told lib/m.ml
  > [[{"call": "write", "arguments": {"path": "lib/m.ml", "content": "let m = 1 + true\n"}},
  >   {"call": "edit", "arguments": {"path": "lib/a.ml", "edits": [{"oldText": "1", "newText": "2"}]}}],
  >  [{"call": "accept", "arguments": {"path": "lib/m.ml"}}],
  >  [],
  >  [{"call": "bash", "arguments": {"command": "echo at work again"}}]]
  > END
  write
    Pending review. Nothing written yet.
  edit
    Pending review. Nothing written yet.
  accept
    lib/m.ml is saved.
  message
    After files that waited for review have changed on disk:
    not on disk, since they wait for review or were turned down: lib/a.ml
    does not compile: lib/m.ml
    File "lib/m.ml", line 1, characters 12-16:
    1 | let m = 1 + true
                    ^^^^
    Error: The constructor "true" has type "bool"
           but an expression was expected of type "int"
  bash
    at work again
  - A file with a layout of its own is left in it, and the result names it. There, write your change in the layout around it.

One that is accepted while the agent is idle is checked when the next prompt comes.

  $ ACCEPT=lib/m.ml pi check staged <<'END' && rm lib/m.ml
  > [[{"call": "write", "arguments": {"path": "lib/m.ml", "content": "let m = A.none\n"}}],
  >  [],
  >  [{"call": "bash", "arguments": {"command": "echo at work again"}}]]
  > END
  write
    Pending review. Nothing written yet.
  message
    After files that waited for review have changed on disk:
    does not compile: lib/m.ml
    File "lib/m.ml", line 1, characters 8-14:
    1 | let m = A.none
                ^^^^^^
    Error: Unbound value "A.none"
    Hint: Did you mean "one"?
  bash
    at work again

A project installs the package in its `.pi/settings.json`, which also says which
of the three it uses. Here `put` is not among them, and there is no `./ocai`: the
program is built in the package.

  $ mkdir ../package && (cd ../../../.. && cp -L --parents package.json dune-project bin/dune bin/*.dune bin/*.ml pi-extension/dune pi-extension/*.ml pi-extension/*.ts "$OLDPWD/../package/")
  $ mv ocai kept && mkdir .pi
  $ echo '{"packages": [{"source": "../../package", "extensions": ["pi-extension/check.ts"]}]}' > .pi/settings.json

The skills of this repository are for those who work on it. They stay out of a
project, which takes a word in the package: pi would load them otherwise.

  $ grep '"skills"' ../package/package.json
      "skills": []

Sessions that start at once, as subagents do, build it at once, and Dune turns
away all but the first. The others try again. This stands in for such a moment.

  $ mkdir ../shim && REAL=$(command -v dune) && cat > ../shim/dune <<END
  > #!/bin/sh
  > case "\$*" in *main.exe*) [ -e busy ] || { touch busy; echo 'Error: Server returned error:'; echo 'Build requests require a watch-mode server. (error kind: Invalid_request)'; exit 1; };; esac
  > exec "$REAL" "\$@"
  > END
  $ chmod +x ../shim/dune && last | sed s/b.ml/z.ml/ | PATH=$PWD/../shim:$PATH pi project && rm -r ../shim lib/z.ml ../package/busy
  write
    After the changes of this message:
    compiles: lib
  $ TOLD=$PWD/told pi project <<'END' && head -n 1 told | cut -c1-60 && rm told
  > [[{"call": "write", "arguments": {"path": "lib/b.ml", "content": "let two = 1 + true\n"}}],
  >  [{"call": "put", "arguments": {"changes": "== lib/b.ml\nlet two = 2"}}],
  >  [{"call": "write", "arguments": {"path": "lib/b.ml", "content": "let two = A.one + 1\n"}}]]
  > END
  write
    After the changes of this message:
    does not compile: lib/b.ml
    File "lib/b.ml", line 1, characters 14-18:
    1 | let two = 1 + true
                      ^^^^
    Error: The constructor "true" has type "bool"
           but an expression was expected of type "int"
  put failed
    Tool put not found
  write
    After the changes of this message:
    compiles: lib
  After the `write` and `edit` calls of a message an extension

Without a word on which, it is all three. They know of each other: what `put`
changes is checked, and the model is told so.

  $ echo '{"packages": ["../../package"]}' > .pi/settings.json
  $ TOLD=$PWD/told pi project forced <<'END' && head -n 1 told | cut -c1-77 && rm -r told .pi ../package && mv kept ocai
  > [[{"call": "put", "arguments": {"changes": "== lib/b.ml\nlet two = A.one + true"}}],
  >  [{"call": "put", "arguments": {"changes": "== lib/b.ml\nlet two = A.one + 1"}}]]
  > END
  put
    lib/b.ml: replaced
    After the changes of this message:
    does not compile: lib/b.ml
    File "lib/b.ml", line 1, characters 18-22:
    1 | let two = A.one + true
                          ^^^^
    Error: The constructor "true" has type "bool"
           but an expression was expected of type "int"
  put
    lib/b.ml: replaced
    After the changes of this message:
    compiles: lib
  After the `write` and `edit` calls of a message, also those that `put` makes,

`put` takes the changes as its argument and makes them by calls of `write` and
`edit`. So the check looks at them as at any other, after the last call of the
message. If a section does not apply no file is changed.

  $ pi check,put <<'END'
  > [[{"call": "put", "arguments": {"changes": "a=lib\n== $a/a.ml @ one\nlet one = 10\n== $a/e.ml\nlet three = A.one + 2"}}],
  >  [{"call": "put", "arguments": {"changes": "== $b/a.ml\nlet one = 1"}}],
  >  [{"call": "put", "arguments": {"changes": "== lib/e.ml\nlet three = 3\n== lib/a.ml ~\nnot there\n==>\n1"}}],
  >  [{"call": "put", "arguments": {"changes": "== lib/e.ml\nlet three = A.none"}}],
  >  [{"call": "put", "arguments": {"changes": "== lib/e.ml\nlet three = A.one\n== lib/a.ml\nlet one = 10"}},
  >   {"call": "write", "arguments": {"path": "lib/e.ml", "content": "let three = A.none\n"}}]]
  > END
  put
    lib/a.ml: one replaced
    lib/e.ml: created
    After the changes of this message:
    compiles: lib
  put failed
    ocai: $b/a.ml: no line b=DIRECTORY comes before the first section
    ocai: nothing was written
  put failed
    ocai: lib/a.ml: the text to find is not in it
    ocai: nothing was written
  put
    lib/e.ml: replaced
    After the changes of this message:
    does not compile: lib/e.ml
    File "lib/e.ml", line 1, characters 12-18:
    1 | let three = A.none
                    ^^^^^^
    Error: Unbound value "A.none"
    Hint: Did you mean "one"?
  put
    lib/e.ml: replaced
    already so: lib/a.ml
  write
  $ cat lib/a.ml lib/e.ml && rm lib/e.ml
  let one = 10
  let three = A.none

From there on each file is on its own. Here one cannot be changed, the call says
so and fails, and the other is changed.

  $ chmod a-w lib/a.ml
  $ pi put <<'END' && chmod u+w lib/a.ml && cat lib/a.ml lib/k.ml && rm lib/k.ml
  > [[{"call": "put", "arguments": {"changes": "== lib/a.ml\nlet one = 1\n== lib/k.ml\nlet k = 1"}}]]
  > END
  put failed
    lib/k.ml: created
    lib/a.ml: not changed. Could not edit file: lib/a.ml. Error code: EACCES.
  let one = 10
  let k = 1

A file keeps what the change does not touch: its line endings, and the mark at
the beginning that some have. A line that is there several times is the right one.

  $ printf '\357\273\277let a = 1\r\nlet b = 2\r\n' > marked.ml && printf '%s\n' '- same' '- same' '- same' '- same' > list.md
  $ pi put <<'END' && od -An -c marked.ml && cat list.md && rm marked.ml list.md
  > [[{"call": "put", "arguments": {"changes": "== marked.ml ~\nb = 2\n==>\nb = 3\n== list.md\n- same\n- same\n- other\n- same"}}]]
  > END
  put
    marked.ml: text replaced
    list.md: replaced
   357 273 277   l   e   t       a       =       1  \r  \n   l   e
     t       b       =       3  \r  \n
  - same
  - same
  - other
  - same

A line that is taken out leaves no empty one. A path is one of the project, also
where pi's own tools would take it for the home directory.

  $ printf 'one\ntwo\nthree\n' > lines.txt && mkdir ../home && echo mine > ../home/a.txt
  $ HOME=$PWD/../home pi put <<'END' && cat lines.txt ../home/a.txt '~/a.txt' && rm -r lines.txt '~' ../home
  > [[{"call": "put", "arguments": {"changes": "== lines.txt\none\nthree\n== ~/a.txt\nof the project"}}]]
  > END
  put
    lines.txt: replaced
    ~/a.txt: created
  one
  three
  mine
  of the project

Where an editor shows changes for review, those of `put` are under review too. The
next change goes on from there, and not from the file on disk.

  $ pi check,put staged <<'END' && cat lib/a.ml && ls lib/n.ml
  > [[{"call": "put", "arguments": {"changes": "== lib/a.ml +\nlet two = 2\n== lib/n.ml\nlet n = 1"}}],
  >  [{"call": "put", "arguments": {"changes": "== lib/a.ml @ two\nlet two = 3\n== lib/n.ml +\nlet m = 2"}}],
  >  [{"call": "read_ide_draft", "arguments": {"path": "lib/a.ml"}}, {"call": "read_ide_draft", "arguments": {"path": "lib/n.ml"}}]]
  > END
  put
    lib/a.ml: added to
    lib/n.ml: created
    not on disk yet: lib/a.ml, lib/n.ml
    Pending review. Nothing written yet.
  put
    lib/a.ml: two replaced
    lib/n.ml: added to
    not on disk yet: lib/a.ml, lib/n.ml
    Pending review. Nothing written yet.
  read_ide_draft
    let one = 10
    let two = 3
  read_ide_draft
    let n = 1
    let m = 2
  let one = 10
  ls: cannot access 'lib/n.ml': No such file or directory
  [2]

If the text under review cannot be read whole, a change would lose the rest of it.
The call fails then. Here a line is too long for the tool that reads it.

  $ long=$(head -c 60000 /dev/zero | tr '\0' x)
  $ printf '%s\n' "[[{\"call\": \"write\", \"arguments\": {\"path\": \"long.txt\", \"content\": \"$long\"}}], [{\"call\": \"put\", \"arguments\": {\"changes\": \"== long.txt +\\nmore\"}}], [{\"call\": \"edit\", \"arguments\": {\"path\": \"long.txt\", \"edits\": [{\"oldText\": \"$long\", \"newText\": \"all there\"}]}}]]" | pi put staged
  write
    Pending review. Nothing written yet.
  put failed
    long.txt waits for review, and put cannot read the text there: line 1 is too long. Nothing was changed.
  edit
    Pending review. Nothing written yet.

Without a tool that reads it `put` leaves a blank file alone that waits for review:
it would write over the text there.

  $ : > blank.txt && pi put blind <<'END' && rm blank.txt
  > [[{"call": "put", "arguments": {"changes": "== blank.txt\nfirst"}}],
  >  [{"call": "put", "arguments": {"changes": "== blank.txt +\nsecond"}}]]
  > END
  put
    blank.txt: replaced
    not on disk yet: blank.txt
    Pending review. Nothing written yet.
  put failed
    blank.txt waits for review, and put cannot read the text there: this session has no tool for it. Nothing was changed.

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
    Nothing was changed: lib/a.ml is listed in .ocai-protected and is not to be changed.
  write
    After the changes of this message:
    compiles: lib
  $ cat lib/a.ml && ls lib
  let one = 10
  a.ml
  b.ml
  c.ml
  dune
  f.ml
  own.re

Where `protect` is not loaded the list is not looked at.

  $ printf '%s\n' '[[{"call": "put", "arguments": {"changes": "== lib/a.ml\nlet one = 11"}}]]' | pi put && echo 'let one = 10' > lib/a.ml
  put
    lib/a.ml: replaced

Nobody asked for the check, so it does not hold a session up. It is stopped
after a time, with all that it started. These stand in for `./ocai` and write
down the processes they are and start.

  $ rm ocai .ocai-protected
  $ fake() { printf '%s\n' '#!/bin/sh' 'case "$*" in *--formatters|*--look*) exit;; esac' 'echo $$ >> processes' "$@" > ocai && chmod +x ocai; }
  $ change() { rm -f lib/f.ml; printf '%s\n' '[[{"call": "write", "arguments": {"path": "lib/f.ml", "content": "let f = 1\n"}}]]'; }
  $ processes() { for p in $(cat processes); do if kill -0 "$p" 2> /dev/null; then echo runs; else echo ended; fi; done; rm processes; }
  $ fake 'echo building' 'sleep 300 &' 'echo $! >> processes' 'wait'
  $ change | OCAI_PI_SECONDS=1 pi check
  write
    After the changes of this message:
    The check was stopped after 1 s: whether they compile is not known.
    building
  $ processes
  ended
  ended

The look ahead of a change has a time of its own, for all the files of a message
together. The calls go ahead without it then.

  $ printf '%s\n' '#!/bin/sh' 'case "$*" in *--formatters) exit;; *--look*) echo $$ >> processes; sleep 300;; *) echo "looked at"; exit 1;; esac' > ocai && chmod +x ocai
  $ rm -f lib/f.ml && printf '%s\n' '[[{"call": "write", "arguments": {"path": "lib/f.ml", "content": "let f = 1\n"}}, {"call": "write", "arguments": {"path": "lib/f2.ml", "content": "let f = 1\n"}}]]' | OCAI_PI_SECONDS=1 pi check && rm lib/f2.ml
  write
  write
    After the changes of this message:
    looked at
  $ processes
  ended

One that does not end when it is told to is killed.

  $ fake "trap '' TERM" "sh -c 'trap \"\" TERM; echo \$\$ >> processes; while :; do sleep 1; done' &" 'wait'
  $ change | OCAI_PI_SECONDS=1 pi check
  write
    After the changes of this message:
    The check was stopped after 1 s: whether they compile is not known.
  $ processes
  ended
  ended

One that left the group is out of reach, and holds the pipes besides. The
session goes on without it.

  $ fake 'setsid sh -c '\''echo $$ > away; exec sleep 300'\'' &' 'wait'
  $ change | OCAI_PI_SECONDS=1 pi check
  write
    After the changes of this message:
    The check was stopped after 1 s, and something it started may still run: whether they compile is not known.
  $ processes; kill "$(cat away)" && rm away
  ended

A session that ends takes a check with it, also one that does not want to end,
long before the check's own time is up. Here the signal comes to pi itself.

  $ in_time() { grep 'did not end' said || echo 'pi ended in time'; rm said; }
  $ fake 'sleep 300 &' 'echo $! >> processes' 'kill -TERM "$PPID"' 'wait'
  $ change | pi check > said 2>&1; in_time
  pi ended in time
  $ processes
  ended
  ended
  $ fake "trap '' TERM" "sh -c 'trap \"\" TERM; echo \$\$ >> processes; while :; do sleep 1; done' &" 'sleep 1' 'kill -TERM "$PPID"' 'wait'
  $ change | pi check > said 2>&1; in_time
  pi ended in time
  $ processes
  ended
  ended

Of two calls that a script makes at once the second waits for its turn. When the
session ends before that, it is not started.

  $ two() { printf '%s\n' '[[{"call": "codemode", "arguments": {"code": "return await Promise.allSettled([tools.put({changes: \"a\"}), tools.put({changes: \"b\"})]);"}}]]'; }
  $ fake 'echo done'
  $ two | pi put codemode > said 2>&1; in_time
  pi ended in time
  $ processes
  ended
  ended
  $ fake 'kill -TERM "$PPID"' 'sleep 300'
  $ two | pi put codemode > said 2>&1; in_time
  pi ended in time
  $ processes
  ended

A check that fails without a word says that much. One that cannot be started at
all is off from the beginning.

  $ fake 'exit 3' && change | pi check && rm processes
  write
    After the changes of this message:
    The check ended with 3 and said nothing: whether they compile is not known.
  $ chmod -x ocai && change | pi check
  write

Without a program to run the tool says so, and the check stays silent.

  $ rm ocai
  $ pi - <<'END'
  > [[{"call": "put", "arguments": {"changes": "== lib/a.ml\nlet one = 1"}}],
  >  [{"call": "write", "arguments": {"path": "lib/f.ml", "content": "let f = 1\n"}}]]
  > END
  put failed
    put cannot run: spawn ./ocai ENOENT. Nothing was changed.
  write
