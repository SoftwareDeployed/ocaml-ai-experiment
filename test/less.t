`sync --less` adds a section that asks agents to write fewer output tokens. It
is written in the project's terms, so it names only what the project has.

  $ mkdir app && cd app
  $ echo '(lang dune 3.12)' > dune-project
  $ echo '(library (name counters))' > dune
  $ echo 'let next n = n + 1' > counter.ml
  $ ../../bin/ocai.exe sync --less
  $ sed -n '/^## Writing less/,/^<!-- END/p' AGENTS.md | cut -c1-76 | sed 's/^$/~/'
  ## Writing less
  ~
  Output tokens are the cost of a task: every token you write, in files and in
  ~
  1. **Dense code.** Open the modules you call instead of qualifying each name
  2. **Few calls.** Create a file with one `write` call. Put all changes to an
  <!-- END ocai sync -->

A project that has tests is asked for one test of the agent's own, and a
project that has none is not.

  $ mkdir test && echo '(test (name counter_test))' > test/dune && echo 'let () = ()' > test/counter_test.ml
  $ ../../bin/ocai.exe sync
  $ sed -n '/^## Writing less/,/^<!-- END/p' AGENTS.md | grep -o '^[0-9]\. \*\*[A-Za-z ]*\.\*\*'
  1. **Dense code.**
  2. **Few calls.**
  3. **One test.**

The rule about the test asks for a test that stays in the tree, and gives way
only to a task that names the file its tests go into. The exception stands
last. In the one run in which it stood first, five attempts of twelve ran a
test of their own and removed it.

  $ grep -o '\*\*One test.\*\* [^:]*:' AGENTS.md
  **One test.** Write one test executable of your own, no more and no fewer, and leave it in the tree:
  $ grep -o 'The one exception: .*' AGENTS.md
  The one exception: where the task itself names the file that its tests go into, write them in that file, in the form it has, and nothing else of this rule holds.

Without a formatter it does not ask for code without layout. With one it names
the command, and for Reason sources the Reason forms.

  $ touch .ocamlformat
  $ ../../bin/ocai.exe sync --check
  ocai: AGENTS.md is out of date; run ./ocai sync
  [1]
  $ ../../bin/ocai.exe sync
  $ grep -o 'Format once at the end: .*' AGENTS.md
  Format once at the end: `ocamlformat --inplace FILES` for OCaml.
  $ echo 'let previous = n => n - 1;' > Step.re
  $ ../../bin/ocai.exe sync
  $ grep -o 'Format once at the end: .*' AGENTS.md
  Format once at the end: `refmt --in-place FILES` for Reason, `ocamlformat --inplace FILES` for OCaml. In Reason keep the space in `{ |`, since `{|` begins a string.
  $ grep -c 'in Reason `fun | A => … | B => …`' AGENTS.md
  1
  $ grep -o 'In Reason keep the space.*' AGENTS.md
  In Reason keep the space in `{ |`, since `{|` begins a string.

A long directory of the project is the example of a path worth naming once.

  $ mkdir -p packages/counters/native && echo 'let zero = 0' > packages/counters/native/zero.ml
  $ ../../bin/ocai.exe sync
  $ grep -o '\*\*Short paths.\*\*.*' AGENTS.md
  **Short paths.** Begin a shell command by naming each long directory once, as in `a=packages/counters/native`, and write `$a` after that.

The block keeps the section until it is taken out, and the check agrees with
either form.

  $ ../../bin/ocai.exe sync --check
  $ ../../bin/ocai.exe sync && grep -c '^## Writing less' AGENTS.md
  1
  $ ../../bin/ocai.exe sync --no-less && grep -c '^## Writing less' AGENTS.md
  0
  [1]
  $ ../../bin/ocai.exe sync --check
  $ ../../bin/ocai.exe sync --more 2>&1 | head -n 1
  Usage: ocai brief [DIR]

