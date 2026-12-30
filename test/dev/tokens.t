`tokens` counts what text costs a model to write. It splits the text the way
the vocabulary's tokenizer does, then merges bytes by rank. The vocabulary is
not in the repository, so these tests use a small one of their own: the 256
bytes and four merges.

  $ for i in $(seq 0 255); do printf "$(printf '\\%03o' "$i")" | base64; done | awk '{ print $0 " " NR - 1 }' > vocabulary
  $ n=256; for token in le let ' x' '=>'; do echo "$(printf '%s' "$token" | base64) $n"; n=$((n + 1)); done >> vocabulary
  $ export OCAI_VOCABULARY=$PWD/vocabulary

A word takes the character before it, digits go by threes, punctuation is a
run that may start with one space, a line break ends the white space before
it, and the last space of an indentation goes with what follows.

  $ printf 'let x1 = HTTPServer.get(a, "b")\n  if x then y\n\n\tdon'"'"'t 1209600 ((f)) /* c */\n' > sample
  $ ../../bin/tokens.exe --pieces sample | paste -sd' ' -
  "let" " x" "1" " =" " HTTPServer" ".get" "(a" "," " \"" "b" "\")\n" " " " if" " x" " then" " y" "\n\n" "\tdon't" " " "120" "960" "0" " ((" "f" "))" " /*" " c" " */\n"

A piece that is in the vocabulary is one token. Otherwise its bytes are joined
pair by pair, lowest rank first: ` let` becomes a space and `let`, and ` =>` a
space and `=>`.

  $ printf 'let x => let\n' | ../../bin/tokens.exe
  7
  $ printf 'let' > a && printf 'x => x' > b && ../../bin/tokens.exe a b -
        1  a
        4  b
        0  -
        5  total

`--session` says where the output tokens of a session went, from what the
model sent: code by kind of file, comments, paths, the JSON around the
arguments, text to find and commands.

  $ cat > sent.jsonl <<'END'
  > {"output":200,"reasoning":4,"ms":900,"parts":[{"thinking":"let"},{"call":"write","arguments":{"path":"lib/a.ml","content":"(* x *)\nlet x\n"}},{"call":"edit","arguments":{"path":"lib/a.mli","edits":[{"oldText":"let","newText":"(** x *)\nlet x"}]}}]}
  > {"output":40,"reasoning":0,"ms":300,"parts":[{"call":"bash","arguments":{"command":"dune build lib/a.ml 'x/y'"}},{"text":"let"}]}
  > END
  $ ../../bin/tokens.exe --session sent.jsonl
  sent.jsonl: 240 output tokens reported, 3 tool calls
         4    1.7%  implementation code
         0    0.0%  test code
         3    1.2%  interface signatures
         0    0.0%  build files
         0    0.0%  recorded test output
         7    2.9%  documentation comments of interfaces
         6    2.5%  other comments
        25   10.4%  paths
        87   36.2%  argument names and JSON structure
         3    1.2%  JSON escaping of file text
         0    0.0%  JSON escaping of commands
         1    0.4%  text to find, in edits
        17    7.1%  shell commands without their paths
         1    0.4%  messages to the user
         4    1.7%  reasoning
        82   34.2%  not accounted
  $ ../../bin/tokens.exe --session --json sent.jsonl | cut -c1-74
  {"file":"sent.jsonl","reported":240,"calls":3,"tokens":{"implementation co

Without a vocabulary it says how to get one.

  $ OCAI_VOCABULARY=nowhere ../../bin/tokens.exe a
  ocai: no vocabulary at nowhere. Run ./ocai tokens --fetch once, or set OCAI_VOCABULARY.
  [1]
  $ ../../bin/tokens.exe --bogus 2>&1 | head -n 1
  Usage: ocai tokens [FILE...]

Letters, marks and numbers are told apart in every script, as the tokenizer's
pattern has them: an Arabic comma goes with the word after it, a mark goes
with the punctuation before it, and numbers of any script go by threes.

  $ printf 'مرحبا،العالم' | ../../bin/tokens.exe --pieces | wc -l
  2
  $ printf '!!\314\201a' | ../../bin/tokens.exe --pieces
  "!!\204\129"
  "a"
  $ printf '١٢٣٤' | ../../bin/tokens.exe --pieces | wc -l
  2

A piece of any length is merged exactly. Bytes that are not UTF-8 are
counted and do no harm.

  $ printf '%5000s' '' | tr ' ' 'x' | ../../bin/tokens.exe
  5000
  $ printf 'let\377\376 let\303' | ../../bin/tokens.exe
  6

The text given to `./ocai put` in a shell call is counted as what it is: the
lines that address a change as paths, the rest as the text of files.

  $ cat > put.jsonl <<'END'
  > {"output":120,"reasoning":0,"ms":1,"parts":[{"call":"bash","arguments":{"command":"./ocai put <<'EOF'\na=lib/core\n== $a/a.ml\nlet x\n== $a/test/t.ml @ x\nlet x\n== $a/b.md ~\nlet\n==>\nx\nEOF"}}]}
  > END
  $ ../../bin/tokens.exe --session put.jsonl | grep -v ' 0  '
  put.jsonl: 120 output tokens reported, 1 tool calls
         5    4.2%  implementation code
         3    2.5%  test code
        60   50.0%  paths
        17   14.2%  argument names and JSON structure
        10    8.3%  JSON escaping of file text
         2    1.7%  text to find, in edits
        16   13.3%  shell commands without their paths
         7    5.8%  not accounted

So is text that the shell writes to a file. Text for another program stays a
command.

  $ cat > shell-write.jsonl <<'END'
  > {"output":90,"reasoning":0,"ms":1,"parts":[{"call":"bash","arguments":{"command":"cat > lib/a.mli <<'EOF'\nlet x\nEOF\npython3 - <<'PY'\nlet x\nPY"}}]}
  > END
  $ ../../bin/tokens.exe --session shell-write.jsonl | grep -v ' 0  '
  shell-write.jsonl: 90 output tokens reported, 1 tool calls
         3    3.3%  interface signatures
         9   10.0%  paths
        14   15.6%  argument names and JSON structure
         5    5.6%  JSON escaping of file text
        41   45.6%  shell commands without their paths
        18   20.0%  not accounted

The tool `put` of the pi extension takes the same text as its argument, and
it is sorted the same way. The line that calls `./ocai put` and the word that
ends its text are not there to be counted.

  $ cat > put-tool.jsonl <<'END'
  > {"output":120,"reasoning":0,"ms":1,"parts":[{"call":"put","arguments":{"changes":"a=lib/core\n== $a/a.ml\nlet x\n== $a/test/t.ml @ x\nlet x\n== $a/b.md ~\nlet\n==>\nx"}}]}
  > END
  $ ../../bin/tokens.exe --session put-tool.jsonl | grep -v ' 0  '
  put-tool.jsonl: 120 output tokens reported, 1 tool calls
         5    4.2%  implementation code
         3    2.5%  test code
        54   45.0%  paths
        17   14.2%  argument names and JSON structure
         8    6.7%  JSON escaping of file text
         2    1.7%  text to find, in edits
        31   25.8%  not accounted

`--commands` says what the shell commands of a session were for, by the
program each one runs. The text given to `./ocai put` is not a command.

  $ cat > shell.jsonl <<'END'
  > {"output":200,"reasoning":0,"ms":1,"parts":[{"call":"bash","arguments":{"command":"a=lib/core; rg -n x $a | head -5; ./ocai show X $a && dune build $a 2>&1 | tail -3; git status"}},{"call":"bash","arguments":{"command":"refmt --in-place a.re\n./ocai put <<'EOF'\n== a.ml\nlet x; dune\nEOF\necho \"done; not git\""}}]}
  > END
  $ ../../bin/tokens.exe --commands shell.jsonl
  shell.jsonl: 200 output tokens reported, 2 shell calls
        27   13.5%  looking at files
        18    9.0%  ./ocai lookups
        18    9.0%  ./ocai put
        20   10.0%  dune
        21   10.5%  formatters
        11    5.5%  git
        10    5.0%  names for paths
        23   11.5%  other

`--mine` says what a shorthand could save in the sources under a directory:
the module prefixes they write, with what opening each module would save where
that pays, and the lines with a name in them that they write most often. Each
source is counted again with the prefix left out. Comments and the text of
strings do not count, with a tag or without, and neither does the module that
an `open` or an `open!` names. A prefix after a value counts, as in
`user.Auth.role`.

  $ mkdir src
  $ cat > src/a.ml <<'END'
  > (* Dream.get in a comment, (* and Dream.get in one inside it *) *)
  > (* A string in a comment, "*)", does not end it: Dream.get *)
  > open Lwt.Syntax
  > open! Lwt.Infix
  > let a = Dream.get "/a" handler
  > let b = Dream.get "Dream.post" handler
  > let c = Dream.post {|Dream.get|} handler
  > let d = Dream.post {sql|Dream.get |} Dream.get|sql} handler
  > let e = Auth.Anonymous
  > let f user = user.Auth.role
  > END
  $ cat > src/b.re <<'END'
  > /* Dream.get in a comment, /* and in one inside it */ Dream.get */
  > // Dream.get in another
  > let a = Dream.get("/a", handler);
  > let a = Dream.get("/b", handler);
  > let a = Dream.get("/c", handler);
  > END
  $ ../../bin/tokens.exe --mine --top 3 src | sed 's/^$/~/'
  2 sources, 550 tokens of code.
  ~
  Module prefixes, by what opening the module would save in the sources where that pays.
  An estimate for each prefix on its own: the source is counted again with that prefix left
  out, and what an open would shadow is not checked.
     uses  files  tokens   saved  prefix
        7      2      42      19  Dream
        2      1      10       0  Auth (pays in 0)
  ~
  Lines with a name in them that are written three times or more, by what they cost in all:
    times  tokens   total  line
        3      29      87  let a = Dream.get(" ", handler);
  $ ../../bin/tokens.exe --mine nowhere 2>&1
  ocai: no OCaml or Reason sources under nowhere
  [1]
  $ ../../bin/tokens.exe --mine 2>&1 | head -n 1
  Usage: ocai tokens [FILE...]