`sync --put` adds the same section with one rule changed: every change of a
step goes through `./ocai put`, which also formats and builds.

  $ ../../bin/ocai.exe sync --put
  $ grep -c '^## Writing less' AGENTS.md
  1
  $ sed -n '/One call for your changes/,/Look at several files/p' AGENTS.md | cut -c1-70 | sed 's/^$/~/'
  3. **One call for your changes.** `./ocai put` takes every change of a
  ~
     ```
     ./ocai put <<'EOF'
     a=packages/counters/native
     == $a/new_file.ml
     the whole text of a new file
     == $a/old_file.ml @ name
     the new text of the definition of name
     == $a/dune @ name
     the new text of the stanza with (name name)
     == $a/old_file.ml +
     text to add at the end
     == $a/old_file.ml ~
     text to find
     ==>
     its replacement
     EOF
     ```
  ~
     Keep the quotes of `'EOF'`: without them the shell reads the `$` an
  $ grep -o '`./ocai put` formats what it writes' AGENTS.md
  `./ocai put` formats what it writes
  $ ../../bin/ocai.exe sync --check
  $ ../../bin/ocai.exe sync && grep -c 'ocai put <<' AGENTS.md
  1
  $ ../../bin/ocai.exe sync --less && grep -c 'ocai put <<' AGENTS.md
  0
  [1]

`sync --put-tool` gives that rule for the `put` tool that the pi extension
registers: the same text of changes, as the argument of a tool and not as
the input of a command, so there is no here-document in it.

  $ ../../bin/ocai.exe sync --put-tool
  $ sed -n '/One call for your changes/,/Look at several files/p' AGENTS.md | cut -c1-70 | sed 's/^$/~/'
  3. **One call for your changes.** The `put` tool takes every change of
  ~
     ```
     a=packages/counters/native
     == $a/new_file.ml
     the whole text of a new file
     == $a/old_file.ml @ name
     the new text of the definition of name
     == $a/dune @ name
     the new text of the stanza with (name name)
     == $a/old_file.ml +
     text to add at the end
     == $a/old_file.ml ~
     text to find
     ==>
     its replacement
     ```
  ~
     Look at several files in one shell call, not one `read` call each.
  $ grep -o 'The `put` tool formats what it writes' AGENTS.md
  The `put` tool formats what it writes
  $ grep -c 'ocai put <<\|EOF' AGENTS.md
  0
  [1]

A plain `sync` keeps the form the block has, the check agrees with it, and
`--put` and `--less` change it.

  $ ../../bin/ocai.exe sync --check
  $ ../../bin/ocai.exe sync && grep -c 'The `put` tool takes' AGENTS.md
  1
  $ ../../bin/ocai.exe sync --put && grep -c 'The `put` tool takes' AGENTS.md
  0
  [1]
  $ ../../bin/ocai.exe sync --put-tool && ../../bin/ocai.exe sync --less && grep -c 'The `put` tool\|ocai put' AGENTS.md
  0
  [1]

The form of the rule is read in the generated block. An example that someone
wrote by hand elsewhere in the file does not change it.

  $ ../../bin/ocai.exe sync --put-tool
  $ printf '%s\n' '' '## Notes' '' "An older way: ./ocai put <<'EOF'" >> AGENTS.md
  $ ../../bin/ocai.exe sync && grep -c 'The `put` tool takes' AGENTS.md
  1
  $ ../../bin/ocai.exe sync --check

`sync --on-write` is for a session in which the pi extension formats and builds
after the `write` and `edit` calls of a message. The rules say so, in place of
the formatter to run at the end.

  $ ../../bin/ocai.exe sync --on-write
  $ grep -o 'as the syntax allows.*' AGENTS.md
  as the syntax allows. It is formatted after you write it, and then has the formatter's layout. In Reason keep the space in `{ |`, since `{|` begins a string.
  $ grep -o 'After the `write` and `edit` calls.*' AGENTS.md
  After the `write` and `edit` calls of a message the files they changed are formatted and their directories built, and the last result shows the first error. Do not run a formatter or `dune build` for that. Look at several files in one shell call, not one `read` call each.
  $ sed '/^## Notes/,$d' AGENTS.md | grep -c 'Format once at the end\|ocai put\|The `put` tool'
  0
  [1]
  $ ../../bin/ocai.exe sync --check
  $ ../../bin/ocai.exe sync && grep -c 'After the `write` and `edit` calls' AGENTS.md
  1
  $ ../../bin/ocai.exe sync --less && grep -c 'After the `write` and `edit` calls' AGENTS.md
  0
  [1]
