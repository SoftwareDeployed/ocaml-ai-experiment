# Output tokens: where they go, and a plan to write less

The [four Resync runs](../resync-sessions/README.md) showed that looking things up faster is worth a few percent. A session's time is mostly the tokens the model writes: a median 32 s per 1,000 output tokens across the 32 measured sessions (27.5 to 40.8). This document counts where those tokens go, tests what OCaml's own features can remove, sets out a plan, and reports what the measured runs made of it.

**The measured runs put numbers on the levers.** Most are on the Resync task with its hidden suites, one is on a second task and one on a third. Every attempt passes its hidden suites or reports, the other gates are reported with each run, and each difference is taken within the blocks of one run:

| Change | Run | Output tokens | Time |
| --- | --- | --- | --- |
| A generated section that asks the agent to write less | first, six blocks | 7.5% fewer (−22 to 904 tokens: not established) | no difference seen |
| The task's interfaces already in the tree, on top of the section | first | 25% fewer (632 to 2,054 tokens) | 24% less (17 to 63 s) |
| Both, against the current tooling | first | 30% fewer (957 to 2,611 tokens) | 26% less (14 to 76 s) |
| One call for all the changes of a step, `./ocai put`, on top of both | second, eight blocks | 8% fewer (−25 to 766 tokens: not established) | 17% less (−0.3 to 51 s: not established) |
| Both, with a second model, `anthropic/claude-sonnet-5-6` | third, four blocks | 20% fewer (87 to 7,305 tokens) | 41% less (61 to 94 s), most of it in one call of the control that builds a demo |
| The new module in OCaml syntax instead of Reason, with both | fourth, six blocks | no saving seen in a session (412 more to 424 fewer); the implementation code sent, the measure, is 4% smaller (−2 to 65 tokens: not established) | no difference seen |
| The section on a second task: one OCaml file, graded by 48 reports | fifth, eight blocks | 15% fewer (70 to 156 tokens) | 23% less (1.1 to 7.8 s) |
| The section on a third task: a change to existing code, with its tests | sixth, eight blocks | 9% fewer (22 to 108 tokens) | 12% less (−0.4 to 5.5 s: not established) |
| `./ocai put` on top of it, on the third task | sixth | 3% fewer (−48 to 89 tokens: not established) | no difference seen |
| A test kit in the tree, on top of the section and the interfaces, on the Resync task | seventh, six blocks | 8% fewer (47 to 697 tokens) | 8% less (−3.5 to 27.4 s: not established) |
| `./ocai put` with the second model, on top of the section and the interfaces | eighth, four blocks | 12% more (4,426 fewer to 8,472 more: not established) | no difference established |
| `put` as a tool of the harness instead of a shell command, with the second model | ninth, six blocks | 8% more (1,928 fewer to 4,448 more: not established) | no difference established |
| The harness formats and builds after the writes of a message, by a pi extension, on top of the section and the interfaces | tenth, six blocks | 9.5% fewer (109 to 786 tokens) | 17% less (1.5 to 52.7 s) |
| The same again, with all output tokens as the measure | eleventh, ten blocks | 9.4% fewer (151 to 775 tokens) | 14% less (7.2 to 36.7 s) |

On the Resync task the section is worth less than a pilot had suggested. The pilot was compared with sessions of the day before, and the control arm of the first run wrote 8% fewer tokens than the same arm had then with the same request. A check then found the same drop with the tooling of that day unchanged. So only arms of one run can be compared. What the section did do, in the arm that had nothing else, is make every agent test both guards of the task and leave all but one of its sources formatted.

**What the language itself gives.** The question this started from was whether OCaml's symbolic operators and its application without parentheses make code cheaper to write.

- **A symbol costs what a word costs.** `>>=` is one token and so is `request`. An operator of one's own pays only if the tokenizer already knows it, and in the modules the agents wrote no name is repeated often enough to earn a shorthand.
- **A quoted string pays, and the agents mostly write it already.** A file is sent inside a JSON string, where every quote inside a plain string literal is escaped twice. `{|…|}` spares that: 12 tokens against 20 for a small JSON literal. Eight plain strings with an escaped quote in them are all that 54 sessions sent.
- **The syntax pays a little.** Asked for the same module in OCaml instead of Reason, the agents sent 32 tokens fewer of implementation code, the measure set beforehand, and the interval reaches zero by a hair (−2 to 65): not established. The finished module, the second measure, is 70 tokens smaller of 683 (21 to 118), with a median 21.5 opening parentheses on disk where a Reason module has 72. No saving was seen in a session, of which the module is an eighth.
- **Dense code pays as far as the agent follows it.** With the section the Resync module came out 24 tokens smaller on disk (6 to 41), 3%, and the agents kept `Dream.` on every name. On the second task, where the program is nearly all of the output, they opened the module they called, and the programs came out 82 tokens smaller (49 to 116), 12.5%.
- **Layout is probably the largest part, where a formatter puts it back.** With the section the Resync module as the agents sent it fell from a mean 705 tokens to 571, 134 fewer (114 to 154), where on disk it is 24 smaller. The formatter added a mean 112 tokens to what they had sent, mostly line breaks and indentation.

**Most of the tokens are not code.** Code is a third of what an agent writes. Another 31% is packaging: paths, JSON escaping, argument names, text to find. A tenth is not accounted for, and what is known of it points to the framing of calls. Documentation that the request already contained is another 11%. So OCaml's syntax is one lever among several, and the plan below uses them all.

## Where the tokens go

Median of the 32 sessions of the four runs, 6,653 output tokens and 40.5 tool calls per session, as [`./ocai tokens --session`](#step-0-count-tokens-in-the-repository) counts what the model sent.

| What the model wrote | Tokens | Share |
| --- | ---: | ---: |
| Implementation code | 932 | 14.0% |
| Test code | 809 | 12.2% |
| Interface signatures | 309 | 4.6% |
| Build files | 188 | 2.8% |
| Documentation comments of interfaces | 761 | 11.4% |
| Other comments | 31 | 0.5% |
| Paths, in tool arguments and in commands | 775 | 11.6% |
| Argument names and JSON structure of tool calls | 526 | 7.9% |
| JSON escaping of file text: `\n` and `\"` | 434 | 6.5% |
| JSON escaping of commands | 15 | 0.2% |
| Text to find, in edits | 262 | 3.9% |
| Shell commands without their paths | 514 | 7.7% |
| Messages to the user | 103 | 1.5% |
| Reasoning | 216 | 3.2% |
| Not accounted: call framing, tokenizer differences, paths the archive shortened | 635 | 9.5% |

- **Code is 34%**: a median 2,246 tokens of implementation, tests, signatures and build files.
- **Packaging is 31%**: a median 2,040 tokens of paths, JSON structure, escaping and text to find. None of it is program text.
- **A tenth is not accounted for**: 635 tokens that the API reports and no text explains. It is the framing of calls, the difference between this tokenizer and the model's, and the paths the archive shortened. It falls with the calls: by 146 tokens in the second run, where `put` took away twelve of them.
- **The interface documentation is the task's own text.** The request spells out one interface in full. 23 of the 32 sessions typed it out word for word and the others shortened it, one of them by half.

## What a token is

Three measurements correct the first intuitions about brevity.

**Tokens are not characters.** A common word is one token at any length, and a symbol is not cheaper than a word.

| One token each | More |
| --- | --- |
| `request`, `req`, `r`, `handler`, `location`, `lifetime` | `redirect_to` 2, `auth_state_to_json` 4, `with_dream_middleware` 5, `universal_reason_react_auth_dream` 7 |
| `>>=` `>>` `<$>` `<*>` `\|>` `@@` `%` `=~` `-->` `==>` `//` `!!` `^` `@` | `\|?` 2, `>>\|` 2, `let*` 2, `>\|=` 3, `<\|>` 3, `let%lwt` 4, `a.%{b}` 5 |
| `get` | `Dream.get` 2, `Melange_json.to_string` 5, `Server_builder.with_dream_middleware` 7 |

So single-letter names save nothing, and an operator pays only if the tokenizer already knows it. What costs is the number of words in a name and the number of nodes in the expression.

**Syntax pays when it is written, not when it is translated.** The 64 Reason implementation and test files the agents wrote, converted to OCaml by `refmt` and laid out by `ocamlformat`, take 5% more tokens, not fewer: `f (g x) (h y)` is 9 tokens and `f(g(x), h(y))` is 7. What an agent writes in OCaml itself is another matter, and the [fourth run](#fourth-measured-run-the-syntax-itself) measured it: the finished module is 10% smaller in OCaml than in Reason (21 to 118 tokens), and the saving in what the agents sent falls just short of established. Written with OCaml's idioms the same module is 17% smaller than dense Reason and 30% smaller than the reference. An [earlier trial](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up) found the same from the other side: the same agent wrote 24% more tokens in Reason syntax than in OCaml.

**Layout costs twice.** A line break and its indentation are tokens, and inside a JSON tool argument each break is `\n` and each quote `\"`. The sources of a session cost 3,272 tokens as sent and 2,687 written without line breaks, 585 fewer or 9% of the session. OCaml and Reason do not care about layout, and `ocamlformat` and `refmt` put it back.

### What OCaml's features are worth

Tokens for the same thing written two ways.

| Feature | Long form | Short form | Tokens |
| --- | --- | --- | ---: |
| Deriver | a hand-written JSON codec for a two-field record | `[@@deriving json]` | 94 → 18 |
| Infix bind and `function` | `Lwt.bind(f(x), r => switch (r) { \| Ok(u) => … \| Error(e) => … })` | `f x >>= function Ok u -> … \| Error e -> …` | 31 → 15 |
| Binding operators | nested `match` on two results | `let* user = find id in let* role = check user in …` | 33 → 20 |
| Or-pattern with a local open | two `exception` branches | `with Melange_json.(Of_json_error _ \| Of_string_error _) -> …` | 30 → 16 |
| `function` | `fun x -> match x with A -> 1 \| B -> 2` | `function A -> 1 \| B -> 2` | 15 → 10 |
| No lambda | `List.iter (fun x -> f x) xs` | `List.iter f xs` | 10 → 4 |
| Record update | every field listed | `{ t with middlewares = m :: t.middlewares }` | 23 → 15 |
| Punning | `{ id = id; role = role }`, `f ~status:status ~path:path` | `{ id; role }`, `f ~status ~path` | 9 → 5, 8 → 5 |
| Optional arguments | `Option.value` on each | `?(store = Memory)` | 26 → 22 |
| `open` | `Dream.get`, `Dream.post`, … | `open Dream` | 1 less per use |
| Inference | `let add (x : int) (y : int) : int = x + y` | `let add x y = x + y` | 18 → 8 |
| `include` | three functions of a module passed on under their own names | `include Hashtbl`, which passes on the rest of the module too | 25 → 4 |
| Polymorphic variant | a declared type and a `function` on its constructors | the same `function` on `` `Active `` and `` `Suspended `` | 25 → 19 |
| Pattern in the parameter | `let label user = let { id; role } = user in …` | `let label { id; role } = …` | 18 → 13 |
| Operator as a function | `List.map (fun x -> x * 2) xs` | `List.map (( * ) 2) xs` | 12 → 9 |
| Knowing the library | ``Dream.respond ~status:`Unauthorized ""`` | ``empty `Unauthorized`` | 7 → 3 |
| No layout | as formatted | on as few lines as the syntax allows, then the formatter | 8% less, 18% as sent |

What does not pay: one-letter names, a short alias for a module whose name is already one token, `>|=`, custom index operators, `let%lwt` where `let*` or `>>=` will do, a pipeline in place of nested calls, which costs the same 13 tokens for four functions, a `when` guard in place of an `if`, 16 against 14, and translating Reason to OCaml without changing how it is written.

A quoted string, `{|…|}`, pays where the text has quotes in it. In a tool call the file is itself inside a JSON string, so each `\"` of a plain string is written `\\\"`: the literal `{"id":"u1","role":1}` costs 20 tokens there as a plain string and 12 as a quoted one. Without a quote in it the quoted string costs a token more, and a literal such as `[1]` costs the same either way. The agents mostly write it so. In the 54 sessions of the first four runs eight plain strings have an escaped quote in them, in seven sessions, and a quoted string would save two tokens at most on each.

## Prototype: the same module three ways

[`AuthSession`](../resync-sessions/reference.patch) from the Resync task, graded by the task's hidden suite. The agents' own versions are a median 691 tokens.

| Version | Tokens | As sent in a tool call | Without layout, as sent | Hidden suite |
| --- | ---: | ---: | ---: | --- |
| Reference, Reason, without its three comments | 698 | 839 | 633 | 11 of 11 |
| [Dense Reason](prototypes/AuthSession.dense.re) | 586 | 712 | 526 | 11 of 11 |
| [Dense OCaml](prototypes/AuthSession.dense.ml) | 485 | 550 | 446 | 11 of 11 |

With its comments the reference is 759 tokens, 906 as sent. The dense OCaml version has full-word names and is 30% smaller in tokens than the reference without comments. Sent without layout it is 446 tokens against 839, 47% smaller. The same module with one-letter names is 490 tokens, five more than with full words. It opens `Dream`, `Auth` and `Lwt.Infix`, uses `>>= function`, or-patterns and one-line matches, and calls `empty` where the reference calls `respond` with an empty body.

A [test that prints](prototypes/transcript_test.ml) what it observes is 572 tokens against 858 for an agent's Alcotest file with the same checks. Dune compares the output with [`transcript_test.expected`](prototypes/transcript_test.expected), and `dune promote` writes that file, so the model writes no expected values.

## Pilot: a brief on writing less

The [first measured run](#first-measured-run-the-brief-and-the-interfaces-in-the-tree) corrects this section. It compares eight sessions with sessions of the day before, which the run shows to be unsafe: against a control of the same day the brief is worth 441 tokens and not the 1,200 to 1,900 that the table below suggests. The pilot is kept for what it found about the brief itself.

The plain arm of the Resync task, with a brief appended to the request: [the first](brief-first.md) for sessions 1 to 4 and [the second](brief.md) for sessions 5 to 8. Nothing else changed: no CLI, no new tool. The second condition also starts with the given interface of `AuthSession` and the two new declarations of `Server_builder` already in the tree.

| Session | Brief | Interfaces in the tree | Output tokens | Seconds | Hidden suites | Given documentation |
| --- | --- | --- | ---: | ---: | --- | --- |
| 1 | first | no | 4,440 | 137 | pass | dropped |
| 2 | first | no | 4,642 | 136 | pass | dropped |
| 3 | first | yes | 3,846 | 123 | pass | in the tree |
| 4 | first | yes | 4,609 | 147 | pass | in the tree |
| 5 | second | no | 5,540 | 161 | pass | kept in full |
| 6 | second | no | 4,837 | 135 | pass | kept, slightly shortened |
| 7 | second | yes | 3,582 | 116 | pass | in the tree |
| 8 | second | yes | 4,080 | 131 | pass | in the tree |
| 16 plain sessions of the runs | none | no | 6,789 (5,368 to 7,748) | 215 (180 to 272) | pass | in full in 7, shortened in 9 |

- **The first brief had a defect.** It said to comment only what the code cannot show, and both agents dropped the documentation the task had given for the interface: 720 of the tokens they saved. The second brief says to keep it, and both agents did.
- **Where sessions 5 and 6 differ from the baseline budget:** test code 809 → about 310, escaping 434 → about 175, implementation 932 → about 755, argument names and JSON structure 526 → about 415, and no `read` calls at all. Paths and shell commands together did not shrink: a median 1,324 in the baseline, 1,612 and 1,205 in the two sessions. Reading moved from `read` calls into shell commands.
- **With the interfaces in the tree** the interface text disappears from the output: a median 1,067 tokens in the baseline and 38 in sessions 7 and 8.
- **Times follow the tokens.** Session 7 wrote 53% of the baseline's tokens in 54% of its time.
- **The tests are shorter, and they check less than the earlier sessions' did.** Six sessions wrote a printing test of 42 to 60 lines that records 6 to 16 observations, where a plain baseline test is a median 96 lines. One of the six checks the JSON codecs, which 27 of the 32 baseline sessions did. Three check that a guard refuses a request without a session, which 16 did, and none that the role guard refuses another role, which six did. Two sessions wrote no test of their own, which the brief allowed and one baseline session also did. The measured run shows that the codec checks went with the day and not with the brief: one of six attempts checks them in every arm, the control included.
- **Nothing was left unformatted.** Every source the eight sessions changed is exactly as `refmt` or `ocamlformat` writes it, and with the second brief the lint reports what it reports for the baseline.

What is left in sessions 7 and 8, about 3,800 tokens: implementation 725, shell commands 715, paths 680, argument names and JSON structure 420, text to find 260, build files 135, tests 0 and 265.

## Plan

The measure is the output tokens the API reports for a session, with the hidden suites as the gate. Between sessions they vary by 8% (a standard deviation of 521), and by 640 between the arms of a pair. At that spread four pairs can show a difference of about 1,350 tokens and six pairs one of about 900 (two-sided 5%, power 80%). Each run reports the mean difference with its 95% interval, and time with it.

Each step is measured against the step before it, in pairs, and not against the baseline of this document. The estimates in the table are of what a step removes from what the step before leaves.

Every step has the same gates:

- all hidden suites pass;
- documentation given by the task is kept word for word;
- the agent's own test covers the behaviours the task lists, and someone other than its author reads the promoted output;
- `./ocai lint` reports no more findings than the arm it is compared with;
- the files are as the formatter writes them.

| Step | What | Estimate before | Measured |
| --- | --- | ---: | --- |
| 0 | Count tokens in the repository | prerequisite | done |
| 1 | The brief, generated by `./ocai sync --less` | −1,200 to −1,900 | −441, 7.5% (−22 to 904) |
| 2 | Nothing given is retyped | −1,000 to −1,300 | −1,343, 25% (632 to 2,054) |
| 3 | Dense OCaml: rules, a small prelude, a token lint | −100 to −300 | the rules: −128 of the implementation code as sent (88 to 168), −24 of the module on disk (6 to 41); OCaml syntax for the module: −32 of the implementation code sent (−2 to 65: not established), −70 of the module on disk (21 to 118), and no saving seen in a session; a prelude and a lint are not built |
| 4 | Printing tests and a test kit | not known | the recipe is in step 1; the kit: −158 of the test code (8 to 308), −372 a session, 8% (47 to 697) |
| 5 | Cheaper calls: `./ocai put` | −600 to −900 | −370, 8% (−25 to 766), and 17% of the time (−0.3 to 51 s); on the maintenance task −21 (−48 to 89); with the second model +2,023 (−4,426 to 8,472), and as a tool of the harness +1,260 more (−1,928 to 4,448) |
| 6 | All together, a second task, a second model | 3,300 or less | steps 1 and 2 together: 4,083 a session, 30% below the control; a second model: 20% below its control; a second task: 15% below its control (70 to 156 tokens) |

The estimates were made from the pilot, before anything was measured. Those of steps 1 and 5 lean on its comparison with the earlier day.

### Step 0: count tokens in the repository

**Done.** The first numbers of this document came from scripts outside the repository. They are now counted here, from what is archived: [`sent.jq`](../resync-sessions/sent.jq) keeps what the model sent in each session, and every archived session and [pilot](pilot) has its `sent.jsonl`.

1. `./ocai tokens FILE...` counts the tokens of files or of standard input. [`tokens.ml`](../../bin/tokens.ml) is byte-pair encoding in OCaml over the published `o200k_base` vocabulary, which `./ocai tokens --fetch` downloads once. On 21 files of this repository, sources, prose, patches and archives, and on 52 samples in other scripts and of awkward shapes, it gives the same count as [tiktoken](https://github.com/openai/tiktoken) for every one and splits them into the same pieces as the tokenizer's own pattern.
2. `./ocai tokens --session SENT.jsonl` prints the budget of one session, and [`budget.jq`](budget.jq) the medians over many. [`results.sh`](results.sh) stores it for every attempt of a run.
3. `./ocai tokens --dictionary` prints which operators are one token and what some twenty OCaml forms cost, for the vocabulary in use, since every model family has its own.

```sh
./ocai tokens --fetch
./ocai tokens --session --json experiments/resync-sessions/run*/pair*/*/sent.jsonl \
  | jq -s -r -f experiments/output-tokens/budget.jq
```

Four things differ from the first count. Reasoning is counted once, as the larger of the tokens the API reports for it and the text it shows. What a text costs is counted in the call it was sent in: the tokens of the arguments with the text, less their tokens without it, so that the rows of a call add up to the call. A path in a command is any unquoted word with a slash, so `$a/js` counts as one. And the archive shortens the machine's absolute paths, a median 88 tokens a session that the model did send and that are now in the last row.

### Step 1: the brief

1. `./ocai sync --less` adds a section on writing less to the block it generates in `AGENTS.md`. It derives the section from the project: the formatter commands that exist (`refmt`, and `ocamlformat` where there is an `.ocamlformat`), a long directory of the project as the example of a path to name once, the recipe for a printing test, few calls. Without a formatter it does not ask for code without layout. **Done**, with `less.t`.
2. The rule on comments names what to keep: documentation of interfaces, word for word, and reasons the code cannot show. The rule on tests asks for one observation for each behaviour the task lists. **Done.**
3. Measured run: [six blocks](#first-measured-run-the-brief-and-the-interfaces-in-the-tree) with the current CLI in every arm and the section in two.

The two pilot sessions wrote a mean 5,190 tokens.

### Step 2: nothing given is retyped

1. The trial harness gets a variant that starts with the task's interfaces in the tree, as the pilot did. It is a different task setup and is reported as one. **Done**: an arm of `trial.sh` whose name ends in `_given`.
2. `./ocai intf FILE` writes the interface of an implementation, from the signature the compiler inferred and the comments in the implementation, for the tasks in which the agent designs the interface. `show` already prints that signature. **Not built**: this task gives its interface, so nothing here could measure it.
3. `./ocai new lib|test NAME DIR` writes a Dune stanza that follows the project's naming, since a library name here is 7 tokens and is written twice. **Not built**: build files are 150 tokens a session, and `put` writes a stanza and an empty file in the call that writes the sources.

The four pilot sessions wrote a median 3,960 tokens. That setup is not tooling, and step 6 reports it apart.

### Step 3: dense OCaml

1. **Rules**, added to the brief: `open` what you call; `>>=` and `function`; or-patterns with a local open; punning; `{ t with … }`; no lambda around a function; derivers before hand-written code; optional arguments with defaults; operators only from the one-token column; full words for names.
2. **OCaml syntax for new server-only modules**, where the project allows it. In Resync that is a decision for its owner. The [fourth run](#fourth-measured-run-the-syntax-itself) measured it.
3. **A small prelude**, opened for a directory by one line of Dune, `(env (_ (flags (:standard -open Kit))))`, which was tested. It holds only what mining shows to be frequent and what costs one token: candidates are `>>` for composition, `<$>` for mapping a promise, and `show` for printing tests. `./ocai bootstrap --kit` installs it.
4. **Mining**: `./ocai tokens --mine DIR` lists the repeated shapes that cost the most tokens in a project, which is how [Token Sugar](https://arxiv.org/abs/2512.08266) chose its shorthands. Resync has 922 `None` branches, 1,200 uses of `Js.` and 618 of `React.`. **Done**, with `tokens.t`: it prints the module prefixes the sources write, with what opening each module would save, and the lines they write most often.
5. **A token lint**: `./ocai lint --tokens` names a long form, its short form and the tokens between them. It advises and does not fail.
6. **`./ocai fmt`** formats what changed, so that writing without layout ends in one short command.

Measured on the tokens of implementation and test code, and on the number of failed builds: dense code must not cost more turns.

**Where it stands.** The rules are in the section, and the first run measured them: implementation code 920 → 791 tokens, tests 589 → 480. The module the agents wrote, as they left it, is a median 675 tokens with the rules and 711 without, against 586 for the dense Reason prototype and 485 for the dense OCaml one. So the rules took less than a third of the way to the prototype. What is left is mostly not syntax: the agents kept `Dream.` on every name in spite of the first rule, and wrapped the cross-site refusal in a JSON answer that the prototype leaves to the library. What mining finds, with `./ocai tokens --mine`:

- **In what the agents write there is little for a shorthand.** In the 16 modules of the second run no qualified name occurs more than three times in a module, and no line with a name in it is written more than twice. The one shape that repeats is a module prefix. Opening `Dream`, `Melange_json` and `Auth` would save an estimated 260, 125 and 50 tokens over the sixteen, 27 in a module of 670, and `Dream`, which the first rule asks to open and the prototype opens, was opened in none of the 64 modules of the Resync runs.
- **In Resync as a whole there is a little.** Outside its generated icons the packages are 215,649 tokens of code at the commit the task starts from. Their 260 module prefixes cost 14,443 tokens, most of all `Alcotest`, `Lwt` and `Js.Promise`, and opening each module in every source where that pays would save an estimated 11,080, 5%. No line is worth a shorthand: the one that costs most in all, the head of an Alcotest case, is 13 tokens written 104 times.
- **These savings are estimates, made for each prefix on its own.** `--mine` counts each source again with that prefix left out and the module opened at its top, on the text without comments and strings. It does not check what an open would shadow, and the prefixes of one source are not rewritten together.
- **A token lint for five long forms would have little to name.** [`long-forms.sh`](long-forms.sh) searches the files that the 64 attempts of the Resync runs created for five patterns and prints each match. It finds one function that only matches on its argument, no label and no record field that repeats its name, and seven lambdas whose body is one call that ends with their argument, in five attempts, two of them around a function with an optional argument. `Lwt.bind` or `Lwt.map` is written out 21 times, all in four of the eight attempts of the second model. Each of these forms costs a few tokens, and a pattern cannot tell whether the short form would mean the same.

So a prelude and a token lint are **not built**: the first has no name to shorten and the second next to nothing to flag. Writing without layout did cost turns, through the [Reason trap](#first-measured-run-the-brief-and-the-interfaces-in-the-tree), which the section now names. `put` formats what it writes, so there is no `./ocai fmt`. The syntax itself was measured in the fourth run: in OCaml the agents sent 32 tokens fewer of implementation code (−2 to 65: not established), the finished module is 70 smaller (21 to 118), and no saving was seen in a session.

### Step 4: printing tests

The pilot showed the form works and the coverage does not look after itself. So this step starts from what a test has to cover.

1. The brief asks for one observation for each behaviour the task lists, and the gate checks it.
2. `./ocai new test` creates the `(test)` stanza and the empty `.expected` file.
3. A test kit in the project for its own domain, here a client for a Dream handler that keeps cookies and prints each answer. The [invoice task](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up) showed that a helper pays when the agent need not look it up, so the kit's interface goes into the summary.

**Where it stands.** The recipe is in the section and the first run measured it: every attempt of the arm that had the section alone wrote a printing test, 480 tokens against 589, that checks both guards. `./ocai new test` is **not built**, for the reason above. The kit was measured in the [seventh run](#seventh-measured-run-a-test-kit), as a module of 20 lines in the starting tree of the trial: the agents sent 158 tokens fewer of test code (8 to 308) and 372 fewer in a session (47 to 697), every one of them used it, and the tests cover the same five behaviours. Whether Resync gets such a module is its owner's to decide.

### Step 5: cheaper calls

1. **`./ocai put`** reads every change of a step on standard input: a whole file, the new text of one definition or Dune stanza found by its name, text to add at the end, or a replacement of text. A directory is named once at the top and used as `$a`. Nothing is written unless every section applies. It then formats, builds the directories it touched and prints the first error. One call replaces a dozen `write` and `edit` calls, their paths, their text to find, and the format and build calls after them. **Done**, with `put.t`.
2. **`./ocai sync --put`** writes the section with a rule that asks for it, and the arm `put` of `trial.sh` starts with that. **Done.**
3. **Only then** look at what the harness itself can do, such as a write tool whose argument is not JSON.

**Where it stands.** The [second run](#second-measured-run-one-call-for-the-changes) measured it: 8% fewer tokens and 17% less time, each just short of established, and 44% fewer calls. The estimate before had been 600 to 900 tokens, and the run shows why it was high: the agents kept writing text to find, 139 sections of 184, and a path on every section, so only the calls themselves got cheaper. The form that replaces a definition by its name was used once. On the maintenance task, in the [sixth run](#sixth-measured-run-a-third-task), `put` made a median two calls where there were five and a saving of tokens is not established. With the second model, in the [eighth run](#eighth-measured-run-one-call-for-the-changes-with-the-second-model), the agents used it beside the shell and wrote no fewer tokens that four blocks can see: half of their `put` commands ended in an error, and one of them cost a second sending of the whole batch. Offered to that model as a tool of the harness, by a [pi extension](../../pi-extension/ocai.ts), `put` was called and saved nothing that six blocks can see in the [ninth run](#ninth-measured-run-put-as-a-tool-of-the-harness): the errors of the shell were gone in both arms, and the tool had one of its own. The check of that extension asks nothing of the agent: the harness formats and builds after the writes of a message. With the first model it saved 9.5% of the tokens and 17% of the time in the [tenth run](#tenth-measured-run-the-harness-formats-and-builds), for the most part in messages that had formatted, built or tested. The [eleventh run](#eleventh-measured-run-the-whole-session-as-the-measure) set out to confirm that and did: over the 16 blocks of both it is 9.4% of the tokens (252 to 663) and 15% of the time (12.4 to 35.3 s). What is left for the harness is the escaping of file text in a JSON argument, a median 202 tokens a session in the `less_given` arm of the second run, as the budget counts it on each argument that was sent. Counted apart from that on the same text, escaping only its line breaks costs a median 137 tokens and only its quotes 54; the two need not add up to the first. The language has done most of its part here: the agents mostly write strings that hold quotes as quoted strings, and the section has them leave out the line breaks a formatter puts back. The rest only a tool whose argument is not JSON would take away. That is for the harness to offer and was not built here.

### Step 6: together, and elsewhere

Six pairs or more with everything, against the current CLI. The run that starts with the interfaces in the tree is reported apart from the one that does not, since that part is how a task is handed over and not tooling. Then a second task in another project, since everything here was designed from traces of one task. Then a second model family, with its own dictionary.

**Where it stands.** The section and the interfaces together were measured against the current CLI in the first run: 30% fewer tokens and 26% less time. `put` was measured on top of them in the second. A second model wrote 20% fewer tokens with the two in the [third run](#third-measured-run-another-model). On a second task, the invoice task of this repository, the section saved 15% of the output tokens and 23% of the time in the [fifth run](#fifth-measured-run-a-second-task). On a third, a change to existing code with its tests, it saved 9% of the output tokens in the [sixth run](#sixth-measured-run-a-third-task). Both of those tasks are small, and a second large task in another project is still to do.

## First measured run: the brief, and the interfaces in the tree

Steps 1 and 2 are measured together, in blocks of three attempts with the order rotating from block to block.

| Arm | What the agent starts with |
| --- | --- |
| `ocai` | the current CLI and the summary `./ocai sync` generates, as in the fourth Resync run |
| `less` | the same, with the section that `./ocai sync --less` adds |
| `less_given` | as `less`, and the two interfaces the task gives are already in the tree, which the request says |

The plan, written before the run: six blocks on the Resync sessions task and its suites, from the commit that freezes `sync --less` and these arms, reported whatever the outcome.

- **The measure** is the output tokens the API reports. Step 1 is `ocai` minus `less` within a block and step 2 is `less` minus `less_given`, each as a mean with its 95% interval over the six blocks. Seconds are reported the same way.
- **The gates**, counted for each arm: the hidden suites pass; `AuthSession.rei` and the two declarations of `Server_builder` are as the task gives them, whatever the line breaks; no changed source differs from what the formatter writes; the lint reports no more findings than in the `ocai` arm.
- **Tests.** For each arm, how many of the agents' own tests check the codecs, the 401 and 403 guards, sign-out and the cross-site refusal. The promoted output of every printing test is read against the task by the operator, and what is wrong in it is listed.

Where the section costs something that the gates do not see, the run should show it in the last point.

### Result

Six blocks, 18 attempts, one after another on one machine, all from commit `d4378ca` and all with the model of the Resync runs. Every attempt passes the hidden suites. The run is archived in [`run1`](run1) and summarized by [`results.sh`](results.sh) in [`run1/results.json`](run1/results.json).

| Block | Order | `ocai` tokens | `less` tokens | `less_given` tokens | `ocai` s | `less` s | `less_given` s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | ocai, less, less_given | 6,235 | 5,206 | 4,260 | 186 | 174 | 141 |
| 2 | less, less_given, ocai | 6,198 | 5,304 | 3,146 | 197 | 178 | 97 |
| 3 | less_given, ocai, less | 5,623 | 5,521 | 3,596 | 156 | 158 | 109 |
| 4 | ocai, less, less_given | 5,595 | 5,587 | 3,854 | 165 | 155 | 130 |
| 5 | less, less_given, ocai | 5,712 | 5,611 | 4,866 | 174 | 168 | 142 |
| 6 | less_given, ocai, less | 5,838 | 5,326 | 4,775 | 159 | 175 | 148 |
| Mean | | 5,867 | 5,426 | 4,083 | 173 | 168 | 128 |

| Step, within blocks | Output tokens saved, mean | 95% interval | Fewer tokens in | Seconds saved, mean | 95% interval |
| --- | ---: | --- | ---: | ---: | --- |
| The section: `ocai` → `less` | 441 (7.5%) | −22 to 904 | 6 of 6 | 4.9 (3%) | −8.4 to 18.2 |
| The interfaces: `less` → `less_given` | 1,343 (25%) | 632 to 2,054 | 6 of 6 | 40.0 (24%) | 17.1 to 62.9 |
| Both: `ocai` → `less_given` | 1,784 (30%) | 957 to 2,611 | 6 of 6 | 44.9 (26%) | 13.7 to 76.0 |

- **The section alone saves 7.5% of the tokens, and six blocks do not establish it.** It wrote fewer tokens in every block, but the interval reaches zero, and no time was saved that this run can see. The pilot had suggested 1,200 to 1,900 tokens.
- **The pilot was compared with another day.** The `ocai` arm here got the request of the fourth Resync run, byte for byte. It wrote a mean 5,867 tokens, where the four sessions of that run had written 6,381 a day earlier, 8% more, and one of its six tests checks the codecs, where three of those four had. So only arms of one run can be compared, and the pilot's comparison with the earlier sessions overstated the section. Two things had changed in between, the day and one line of the CLI's help, and [a check](#a-check-on-the-control-the-day-or-a-line-of-help) found the drop without the line.
- **Starting with the interfaces in the tree saves 25% of the tokens and 24% of the time.** Both intervals are clear of zero. Part of it is a test not written: two of the six attempts wrote none. In the four blocks where the attempt wrote a test the saving is 994 tokens, in the other two 2,042.
- **Both together save 30% of the tokens and 26% of the time** against the current tooling.

The gates and the tests, for each arm:

| Per arm | `ocai` | `less` | `less_given` |
| --- | ---: | ---: | ---: |
| Attempts that pass the hidden suites | 6 of 6 | 6 of 6 | 6 of 6 |
| `AuthSession.rei` as the task gives it | 6 of 6 | 6 of 6 | 6 of 6 |
| The two declarations as the task gives them | 6 of 6 | 6 of 6 | 6 of 6 |
| Changed sources left unformatted, all attempts | 18 | 1 | 0 |
| Lint findings, lowest to highest | 24 to 24 | 20 to 24 | 20 to 24 |
| Wrote a test of its own | 6 of 6 | 6 of 6 | 4 of 6 |
| Its test checks that a guard refuses a request without a session, 401 | 2 | 6 | 2 |
| that the role guard refuses another role, 403 | 0 | 6 | 3 |
| sign-out | 6 | 6 | 4 |
| the cross-site refusal | 6 | 6 | 3 |
| the codecs | 1 | 1 | 1 |
| Turns, median | 24.5 | 24.5 | 21 |
| Calls to `write`, `edit`, `read` and the shell, median | 4, 10, 6, 13 | 5, 12, 0, 14 | 4, 11, 2, 14 |

- **The section made the tests check more.** In the arm that had it alone every attempt checks both guards. Without it two of six check the one and none the other. Its test code is still smaller, 480 tokens against 589.
- **It left all but one of its sources formatted**, where every `ocai` attempt left three unformatted.
- **With the interfaces in the tree the test is at risk.** The section said "at most one test", and two attempts took that as none. Of the four that wrote one, two check both guards. It now says "one test, no more and no fewer", from the next run on.
- **Writing without layout has a trap in Reason.** A `switch` written on one line easily begins with `{|`, which is the start of a string. The formatter then fails and the agent needs a turn to see why: in two of the six `less` attempts and four of the six `less_given` attempts, and in none of the control. The section now says to keep the space, from the next run on.
- **The recorded output of the ten printing tests was read against the task, line by line.** None records a wrong behaviour. Two have a line that needs the source to be understood: a request that still carries the cookie of before the sign-in and is anonymous, as the task requires. One, in block 4 of `less_given`, records only sign-in, session and sign-out, with no guard and no refusal.
- **Gates that were not met.** One source of the `less` arm was left unformatted. In `less_given` two attempts wrote no test, and of the four tests two do not check both guards.
- **The given text was checked twice.** The grade files of this run carry the harness's first check, which read a signature that the formatter had wrapped anew as changed and says "no" in ten attempts. [`results.sh`](results.sh) compares without white space, and a separate comparison of the eleven comments of the interface, word for word and in order, found no difference in any of the 18 attempts.

Where the tokens went, as the median of each arm:

| Median tokens per attempt | `ocai` | `less` | `less_given` |
| --- | ---: | ---: | ---: |
| Implementation code | 920 | 791 | 808 |
| Test code | 589 | 480 | 358 |
| Interface signatures | 379 | 299 | 40 |
| Build files | 182 | 151 | 153 |
| Documentation comments of interfaces | 761 | 761 | 0 |
| Other comments | 33 | 21 | 13 |
| Paths | 630 | 617 | 609 |
| Argument names and JSON structure | 416 | 405 | 419 |
| JSON escaping of file text | 406 | 250 | 148 |
| JSON escaping of commands | 16 | 14 | 14 |
| Text to find, in edits | 243 | 250 | 247 |
| Shell commands without their paths | 539 | 633 | 565 |
| Messages to the user | 102 | 107 | 103 |
| Reasoning | 151 | 169 | 165 |
| Not accounted | 467 | 432 | 441 |
| All output tokens, median | 5,775 | 5,424 | 4,057 |

- **The section saves in the code and its escaping**: implementation 920 → 791, tests 589 → 480, signatures 379 → 299, escaping 406 → 250. For the implementation code that is established: 128 tokens fewer within blocks, with an interval from 88 to 168. Most of it is probably layout: the module the task asks for is 134 tokens smaller as the agents sent it (114 to 154) and 24 smaller on disk (6 to 41), and the formatter added a mean 112 tokens to what they had sent. It moved reading from six `read` calls into the shell, where commands grew from 539 to 633 tokens.
- **It did not touch the packaging**: paths, argument names and text to find are together a median 1,286 tokens without it and 1,306 with it.
- **What is left with both** is 4,057 tokens, of which those three rows are a median 1,278 and shell commands 565. That is what the second run is about.

What the shell commands were for, by the program each one runs (`./ocai tokens --commands`), paths included:

| Median tokens per attempt | `ocai` | `less` | `less_given` |
| --- | ---: | ---: | ---: |
| Looking at files: `rg`, `head`, `sed` and the like | 331 | 427 | 348 |
| `./ocai` lookups | 334 | 160 | 160 |
| `dune` | 122 | 80 | 89 |
| Formatters | 0 | 58 | 64 |
| `git` | 37 | 28 | 25 |
| Names for paths, `a=some/directory` | 0 | 124 | 129 |
| Other | 37 | 113 | 89 |

- **Looking things up is an eighth of what is left**: a median 521 tokens in `less_given`. With the section the agents call `./ocai` half as much and read with `rg` and `head` instead, for fewer tokens in all.
- **Naming a directory once in each call buys little.** The names cost 124 tokens, and the paths row, which includes them, is 617 with them and 630 without.

### A check on the control: the day, or a line of help

The control arm of this run differs from the same arm a day earlier in two ways. One is the day. The other is the help of the CLI, which every agent of that arm reads once: since the `--less` option exists, `./ocai help` says in one line that the option "adds a section on writing fewer output tokens". The request is the same byte for byte.

The plan, written before the check: five blocks of two attempts at the `ocai` arm, one with the CLI of the fourth Resync run and one with the CLI of this run, the order alternating ([`control.sh`](control.sh)). If both write what the control of this run wrote, the difference is the day's. If the older CLI writes what it wrote a day earlier, it is the line's, and the line is itself a finding.

**The drop is there without the line.** Ten attempts, all passing, archived in [`control`](control). A diagnostic session ran beside the first two blocks, so the times of those are less clean than the tokens.

| The `ocai` arm with this request | Sessions | Output tokens, mean | Seconds, mean |
| --- | ---: | ---: | ---: |
| A day earlier, in the fourth Resync run | 4 | 6,381 | 228 |
| The control of the first run | 6 | 5,867 | 173 |
| This check, the CLI of the fourth Resync run | 5 | 5,936 | 185 |
| This check, the CLI of the first run, with the line | 5 | 6,038 | 187 |

- **With the CLI of the fourth Resync run the sessions wrote 445 tokens fewer than that run had a day earlier**, with an interval from 89 to 802 for two groups of sessions that are not paired. Request, CLI, harness, task and suites are the same files for those nine sessions. What differs is when they ran, and whatever changed on the provider's side in between.
- **The line shows no effect, and the check is too small to exclude one.** With it the sessions wrote 103 tokens more, with an interval from 546 fewer to 751 more.
- **What the agents tested moved too.** Their tests check the codecs in three of the four sessions of the fourth Resync run, in one of the six of the control and in six of the ten here.

The 16 sessions of that arm in all four Resync runs wrote a mean 6,485 tokens, but their requests are not the same: the summary in the request changed with the tooling, and only the fourth run had this one. The requests of the plain arm are the same file in all four runs, and its four sessions wrote means of 6,575, 7,316, 6,780 and 6,298 tokens from one run to the next.

So a run is compared within itself, and its control is run again every time.

## Second measured run: one call for the changes

What a session still spends after the first two steps is mostly packaging. [`./ocai put`](#step-5-cheaper-calls) takes every change of a step in one call, and `./ocai sync --put` asks for it.

| Arm | What the agent starts with |
| --- | --- |
| `less_given` | the section on writing less, and the task's two interfaces in the tree |
| `put_given` | the same, with the rule of the section that asks for `./ocai put` in place of `write` and `edit` calls |

Both arms have the section as corrected after the first run: it asks for exactly one test.

The plan, written before the run: eight blocks of the two arms, from the commit that freezes `put`, with the order alternating, reported whatever the outcome. At the spread of the first run eight blocks can show a difference of about 600 tokens.

One attempt of the `put_given` arm was run first and is not counted, to see that the rule can be followed at all. It could: three `./ocai put` calls and no `write` or `edit`, 14 tool calls and 4,037 tokens, every suite passing. One of the three calls failed on the Reason trap above, after which the section got its warning, `put` names the trap when the formatter fails on it, and the example in the section shows the form with text to find, which the agent had used for most of its changes.

- **The measure** is the output tokens the API reports: `less_given` minus `put_given` within a block, as a mean with its 95% interval.
- **What `put` is for**, counted in each arm: calls to `write`, `edit` and `./ocai put`; the tokens spent on paths, on argument names and JSON structure, and on text to find; and how many `put` calls failed, since a call that has to be sent again costs more than it saves.
- **The gates** of the first run, and how many attempts wrote the one test.

### Result

Eight blocks, 16 attempts, one after another on one machine, all from commit `ff0d908`. Every attempt passes the hidden suites. The run is archived in [`run2`](run2).

| Block | Order | `less_given` tokens | `put_given` tokens | `less_given` s | `put_given` s |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | less_given, put_given | 4,537 | 3,801 | 171 | 110 |
| 2 | put_given, less_given | 4,388 | 4,269 | 160 | 127 |
| 3 | less_given, put_given | 4,631 | 4,769 | 137 | 131 |
| 4 | put_given, less_given | 4,515 | 3,904 | 174 | 119 |
| 5 | less_given, put_given | 4,110 | 4,110 | 123 | 131 |
| 6 | put_given, less_given | 4,704 | 4,264 | 153 | 165 |
| 7 | less_given, put_given | 5,100 | 3,866 | 190 | 129 |
| 8 | put_given, less_given | 4,133 | 4,172 | 130 | 120 |
| Mean | | 4,515 | 4,144 | 155 | 129 |

| Step, within blocks | Output tokens saved, mean | 95% interval | Fewer tokens in | Seconds saved, mean | 95% interval |
| --- | ---: | --- | ---: | ---: | --- |
| One call for the changes: `less_given` → `put_given` | 370 (8%) | −25 to 766 | 5 of 8 | 25.6 (17%) | −0.3 to 51.4 |

- **`put` saves 8% of the tokens and 17% of the time, and eight blocks leave both just short of established.** Each interval reaches zero by a hair. It wrote fewer tokens in five blocks, the same in one and more in two.
- **It cuts the calls by 44%.** A median 15.5 tool calls against 27.5, and 15 turns against 20.5. No attempt with the rule made a `write` or an `edit` call: 2 to 8 `put` calls did the work, a median 3.
- **The saving is in the calls, not in the addresses.** Argument names and JSON structure fell from 344 tokens to 150 and what is not accounted, mostly the framing of calls, from 369 to 223. Paths did not move, 623 and 622, and neither did text to find, 237 and 230.
- **The agents used it as a batch of edits.** Of the 184 sections they sent, 139 find a text and replace it, 36 write a whole file, 8 add at the end and one replaces a definition by its name. To replace by name is to write the whole definition again, and for a small change the text to find is cheaper.
- **Eight of the 28 `put` calls ended in an error.** In seven the code they wrote did not compile, which `put` said in the same call and which would otherwise have taken a call to `dune`. In one the agent asked `put` for its usage. In three of the seven the hint about `{|` was printed for a file whose strings were meant as strings; it now looks at what stands before the brace.

The gates and the tests, for each arm:

| Per arm | `less_given` | `put_given` |
| --- | ---: | ---: |
| Attempts that pass the hidden suites | 8 of 8 | 8 of 8 |
| `AuthSession.rei` and the two declarations as the task gives them | 8 of 8 | 8 of 8 |
| Changed sources left unformatted, all attempts | 0 | 0 |
| Lint findings, lowest to highest | 20 to 24 | 20 to 24 |
| Wrote a test of its own | 8 of 8 | 8 of 8 |
| Its test checks the codecs, both guards, sign-out and the cross-site refusal | 8 of 8 | 8 of 8 |
| Turns, median | 20.5 | 15 |
| Calls to `write`, `edit`, `read` and the shell, median | 4, 10, 0, 13 | 0, 0, 0.5, 13.5 |
| Calls to `./ocai put` | none | 2 to 8 |
| Calls that ended in an error, median | 0 | 1 |

- **The Reason trap did not come back.** With the warning in the section none of the 16 attempts ran into `{|`, where six of twelve had in the first run.
- **Asked for exactly one test, every attempt wrote one, and a thorough one.** All 16 check the codecs, both guards, sign-out and the cross-site refusal, where one of the six `less_given` attempts of the first run checked the codecs and two wrote no test. The tests are a median 849 tokens, against 358 in that arm of the first run. Two runs are not to be compared closely, and two things changed in the section between them, the wording about the test and the warning about Reason. The thoroughness costs about what the tests grew by.
- **The recorded output of the 16 tests was read against the task, line by line.** None records a wrong behaviour. Six have a line that needs the source to be understood, each of them a request that carries a cookie from before a sign-in or made with another secret, and anonymous as the task requires. The given text was compared word for word as in the first run, with no difference in any attempt.

Where the tokens went, as the median of each arm:

| Median tokens per attempt | `less_given` | `put_given` |
| --- | ---: | ---: |
| Implementation code | 775 | 780 |
| Test code | 856 | 845 |
| Interface signatures | 39 | 77 |
| Build files | 173 | 166 |
| Other comments | 11 | 6 |
| Paths | 623 | 622 |
| Argument names and JSON structure | 344 | 150 |
| JSON escaping of file text | 202 | 251 |
| JSON escaping of commands | 14 | 11 |
| Text to find, in edits | 237 | 230 |
| Shell commands without their paths | 554 | 521 |
| Messages to the user | 100 | 107 |
| Reasoning | 156 | 120 |
| Not accounted | 369 | 223 |
| All output tokens, median | 4,526 | 4,141 |

What `put` did not change is what the agents write in order to know what to write: looking at files and `./ocai` lookups are together a median 487 tokens a session without it and 557 with it.

## Third measured run: another model

Everything above is one model, `openai-codex/gpt-6.3-astra`, and the dictionary of what is cheap to write differs from one model family to the next.

The plan, written before the run: four blocks of the arms `ocai` and `less_given` with `anthropic/claude-sonnet-5-6`, from the commit of the second run, on the same task with the same suites, the order alternating, reported whatever the outcome. The measures are the output tokens the API reports and the seconds, `ocai` minus `less_given` within blocks, and the gates of the first run. One attempt is run first and not counted, to see that the harness reads this provider's answers.

### Result

Four blocks, eight attempts, one after another on one machine, all from commit `ff0d908`. Every attempt passes the hidden suites. The run is archived in [`run3`](run3).

| Block | Order | `ocai` tokens | `less_given` tokens | `ocai` s | `less_given` s |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | ocai, less_given | 18,131 | 17,383 | 186 | 120 |
| 2 | less_given, ocai | 19,471 | 13,238 | 189 | 98 |
| 3 | ocai, less_given | 18,412 | 14,179 | 184 | 108 |
| 4 | less_given, ocai | 19,384 | 15,813 | 194 | 117 |
| Mean | | 18,850 | 15,153 | 188 | 111 |

| Step, within blocks | Output tokens saved, mean | 95% interval | Fewer tokens in | Seconds saved, mean | 95% interval |
| --- | ---: | --- | ---: | ---: | --- |
| The section and the interfaces: `ocai` → `less_given` | 3,696 (20%) | 87 to 7,305 | 4 of 4 | 77.4 (41%) | 60.8 to 93.9 |

- **The direction holds on another model.** It wrote 20% fewer tokens with the section and the interfaces, in all four blocks, with an interval that just clears zero.
- **Most of the time saved is not tokens.** Every control attempt made one shell call of 56 to 59 s that, among other commands, builds a demo server to see that it still compiles. No attempt with the section built one, and its shell calls took 4 to 6 s in all. The model's own time fell by 19 s, 17% (2 to 35 s).
- **This model spends its tokens elsewhere.** Over two fifths of what it reports is reasoning, a median 7,841 and 7,110 tokens. It reports three times the tokens of the first model and produces them four and a half times as fast, so a session takes about as long. It never calls `write` or `edit`: it writes files from the shell, so a rule about those calls has nothing to act on.
- **Without the section it leaves no test behind.** All four control attempts checked their work with throwaway programs and deleted them. All four with the section left one test that checks the codecs, both guards, sign-out and the cross-site refusal.
- **A printing test found something no suite had.** Two of the four tests record that with the `Cookie` store a request that carries the cookie from before the sign-out is still signed in, right after the sign-out. A session that is kept in the browser cannot be taken back by the server. Both tests were then run against the reference feature with [`replay.sh`](replay.sh), and it answers the same ([block 1](run3/replay-block1.txt), [block 4](run3/replay-block4.txt)). The interface says of sign-out that later requests are anonymous, without that exception, so the gap is in the documentation of the feature. The same replay shows a second one: the reference refuses a request from another site with a 400 that is not `application/json`, where the interface says that all responses are.
- **The gates.** The given text is word for word in all eight attempts. Two gates were not met with the section: one changed source was left unformatted, against four in the control, and the lint reports 20 to 25 findings where the control has 19 to 24, so two attempts have one finding more than any control. The recorded output of the four tests was read against the task, and apart from the cookie nothing in it is against it.

Where the tokens went, as the median of each arm. The vocabulary is the first model's, which counts this model's text a fifth short, so the last row is large:

| Median tokens per attempt | `ocai` | `less_given` |
| --- | ---: | ---: |
| Implementation code | 1,925 | 635 |
| Test code | 0 | 1,228 |
| Interface signatures | 230 | 0 |
| Build files | 172 | 130 |
| Documentation comments of interfaces | 628 | 0 |
| Other comments | 86 | 6 |
| Paths | 571 | 391 |
| Argument names and JSON structure | 89 | 74 |
| JSON escaping of file text | 485 | 321 |
| JSON escaping of commands | 92 | 15 |
| Shell commands without their paths | 2,023 | 1,460 |
| Messages to the user | 451 | 355 |
| Reasoning | 7,841 | 7,111 |
| Not accounted | 4,027 | 3,057 |
| All output tokens, median | 18,898 | 14,996 |

## Fourth measured run: the syntax itself

The question this work started from, whether OCaml's own syntax is cheaper to write, has so far been answered from a dictionary and a prototype: the dense OCaml module is 485 tokens and the dense Reason one 586. The first run measured rules about idiom, in Reason. This run measures the syntax, with the same module asked for in Reason and in OCaml.

| Arm | The new module |
| --- | --- |
| `less_given` | in Reason, with its interface `AuthSession.rei` in the tree, as in the second run |
| `less_given_ml` | in OCaml syntax, in `AuthSession.ml`, with the same interface in the tree as `AuthSession.mli`; the request shows that interface and names the file |

The [OCaml interface](../resync-sessions/given-ml/AuthSession.mli) is the given one put through `refmt` and `ocamlformat`. Its eleven comments are word for word those of the task, and printed back as Reason it is the given interface apart from white space. Everything else is the same in both arms: the section, the other files of the task, which stay in Reason and OCaml as they are, and the suites.

The plan, written before the run: six blocks of the two arms, the order alternating, from the commit that freezes the arm, reported whatever the outcome.

- **The measure** is the implementation code the agent sends, the row of the budget, `less_given` minus `less_given_ml` within blocks, as a mean with its 95% interval. That row differs by about 25 tokens from one attempt to the next, so six blocks can show a difference of about 50. The prototypes suggest 100.
- **With it**: the tokens of the finished module, the output tokens the API reports, the seconds, and the calls that end in an error, since a syntax the model writes less surely would cost there.
- **The gates** of the earlier runs. One attempt of the new arm is run first and not counted, to see that the request can be followed.

### Result

Six blocks, 12 attempts, one after another on one machine, all from commit `cde4a78`. Every attempt passes the hidden suites. The run is archived in [`run4`](run4). Builds and checks of the tooling for the next run ran on the machine beside blocks 3 to 6, at low priority. The attempt that was run first and is not counted passed every suite.

| Block | Order | Code sent, Reason | OCaml | Module as sent, Reason | OCaml | Module as left, Reason | OCaml | All output tokens, Reason | OCaml |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | Reason, OCaml | 769 | 726 | 568 | 526 | 688 | 617 | 4,516 | 4,639 |
| 2 | OCaml, Reason | 777 | 758 | 562 | 549 | 672 | 654 | 4,784 | 4,716 |
| 3 | Reason, OCaml | 786 | 732 | 579 | 486 | 701 | 576 | 4,758 | 4,111 |
| 4 | OCaml, Reason | 753 | 782 | 548 | 557 | 673 | 662 | 4,325 | 4,911 |
| 5 | Reason, OCaml | 807 | 757 | 596 | 532 | 704 | 621 | 4,845 | 4,757 |
| 6 | OCaml, Reason | 748 | 696 | 528 | 489 | 662 | 553 | 4,394 | 4,452 |
| Mean | | 773 | 742 | 564 | 523 | 683 | 614 | 4,604 | 4,598 |

| Within blocks, Reason minus OCaml | Mean | 95% interval | Share of the Reason arm |
| --- | ---: | --- | ---: |
| Implementation code sent, the measure | 32 | −2 to 65 | 4.1% |
| The module as the agent sent it | 40 | 2 to 78 | 7.2% |
| The module as the attempt left it | 70 | 21 to 118 | 10.2% |
| All output tokens | 6 | −412 to 424 | 0.1% |
| Seconds | −0.6 | −18.3 to 17.1 | −0.4% |

- **The measure set beforehand is not established.** In OCaml the agents sent 32 tokens fewer of implementation code, 4%, with an interval that reaches zero by a hair (−2 to 65).
- **The finished module is a tenth smaller in OCaml.** As the attempts left it, it is 614 tokens against 683, 70 fewer (21 to 118). That is the second measure of the plan.
- **As the agents sent it, the module is 40 tokens smaller** (2 to 78), 523 against 564. This count was added after the run, to see why the first two differ. It includes the new text of two repairs of five tokens each.
- **Why disk and agent differ.** The agents send code without layout, and the formatter adds to both. For Reason it adds more than layout: `refmt` puts in semicolons and trailing commas that the agents had left out, a median six of each in a module.
- **Where the saving comes from.** On disk a Reason module has a median 72 opening parentheses, 53.5 commas, 28 semicolons and 23 braces. An OCaml one has 21.5, 5, 4 and none. Application without parentheses and blocks without braces are what the syntax saves.
- **It is how OCaml is written, not a translation.** The 16 Reason modules of the second run, put through `refmt` into OCaml and laid out by `ocamlformat`, take 2% more tokens than before, not fewer.
- **No saving was seen in a session.** The OCaml sessions wrote 6 tokens fewer, with an interval from 412 more to 424 fewer, and the seconds differ by −0.6 (−18.3 to 17.1). Six blocks cannot show that there is none: the module is an eighth of what a session sends, and a saving of that size lies well inside these intervals.
- **No sign that OCaml was written less surely.** Calls that ended in an error are a median 1 in a Reason attempt and 0.5 in an OCaml one, which six blocks cannot tell apart.
- **The gates.** The given interface is word for word in all 12 attempts, `AuthSession.rei` in one arm and `AuthSession.mli` in the other, and no changed source was left unformatted. The lint gate is not met in two OCaml attempts: every Reason attempt has 20 findings, and the OCaml ones have 20 four times, then 21 and 25. Both of those wrote a check of their own that the middleware is installed, which fails with `failwith`, so the lint finds that the given documentation of `routes` does not say it can raise. One of them also wrote out the signatures of the generated codecs without comments.
- **The tests.** All 12 attempts wrote one test that checks the codecs, both guards, sign-out and the cross-site refusal. Three of the six OCaml attempts wrote that test in OCaml too, which nothing asked for, and those tests are no smaller: a mean 870 tokens against 839 in the Reason arm. The recorded output of the 12 tests was read against the task, line by line. None records a wrong behaviour. Three have a line that needs the source, a request that carries the cookie from before a sign-in and is anonymous, as the task requires.

## Fifth measured run: a second task

Everything above is one task. The second is the [invoice task](../reconcile/README.md) of this repository: one OCaml file against two supplied modules, returned as text and graded by 48 hidden reports. It is another kind of work. There is no test to write and no call that changes a file, and the code is OCaml throughout. Nothing for writing less was designed from its sessions.

| Arm | What the agent starts with |
| --- | --- |
| `ocai` | the CLI and the summary that `./ocai sync` generates: the enhanced arm of that benchmark with today's CLI, whose summary has one sentence more than in its latest run |
| `less` | the same, with the section that `./ocai sync --less` generates for that project |

Generating the section for a second project showed a defect before any session ran. It asked for one test in a project that has none, for a task that allows no change to the project. The section is meant to name only what a project has, so it now asks for a test only where the project has tests (`less.t`). For this project it has two rules, dense code and few calls.

The plan, written before the run: eight blocks of the two arms, the order alternating, from the commit that holds this plan, reported whatever the outcome. The request is the one the benchmark's runner sends to its enhanced arm, which `./ocai benchmark request` prints, and the agent has that runner's tools ([`invoice.sh`](invoice.sh)).

- **The measure** is the output tokens the API reports, `ocai` minus `less` within blocks, as a mean with its 95% interval. In the latest run of the benchmark the sessions of this arm wrote 689 to 757.
- **With it**: the tokens of the program each attempt returns, which were 632 to 667 over both arms of that run, the reasoning tokens and the seconds.
- **The gates**: the answer is one program, the project is unchanged, the program builds and all 48 reports pass.

### Result

Eight blocks, 16 attempts, one after another on one machine, all from commit `854cf45`. Every attempt returns one program that builds and passes all 48 reports, and leaves the project unchanged. The run is archived in [`run5`](run5), with the listing of each project before and after its session. The fourth run was being summarized on the machine while this one ran.

**The harness failed on its own summary, not on a session.** Thirteen of the 16 sessions made no tool call, and the script that splits a session's time stopped on the empty list, after the events were saved and before the answer was read. All 16 sessions ran as planned, and the tokens and seconds of each are those its events recorded. The frozen script graded the three sessions that made a call. The thirteen were summarized and graded afterwards from their recorded events with the corrected script, `TRIAL_CHECK=finish` of [`invoice.sh`](invoice.sh), which grades a session that the frozen script had graded to the same lines. Every archived program was then graded once more from the archive alone with `./ocai benchmark grade`, and all 16 pass.

| Block | Order | `ocai` tokens | `less` tokens | `ocai` program | `less` program | `ocai` s | `less` s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | ocai, less | 742 | 658 | 658 | 616 | 16.7 | 15.3 |
| 2 | less, ocai | 751 | 616 | 661 | 567 | 16.5 | 14.4 |
| 3 | ocai, less | 788 | 652 | 668 | 585 | 24.2 | 15.0 |
| 4 | less, ocai | 761 | 633 | 657 | 600 | 24.0 | 14.5 |
| 5 | ocai, less | 736 | 658 | 672 | 587 | 16.7 | 15.1 |
| 6 | less, ocai | 724 | 693 | 653 | 617 | 17.3 | 15.9 |
| 7 | ocai, less | 726 | 522 | 649 | 486 | 21.8 | 12.6 |
| 8 | less, ocai | 692 | 584 | 647 | 549 | 15.7 | 14.6 |
| Mean | | 740 | 627 | 658 | 576 | 19.1 | 14.7 |

| Within blocks, `ocai` minus `less` | Mean | 95% interval | Share of `ocai` |
| --- | ---: | --- | ---: |
| All output tokens, the measure | 113 | 70 to 156 | 15.3% |
| The program returned | 82 | 49 to 116 | 12.5% |
| Reasoning tokens | 18 | 2 to 34 | 31.3% |
| Seconds | 4.4 | 1.1 to 7.8 | 23.2% |

- **On a second task the section saves 15% of the output tokens and 23% of the time, and both are established.** It wrote fewer tokens in all eight blocks.
- **Here the output is the program.** Without the section the program is 658 of the 740 tokens a session writes, so the rule about dense code acts on nearly all of it. With the section the programs are 82 tokens smaller, 12.5%.
- **What the agents did with the rule.** Every program with the section opens `Feed`, and none without it. `Feed` is a module of four declarations, all of them in the summary. `Dream`, the large library of the Resync task, was opened in none of the 64 modules of the other runs and the check. Qualified names fall from a median 32 to 24.5, pipelines rise from 0.5 to 2.5, and the program is 70 lines where it was 87.5. One-letter names did not multiply: a program has four to seven distinct one-letter identifiers without the section and two or three with it, the `t` of `Money.t` among them.
- **One program saved tokens by doing less.** Seven of the eight keep both indexes of the control, one by invoice number and one by customer and currency. The shortest, 486 tokens, keeps the first and drops the second: for a payment without a reference it goes through the invoices in due order until the payment is used up, which may be all of them. The 48 reports do not see the difference, and on a large export it would be slower. Without that block the programs are 71 tokens smaller. Two others keep an empty entry for a payer who has no invoice, which no control does.
- **No session with the section looked anything up.** Three of the eight sessions without it made one call to look something up and took 22 to 24 s, where the other five took 16 to 17. The calls themselves took under a second, so the time is in the second turn of the model. The sessions with the section made no call and took 13 to 16 s. That is what these eight blocks show, and not a tested effect of the rule about calls.
- **Layout is what is left to take.** The program is returned with its line breaks and indentation, which are 18% of its tokens without the section and 16% with it. The section does not ask to leave them out in a project that has no formatter to put them back.

## Sixth measured run: a third task

The first task is a feature in a large project and the second one program returned as text. The third is the [maintenance task](../README.md#maintenance-pilot-shared-task) of this repository: a change to existing code with its regression tests, made by editing three files of a small OCaml project. It has what the invoice task lacks, files to edit and tests to write, and its sessions are short enough for three arms.

| Arm | What the agent starts with |
| --- | --- |
| `ocai` | the CLI and the summary that `./ocai sync` generates |
| `less` | the same, with the section that `./ocai sync --less` generates for that project |
| `put` | as `less`, with the rule that asks for `./ocai put` in place of `write` and `edit` calls |

This task says where its tests go, into the existing test file, and allows no change to the build files. The section asked for a test executable of the agent's own. It now asks for one only where the task does not say where its tests go (`less.t`), the second defect that generating the section for another task has shown. For this project the section has three rules: dense code, few calls or `./ocai put`, and the one about the test.

The plan, written before the run: eight blocks of the three arms, the order rotating, from the commit that holds this plan, reported whatever the outcome ([`registration.sh`](registration.sh)).

- **The measure** is the output tokens the API reports, `ocai` minus `less` and `less` minus `put` within blocks, each as a mean with its 95% interval. In the [earlier pairs](../direct-edits/README.md) on this task a session wrote 723 to 842.
- **With it**: the implementation and test code sent, the calls and the seconds.
- **The gates** are the grade of the maintenance pilot: only the three files changed, the public signatures kept, the project's build and tests, the operator's assertions, and tests that fail on the implementation the task started from.

### Result

Eight blocks, 24 attempts, one after another on one machine, all from commit `591d729`. Every attempt passes every gate: only the three files changed, the signatures kept, the build and the tests of the project, the operator's assertions, tests that fail on the implementation the task started from, and the unrelated checks kept. The run is archived in [`run6`](run6). The arm for the next run was being built and checked on the machine while this one ran, at low priority.

**The grade was made stricter after the run, and every attempt was graded again.** Three reviews found ways in which the harness could have passed a wrong attempt: it compared the signatures as text without comments and white space, it took any failure of the attempt's tests on the starting implementation for a failing test, it did not stop when `diff` could not compare, and it did not look whether the checks that the change does not concern were kept. Now the interface is compared as the compiler parses it, without its documentation, so that only comments may change. The tests have to build on the starting implementation, and the test program itself has to end with an error. The checks of the starting tests that are about other things have to stand as the compiler parses them: two tests, which also have to be named where they are run, and the two assertions of a third about trimming and about directories of their own. That gate reads the code, so a call that is never reached would pass it. With `TRIAL_CHECK=regrade` all 24 attempts were graded again from what their sessions left: each passes every gate, the new one too, with the lines it had. What each test program prints on the starting implementation is in the archive, `original.log`: in all 24 an `Option.get` on a lookup that the starting implementation does not find.

| Block | Order | `ocai` tokens | `less` tokens | `put` tokens | `ocai` s | `less` s | `put` s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | ocai, less, put | 688 | 638 | 594 | 20.3 | 18.6 | 16.3 |
| 2 | less, put, ocai | 683 | 660 | 652 | 19.8 | 22.9 | 19.8 |
| 3 | put, ocai, less | 709 | 605 | 753 | 20.6 | 17.6 | 22.8 |
| 4 | ocai, less, put | 778 | 612 | 620 | 25.9 | 18.1 | 18.6 |
| 5 | less, put, ocai | 709 | 641 | 549 | 25.5 | 18.4 | 15.7 |
| 6 | put, ocai, less | 719 | 644 | 619 | 20.4 | 18.4 | 19.4 |
| 7 | ocai, less, put | 679 | 658 | 527 | 18.8 | 18.7 | 15.0 |
| 8 | less, put, ocai | 680 | 666 | 646 | 20.6 | 18.7 | 19.5 |
| Mean | | 706 | 641 | 620 | 21.5 | 18.9 | 18.4 |

| Within blocks, `ocai` minus `less` | Mean | 95% interval | Share of `ocai` |
| --- | ---: | --- | ---: |
| All output tokens, the measure | 65 | 22 to 108 | 9.2% |
| Implementation code sent | 18 | 9 to 28 | 23.9% |
| Test code sent | 17 | −0.3 to 33 | 14.4% |
| Calls | 0.9 | 0.3 to 1.4 | 14.3% |
| Seconds | 2.6 | −0.4 to 5.5 | 11.9% |

| Within blocks, `less` minus `put` | Mean | 95% interval | Share of `less` |
| --- | ---: | --- | ---: |
| All output tokens, the measure | 21 | −48 to 89 | 3.2% |
| Implementation code sent | −41 | −57 to −25 | −69.3% |
| Test code sent | −1 | −19 to 17 | −1.1% |
| Calls | 2.8 | 2.0 to 3.5 | 52.4% |
| Seconds | 0.5 | −2.0 to 3.0 | 2.8% |

| Within blocks, `ocai` minus `put` | Mean | 95% interval | Share of `ocai` |
| --- | ---: | --- | ---: |
| All output tokens, the measure | 86 | 24 to 147 | 12.1% |
| Implementation code sent | −22 | −32 to −12 | −28.9% |
| Test code sent | 15 | −4 to 35 | 13.4% |
| Calls | 3.6 | 2.9 to 4.4 | 59.2% |
| Seconds | 3.1 | −0.2 to 6.4 | 14.4% |

- **On this task the section saves 9% of the output tokens, and it is established.** 65 tokens fewer (22 to 108), in all eight blocks. The 2.6 s it saves are not established (−0.4 to 5.5).
- **It saves in the code and in a call.** The implementation code sent is 18 tokens smaller (9 to 28), and a session makes 0.9 calls fewer (0.3 to 1.4): the eight sessions read a file with a call of its own twice, where those without the section did eight times.
- **The rule about the test gave way to the task, further than its words did.** None of the 16 attempts with the section wrote a test executable of its own or touched a build file, and 15 of them added assertions to the existing test file, as the task asks. But only the first sentence of the rule was written to give way: its last, against assertions, still stood, and the agents did right to pass it over. The rule now says at its head that none of it holds where the task says which file its tests go into or how they are written (`less.t`).
- **`put` saves calls, and a saving of tokens is not established.** A session makes a median two calls where it made five, 20 in the eight sessions against 42, and writes 21 tokens fewer (−48 to 89). It sends 41 tokens more of code (25 to 57): every attempt replaced the two definitions it changed whole, by their names, where the other arms sent only the lines they changed. Of its 50 sections 16 replace a definition by its name and 34 find a text and replace it.
- **The two together save 12%**, 86 tokens (24 to 147).

## Seventh measured run: a test kit

A fifth of a Resync session is the agent's own test, 849 tokens, and a part of every one of those tests is the same client: a request with the right headers, the cookie kept from one call to the next, a line printed for each answer. Step 4 planned a kit for that and left it to the owner of Resync. This run measures what such a kit is worth, in the trial and not in Resync itself.

| Arm | What the agent starts with |
| --- | --- |
| `less_given` | the section on writing less, and the task's two interfaces in the tree |
| `less_given_kit` | the same, and a [test kit](../resync-sessions/kit/handler_client.mli) in the tree: a client for a Dream handler that keeps the cookie and prints each answer. The request shows its interface |

The kit is one module of 20 lines in a library of its own beside the middleware. It was checked against the reference feature before the run.

The plan, written before the run: six blocks of the two arms, the order alternating, from the commit that holds this plan, reported whatever the outcome.

- **The measure** is the test code the agent sends, the row of the budget, `less_given` minus `less_given_kit` within blocks, as a mean with its 95% interval.
- **With it**: the output tokens the API reports, the seconds, how many attempts use the kit, and what the tests check.
- **The gates** of the earlier runs.

### Result

Six blocks, 12 attempts, one after another on one machine, all from commit `1cd9900`. Every attempt passes the hidden suites. The run is archived in [`run7`](run7). The attempt that was run first and is not counted passed every suite and used the kit. A review of the sixth run, the corrections it led to and the second grading of that run ran on the machine beside this one, at low priority.

| Block | Order | Test code sent, without the kit | with the kit | All output tokens, without the kit | with the kit | Seconds, without the kit | with the kit |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | without the kit, with the kit | 969 | 562 | 4,569 | 4,233 | 138 | 138 |
| 2 | with the kit, without the kit | 779 | 696 | 4,658 | 4,047 | 149 | 125 |
| 3 | without the kit, with the kit | 803 | 651 | 5,224 | 4,794 | 176 | 151 |
| 4 | with the kit, without the kit | 811 | 742 | 4,506 | 4,427 | 148 | 148 |
| 5 | without the kit, with the kit | 728 | 718 | 4,691 | 4,709 | 139 | 144 |
| 6 | with the kit, without the kit | 841 | 614 | 4,912 | 4,117 | 153 | 126 |
| Mean | | 822 | 664 | 4,760 | 4,388 | 151 | 139 |

| Within blocks, without the kit minus with the kit | Mean | 95% interval | Share |
| --- | ---: | --- | ---: |
| Test code sent, the measure | 158 | 8 to 308 | 19.2% |
| Implementation code sent | 13 | −16 to 42 | 1.6% |
| All output tokens | 372 | 47 to 697 | 7.8% |
| Calls | 1.7 | −5.9 to 9.3 | 5.2% |
| Seconds | 11.9 | −3.5 to 27.4 | 7.9% |

- **With the kit the tests are a fifth smaller, and it is established.** The agents sent 158 tokens fewer of test code (8 to 308), 664 against 822. The interval clears zero by little, and two blocks carry most of it.
- **A session writes 8% fewer tokens**, 372 (47 to 697), fewer in five blocks of six. That is more than the test code alone: no other row of the budget has an interval clear of zero, and their sum is what the reported total shows. The 12 s it saves are not established (−3.5 to 27.4).
- **Every agent used the kit, and none wrote a client beside it.** All six tests with the kit send every request to the handler through it and read and set the cookie with it. All six without it build their requests and keep the cookie themselves.
- **The tests cover the same five behaviours.** All 12 check the codecs, both guards, sign-out and the cross-site refusal, which is what is counted here, and they record a median 23 lines with the kit and 20 without it. That is not the same coverage test for test: in block 1 the test without the kit calls `sign_in` and `sign_out` inside one request and looks at the state there, which its pair with the kit sees only from the request after.
- **The gates.** The given interfaces are word for word in all 12 attempts and no changed source was left unformatted. The lint reports 20 to 24 findings in both arms, 24 in two attempts without the kit and in three with it: those wrote out the signatures of the generated codecs.
- **The recorded output of the 12 tests was read against the task, line by line**, by a reviewer in a clean context. None of its 264 lines records a behaviour against the task. Eight need the source to be understood: six requests that carry a cookie from before a sign-in and are anonymous, as the task requires, one request to a server with another secret, and one through a middleware that refuses on purpose.
- **The kit is the trial's, not Resync's.** It stands in the starting tree of one arm, and its interface is in the request, 24 lines that the agent reads and does not write. It holds one cookie and is no browser, which its interface says since the run, and the module has since got the mark that the lint asks of one that prints: in the run it added one finding to the 93 of the summary. Whether Resync gets such a module is for its owner.

## Eighth measured run: one call for the changes, with the second model

The second model never calls `write` or `edit`. It writes a file from the shell and changes one with a script of its own, so the calls that `./ocai put` saved the first model are not there to save. What `put` could take the place of is those commands.

| Arm | What the agent starts with |
| --- | --- |
| `less_given` | the section on writing less, and the task's two interfaces in the tree, as in the second and third runs |
| `put_given` | the same, with the rule of the section that asks for `./ocai put`, as in the second run |

Both arms run with `anthropic/claude-sonnet-5-6`.

The plan, written before the run: four blocks of the two arms, from the commit of the second and third runs, `ff0d908`, the order alternating, reported whatever the outcome. For this model the tokens of a session differ by thousands from one attempt to the next, so four blocks can show only a large difference. The run is as much about what the agents do with the rule.

- **The measure** is the output tokens the API reports, `less_given` minus `put_given` within blocks, as a mean with its 95% interval.
- **With it**: the output tokens without reasoning, the calls to `./ocai put` and those that end in an error, what the shell commands cost, the seconds.
- **The gates** of the earlier runs. One attempt of `put_given` is run first and not counted.

### Result

Four blocks, eight attempts, one after another on one machine, all from commit `ff0d908` with `anthropic/claude-sonnet-5-6`. Every attempt passes the hidden suites. The requests are those of the second run, byte for byte. The run is archived in [`run8`](run8). The attempt that was run first and is not counted passed every suite with one `./ocai put` call. Checks of the tooling, a review of the seventh run and a third grading of the sixth ran on the machine beside this run, at low priority.

| Block | Order | `less_given` tokens | `put_given` tokens | `less_given` s | `put_given` s |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | less_given, put_given | 13,996 | 21,553 | 102 | 135 |
| 2 | put_given, less_given | 16,534 | 16,756 | 127 | 184 |
| 3 | less_given, put_given | 17,771 | 19,982 | 197 | 140 |
| 4 | put_given, less_given | 17,851 | 15,953 | 191 | 361 |
| Mean | | 16,538 | 18,561 | 154 | 205 |

| Step, within blocks | Output tokens saved, mean | 95% interval | Fewer tokens in | Seconds saved, mean | 95% interval |
| --- | ---: | --- | ---: | ---: | --- |
| One call for the changes: `less_given` → `put_given` | −2,023 (−12%) | −8,472 to 4,426 | 1 of 4 | −50.7 (−33%) | −199.6 to 98.3 |

- **With this model `put` saved nothing that four blocks can see, and it may cost.** The sessions with the rule wrote 2,023 tokens more, with an interval from 4,426 fewer to 8,472 more, and more in three blocks of four. Without the reasoning tokens it is 1,585 more (from 3,660 fewer to 6,829 more). What the budget counts as shell commands fell by 1,144 tokens (from 827 more to 3,114 fewer), and the text given to `put` is counted as code instead.
- **The agents used `put`, and the shell beside it.** Every session with the rule called `./ocai put`, two or three times, ten commands in all. Of the 85 sections they sent, 33 write a whole file, 49 find a text and replace it and 3 add at the end. All four also changed files from the shell, with `sed` or a script of their own, as every session without the rule did.
- **Half of the `put` commands ended in an error, and two of the five were `put` used wrongly.** In block 1 the paths were written with `$a`, and the line `a=DIRECTORY` stood in the shell before the text and not in it. `put` refused, and the whole batch, 11,000 characters, was sent a second time. That session wrote 21,553 tokens, the most of the run. In block 2 the text was given in a here-document without quotes, so the shell took the backquotes of Reason's variants for commands. In the other three the changes were applied and a build or a test later in the same command failed. By what `put` itself said ([`puts.jq`](puts.jq)), four of the ten went wrong: one was refused, in one the formatter could not read the text that the shell had changed, and in two the build failed, one of which did not show in the status of its command.
- **The time decides nothing.** The sessions with the rule took 51 s longer (from 98 shorter to 200 longer). One of them has a command of 190 s, which among other things searches the whole file system for a library, and one of 67 s, a call of `put` with the build that follows it. Both arms have sessions with a command of about a minute that builds.
- **The gates.** The given interfaces are word for word in all eight attempts. One changed source was left unformatted in each arm. The lint reports 21 to 25 findings without the rule and 24 to 25 with it. All eight attempts wrote one test that checks the codecs, both guards, sign-out and the cross-site refusal.
- **The recorded output of the eight tests was read against the task, line by line**, by a reviewer in a clean context. In six of them no line is against the task. The two of block 2 record the refusal of a POST from another site as a 400 without a content type, where the task says that every answer is JSON: the gap that the third run found, in which the reference answers the same. Two tests record the other gap known since then, a cookie from before the sign-out that the `Cookie` store still takes. Fifteen of the 524 lines need the source to be understood. Six of the eight tests show the refusal only for a POST that names no origin, and two also for one from another site.
- **What the rule says since.** It now tells the agent to keep the quotes of the here-document and to name a directory in the text and not in the shell before it (`less.t`): the two ways in which `put` went wrong here.
- **Outside the project.** Five of the eight attempts and the uncounted one wrote temporary files under `/tmp`: scripts, logs, the text for `put`, a stub of a JavaScript module. One searched the whole file system by name for a library file. No command reads the frozen inputs, the suites or another attempt.

Where the tokens went, as the median of each arm. The rows of code and of shell commands are not to be compared between the arms: without the rule this model writes its files with scripts in the shell, which are counted as commands, and with it the text given to `put` is counted as code.

| Median tokens per attempt | `less_given` | `put_given` |
| --- | ---: | ---: |
| Implementation code | 673 | 1,593 |
| Test code | 1,439 | 1,240 |
| Interface signatures | 0 | 110 |
| Build files | 155 | 234 |
| Other comments | 7 | 55 |
| Paths | 457 | 570 |
| Argument names and JSON structure | 81 | 105 |
| JSON escaping of file text | 393 | 404 |
| JSON escaping of commands | 27 | 44 |
| Text to find, in edits | 0 | 259 |
| Shell commands without their paths | 1,742 | 1,090 |
| Messages to the user | 399 | 424 |
| Reasoning | 7,801 | 8,180 |
| Not accounted | 3,571 | 3,886 |
| All output tokens, median | 17,153 | 18,369 |

## Ninth measured run: `put` as a tool of the harness

In the eighth run two of the five `put` commands that ended in an error were the shell's doing: a here-document without quotes, and a directory named in the shell before the text. A tool of the harness has no shell around it. A [pi extension](../../pi-extension/ocai.ts) registers `put` as such a tool, with the text of the changes as its one argument, and `./ocai sync --put-tool` writes the rule for it. The extension gives the text to the same `./ocai put`.

| Arm | What the agent starts with |
| --- | --- |
| `put_given` | the section with the rule that asks for `./ocai put` from the shell, as it stands since the eighth run, and the task's two interfaces in the tree |
| `puttool_given` | the same, with the rule that asks for the tool `put`, and that tool in the session |

Both arms run with `anthropic/claude-sonnet-5-6`. The requests are the same but for the rule, and of the extension only the tool is switched on.

The plan, written before the run: six blocks of the two arms, the order alternating, from the commit that holds this plan, reported whatever the outcome. In the eighth run the tokens of a session with this model differed by thousands from one attempt to the next, so six blocks can show only a large difference. The run is as much about what the agents do: whether they call the tool, and how its calls end.

- **The measure** is the output tokens the API reports, `put_given` minus `puttool_given` within blocks, as a mean with its 95% interval.
- **With it**: the calls of `put` in each arm and those that end in an error, with what went wrong in each; the output tokens without reasoning; whether the sessions still change files from the shell; the seconds.
- **The gates** of the earlier runs. One attempt of `puttool_given` is run first and not counted.

A tool's argument is JSON like a command's, so the escaping of the text is the same in both arms. That is not what this run can change.

### Result

Six blocks, 12 attempts, one after another on one machine, all from commit `6baecba` with `anthropic/claude-sonnet-5-6`. Every attempt passes the hidden suites. The run is archived in [`run9`](run9). The attempt that was run first and is not counted passed every suite: it called the tool twice, the first call returning an error of its own code that the second repaired.

| Block | Order | `put_given` tokens | `puttool_given` tokens | `put_given` s | `puttool_given` s |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | put_given, puttool_given | 17,120 | 17,150 | 119 | 110 |
| 2 | puttool_given, put_given | 14,745 | 13,561 | 105 | 431 |
| 3 | put_given, puttool_given | 15,112 | 19,452 | 109 | 127 |
| 4 | puttool_given, put_given | 13,400 | 17,410 | 97 | 123 |
| 5 | put_given, puttool_given | 21,508 | 18,584 | 203 | 186 |
| 6 | puttool_given, put_given | 13,433 | 16,721 | 91 | 164 |
| Mean | | 15,886 | 17,146 | 120 | 190 |

| Step, within blocks | Output tokens saved, mean | 95% interval | Fewer tokens in | Seconds saved, mean | 95% interval |
| --- | ---: | --- | ---: | ---: | --- |
| Put as a tool: `put_given` → `puttool_given` | −1,260 (−8%) | −4,448 to 1,928 | 2 of 6 | −69.7 (−58%) | −206.0 to 66.6 |

- **As a tool `put` saved nothing that six blocks can see.** The sessions with the tool wrote 1,260 tokens more, with an interval from 1,928 fewer to 4,448 more, and fewer in two blocks of six. Without the reasoning tokens it is 396 more (from 2,422 fewer to 3,214 more).
- **The agents called the tool.** Every session with it called `put`, one to three times, 11 calls and 107 sections in all: 41 write a whole file, 64 find a text and replace it, 2 add at the end. From the shell it was 12 commands and 116 sections: 41, 74 and 1. In each arm three of the six sessions also changed files from the shell, with `sed` or a script.
- **The two errors of the shell did not come back.** None of the 12 shell commands failed on a here-document or on a name set in the shell. The rule has warned of both since the eighth run, and four of the six sessions wrote the text to a file first and gave `put` that file. Which of the two it was, or neither, this run cannot say.
- **How the calls of `put` ended**, by what `put` itself said in each ([`puts.jq`](puts.jq)). Of the 11 calls of the tool three went wrong. Two were refused: one for a path with `$b` and no line `b=DIRECTORY` before it, after which all 13 sections were sent again, and one for a text to find that was not in the file. In the third the formatter could not read a file. Of the 12 shell commands five went wrong: one was refused, in two the formatter could not read a file, in two the build failed.
- **A shell command hides how `put` ended, and a call of the tool does not.** Two of those five did not show in the status of their command, which ended with a pipe into `head`, and one command failed after `put` had done its work, on a test that ran after it. So four commands ended in an error, and they are not the five. The three calls of the tool that went wrong are the three that failed.
- **Five attempts of twelve left no test.** Three with `put` from the shell and two with the tool ran a test of their own and removed it, as this model does without the section. In the eighth run all eight attempts left one. Since then the rule about the test was reworded twice, to give way to a task that says where its tests go, and in this run it began with that exception. Two runs are not to be compared, but this is the gate the rule is there for. The rule is put right, and checked, [below](#a-check-on-the-rule-about-the-test).
- **`put` left files unformatted, and that is fixed.** The formatter stops at the first file it cannot read, and `put` gave it all the files of a call at once. So one mistake left the files after it without their layout, and nothing came back to them. In block 5 the module itself stayed so. `put` now formats the files one by one when the formatter fails (`reason.t`). Two attempts with the tool left one changed source unformatted, and none from the shell.
- **The time decides nothing.** The sessions with the tool took 70 s longer (from 67 shorter to 206 longer). Three sessions searched the whole file system for a file of a library, one of them for 333 s.
- **The gates.** The given interfaces are word for word in all 12 attempts. The lint reports 20 to 25 findings in both arms.
- **The recorded output of the seven tests was read against the task, line by line**, by a reviewer in a clean context. None of its 363 lines is against the task. All seven check the codecs, both guards, sign-out and the refusal of a POST without an origin, and one also the refusal of a POST from another site. 104 lines need the source to be understood, most of them the same requests run again for another store without a line that says so.
- **Outside the project.** Nine of the 12 attempts wrote temporary files under `/tmp`: scripts, logs and the text for `put`. Three searched the whole file system by name. No command reads the frozen inputs, the suites or another attempt.

Where the tokens went, as the median of each arm. As in the eighth run the rows of code are not to be compared between the arms: the text of a here-document whose path is named in the shell is counted as code of the implementation, whatever file it is for.

| Median tokens per attempt | `put_given` | `puttool_given` |
| --- | ---: | ---: |
| Implementation code | 2,731 | 972 |
| Test code | 0 | 1,196 |
| Interface signatures | 0 | 110 |
| Build files | 17 | 276 |
| Other comments | 60 | 56 |
| Paths | 332 | 553 |
| Argument names and JSON structure | 70 | 98 |
| JSON escaping of file text | 372 | 526 |
| JSON escaping of commands | 11 | 12 |
| Text to find, in edits | 0 | 264 |
| Shell commands without their paths | 525 | 538 |
| Messages to the user | 376 | 375 |
| Reasoning | 7,384 | 8,396 |
| Not accounted | 2,836 | 3,080 |
| All output tokens, median | 14,929 | 17,280 |

The other two things the extension does, the check after a `write` or an `edit` and the refusal to change a given file, were tried in a session each and are not measured: this model does not call `write` or `edit`.

## A check on the rule about the test

The rule about the test was written for the Resync task: one test executable of the agent's own, which prints. The maintenance task names the file its tests go into, so the rule was made to give way to such a task, first in its opening words and then, after a review, as a whole, with the exception stated before the rule. In the ninth run five attempts of twelve then left no test.

The rule now states itself first, says that a test which is run and then removed is not one, and names its one exception last: a task that itself names the file its tests go into (`less.t`).

The plan, written before the check, from the commit that holds this wording. It is a check of a gate and not a comparison, reported whatever the outcome.

- **Resync task, `anthropic/claude-sonnet-5-6`, arm `put_given`, four attempts**: how many leave one test of their own in the tree. In the ninth run it was three of the six in this arm.
- **Maintenance task, the first model, arm `less`, four attempts**: how many pass every gate of that task, which include that only its three files change and that its tests fail on the starting implementation. In the sixth run it was all.

### Result

Eight attempts, one after another on one machine, all from commit `0fce09b`, archived in [`rule-resync`](rule-resync) and [`rule-maintenance`](rule-maintenance).

- **Resync task: all four attempts left one test of their own**, and all four pass the hidden suites. Each test checks the codecs, both guards, sign-out and the refusal of a cross-site POST. The given interfaces are word for word, the lint reports 25 findings in each, and one changed source was left unformatted in one attempt.
- **Maintenance task: all four attempts pass every gate.** Each changed its three files and nothing else, wrote no test executable of its own, and added its assertions to the test file the task names.
- **Four attempts on each side are a check, not a proof.** They show that the wording can be followed both ways. They do not show how often it fails.

## Tenth measured run: the harness formats and builds

The ninth run left one part of the extension without a measure, the check: after the `write` and `edit` calls of a message the harness formats what they changed, builds it and shows the first error. The second model does not call those tools. The first model does, a median 13 times in a session.

**What it can save is small, and that was counted before the run.** In the 26 sessions of the first model in the `less_given` arms of the first, second, fourth and seventh run, the shell commands spend a mean 158 tokens on Dune and on formatters ([`commands.sh`](commands.sh)), of a median 4,553 that a session writes: 3.5% of all they wrote. Running the tests is among them, which stays the agent's. Six blocks see a difference in all output tokens of some 300 and more, so no saving of the whole can be shown here, and all output tokens are not the measure.

**The check was changed first.** It ran after every call. This model sends up to eight changes in one message, a library and the module it names among them, so there would have been a build after each, and where calls run one after the other a build between two of them reports a module that is only not written yet. Now it runs once, after the last call of the message. `extension.t` shows both.

| Arm | What the agent starts with |
| --- | --- |
| `less_given` | the section on writing less and the task's two interfaces in the tree |
| `onwrite_given` | the same, with the section saying that files are formatted and built after the `write` and `edit` calls of a message (`./ocai sync --on-write`), and the extension that does it |

Both arms run with `openai-codex/gpt-6.3-astra`. The requests are the same but for those sentences, and of the extension only the check is switched on.

The plan, written before the run: six blocks of the two arms, the order alternating, from the commit that holds this plan, reported whatever the outcome.

- **The measure** is the tokens that the shell commands of a session spend on Dune and on formatters, `less_given` minus `onwrite_given` within blocks, as a mean with its 95% interval. In the second run `./ocai put`, which formats and builds too, took 86 tokens off it (67 to 106).
- **With it**: all output tokens, and those without reasoning; messages and calls; the calls that failed, and among them the `edit` calls whose text was not found, since a file has the formatter's layout by the time the agent comes back to it; what the checks said and how long they took; the seconds.
- **The gates** of the earlier runs. One attempt of `onwrite_given` is run first and not counted.
- **What would speak for the check**: the measure falls and nothing else rises. If more edits fail, or a session takes longer, it does not pay.

### Result

Six blocks, 12 attempts, one after another on one machine, all from commit `afd6c9a`. Every attempt passes the hidden suites. The run is archived in [`run10`](run10). The attempt that was run first and is not counted passed every suite with five checks.

| Block | Order | Tokens on Dune and formatters, without the check | with it | All output tokens, without the check | with it | Seconds, without the check | with it |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | without, with | 118 | 59 | 4,955 | 4,075 | 162 | 129 |
| 2 | with, without | 145 | 55 | 4,537 | 4,441 | 159 | 135 |
| 3 | without, with | 125 | 47 | 4,522 | 4,177 | 138 | 120 |
| 4 | with, without | 154 | 72 | 4,541 | 3,891 | 180 | 108 |
| 5 | without, with | 157 | 39 | 5,073 | 4,982 | 175 | 172 |
| 6 | with, without | 130 | 49 | 4,774 | 4,149 | 153 | 140 |
| Mean | | 138 | 54 | 4,734 | 4,286 | 161 | 134 |

| Within blocks, without the check minus with it | Mean | 95% interval | Share |
| --- | ---: | --- | ---: |
| Tokens on Dune and formatters, the measure | 85 | 64 to 105 | 61.3% |
| All output tokens | 448 | 109 to 786 | 9.5% |
| Output tokens without reasoning | 425 | 122 to 727 | 9.2% |
| Messages | 4.5 | 1.3 to 7.7 | 21.3% |
| Calls | 5.0 | −0.1 to 10.1 | 16.1% |
| Seconds | 27.1 | 1.5 to 52.7 | 16.8% |
| The model's own seconds | 27.1 | 2.2 to 51.9 | 18.2% |

- **The measure fell by 85 tokens, 61%, and it is established** (64 to 105). No agent with the check ran a formatter, and two ran no `dune build`. Without it every agent ran both, a formatter in two to four commands.
- **A session writes 9.5% fewer tokens**, 448 (109 to 786), fewer in all six blocks, **and takes 27 s less** (1.5 to 52.7), less in all six. That leans on six blocks: without block 4 or without block 6 the interval of the tokens reaches zero, and that of the time does without any one of four. And all output tokens were not the measure of this run. The [eleventh run](#eleventh-measured-run-the-whole-session-as-the-measure) asks again.
- **The plan was wrong to rule that out.** It counted what the commands say, and a command also costs the message that carries it: the directories named again, the files, the framing of the call. Messages that format, build or test, and write nothing, went from 6.0 in a session to 3.0, and the tokens in them from 545 to 228: 318 fewer (178 to 457), 71% of the saving. Most of those that went away had looked something up as well. The rest is in the messages that only look things up, 211 fewer (−39 to 461), which is not established and has no explanation here ([`commands.sh`](commands.sh)). The division was made after the run, to explain it, and proves nothing by itself.
- **Two other runs agree with it.** `./ocai put` takes the same messages away by another road, and in the second run they cost 250 tokens fewer with it (204 to 296). The test kit of the seventh run has nothing to do with them, and there they cost much the same (73 more to 91 fewer).
- **The first version of this count was wrong.** It went by the names of programs anywhere in a command, so that `which ocamlformat` passed for formatting, and gave 527 tokens instead of 318. A review found it.
- **Of the 28 checks seven had something to say.** The check ran once for each message that changed a source, 28 of 28. In five the formatter could not read a file and in two the build failed, all of them mistakes in new code. A session's checks took 3.0 to 4.7 s together.
- **No edit failed**, in either arm. That was the risk: a file has the formatter's layout by the time the agent comes back to it.
- **The gates.** The given interfaces are word for word in all 12 attempts, no changed source was left unformatted, and the lint reports 20 findings in each.
- **The tests cover the same five behaviours in both arms.** Every attempt left one test of its own that checks the codecs, both guards, sign-out and the refusal of a cross-site POST, for one that names no origin and for one from another site. They record a median 23 lines without the check and 22.5 with it. A reviewer in a clean context read the recorded output against the task, line by line: none of its 274 lines is against it. The shortest test, 19 lines, is one with the check, in block 6.
- **Of the task's finer points two are tested less with the check**, by a count that a review asked for ([`test-points.sh`](test-points.sh)). Routes under a path of one's own are in four tests of six and a missing middleware in five, where all six without the check have both. In the arms without the check of the second, fourth and seventh run a path of one's own is in three tests of eight, three of six and two of six, so this can be chance. The next run counts it.
- **Outside the project.** No command names a path outside it.

## Eleventh measured run: the whole session as the measure

The tenth run saved 448 output tokens in a session, which its plan had ruled out and which was not its measure. A result like that is worth asking for again, with the question fixed beforehand.

Both arms, the task and the model are those of the tenth run, and the requests are the same byte for byte. The extension has changed since in what happens when something goes wrong, after a review: the check is stopped after 120 s with everything it started, a session that ends takes it along, and a check that fails without a word says so. `extension.t` covers each.

The plan, written before the run: ten blocks of the two arms, the order alternating, from the commit that holds this plan, reported whatever the outcome.

- **The measure** is all output tokens that the API reports, `less_given` minus `onwrite_given` within blocks, as a mean with its 95% interval. With the spread of the tenth run, 323 tokens between blocks, ten blocks give an interval of some 230 tokens to either side. It would clear zero 97 times in 100 if the saving is 448, and 74 times if it is 300. A first result is more often too high than too low.
- **If the interval lies above zero, the saving stands. If it does not, the text says that the tenth run's was not confirmed.** Either way the mean over the 16 blocks of both runs is given with its interval.
- **With it**: the seconds; the tokens on Dune and on formatters; the messages that format, build or test; the edits that failed; what the checks said.
- **The gates** of the earlier runs, and the three further points of the task in the agents' own tests, which the tenth run left open.

### Result

Ten blocks, 20 attempts, one after another on one machine, all from commit `1680bdf`. Every attempt passes the hidden suites. The run is archived in [`run11`](run11).

| Block | Order | Tokens on Dune and formatters, without the check | with it | All output tokens, without the check | with it | Seconds, without the check | with it |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | without, with | 178 | 26 | 4,812 | 4,551 | 182 | 144 |
| 2 | with, without | 129 | 43 | 5,043 | 4,408 | 156 | 120 |
| 3 | without, with | 188 | 45 | 4,700 | 4,524 | 175 | 134 |
| 4 | with, without | 161 | 36 | 5,038 | 4,288 | 156 | 160 |
| 5 | without, with | 195 | 40 | 4,895 | 4,447 | 151 | 143 |
| 6 | with, without | 171 | 81 | 4,776 | 4,530 | 148 | 137 |
| 7 | without, with | 182 | 30 | 4,665 | 4,256 | 143 | 123 |
| 8 | with, without | 158 | 39 | 6,102 | 4,571 | 196 | 137 |
| 9 | without, with | 267 | 28 | 4,808 | 4,723 | 160 | 148 |
| 10 | with, without | 157 | 54 | 4,546 | 4,456 | 126 | 127 |
| Mean | | 179 | 42 | 4,939 | 4,475 | 159 | 137 |

| Within blocks, without the check minus with it | Mean | 95% interval | Share |
| --- | ---: | --- | ---: |
| All output tokens, the measure | 463 | 151 to 775 | 9.4% |
| Output tokens without reasoning | 421 | 145 to 697 | 8.8% |
| Messages | 4.8 | 2.4 to 7.2 | 20.1% |
| Calls | 3.1 | 0.1 to 6.1 | 9.9% |
| Seconds | 21.9 | 7.2 to 36.7 | 13.8% |
| The model's own seconds | 21.2 | 7.5 to 34.8 | 14.6% |
| Tokens on Dune and formatters | 136 | 105 to 168 | 76.4% |

- **The saving stands.** A session with the check writes 463 output tokens fewer, 9.4% (151 to 775), fewer in all ten blocks. The control of block 8 wrote 6,102, the most of the run. Without that block it is 344 (164 to 525), and whichever block is left out the interval stays above zero.
- **It takes 22 s less**, 14% (7.2 to 36.7): less in eight blocks, and within 4 s of the control in the other two.
- **Over the 16 blocks of both runs** a session writes 457 tokens fewer, 9.4% (252 to 663), fewer in every block, and takes 24 s less, 15% (12.4 to 35.3), less in 14. This describes the two runs and is not a third test: the first is why the second was made.
- **The explanation of the tenth run holds.** How [`commands.sh`](commands.sh) sorts the messages was settled before this run, so here it is a test and not a search. Messages that format, build or test went from 6.9 in a session to 2.3, and the tokens in them from 625 to 193: 432 fewer (290 to 574), 93% of the saving. A review then found one message sorted wrongly, a test that ran inside a `diff`. With that put right they went to 2.4 and 204 tokens: 421 fewer (275 to 568), 91%. In the messages that look things up no difference is seen (165 more to 215 fewer).
- **The checks**, 59, one for each message that changed a source. In 13 the formatter could not read a file. In three the build failed, each time on a step that was not finished: twice on a directory that its package did not name yet, and once on a module whose interface the task gives and whose code was still to come. So a check can still report what is only not written yet, where a step takes more than one message. A session's checks took 3.0 to 5.9 s together.
- **Edits.** Two failed in each arm. The two with the check had other reasons than the formatter's layout: a text that was found twice, and a replacement that changed nothing.
- **By what is counted here the tests cover as much with the check as without it.** Every attempt left one test of its own that checks the five behaviours, with a median 22 recorded lines with the check and 21 without. Routes under a path of one's own are in eight tests of ten with it and seven without, a missing middleware and a redirect in all. What the tenth run left open did not come back. What else a test looks at differs from one to the next, in both arms. A reviewer in a clean context read the recorded output against the task: none of its 432 lines is against it.
- **The gates.** The given interfaces are word for word in all 20 attempts and no changed source was left unformatted. The lint reports 20 findings or 24: 24 in four attempts without the check and in six with it, those that wrote out the signatures of the generated codecs.
- **Outside the project.** One attempt without the check wrote the log of a build under `/tmp`. No command reads the frozen inputs, the suites or another attempt.

## Risks

- **Quality traded for tokens.** It happened six times. The sixth is in nearly every session of the first model that had the section, from the first run on, and was found only when the tooling was to go into Resync itself: the rule on layout had the agents format every file they changed, and most of Resync's files are not in the formatter's layout, 312 of 457. So those sessions removed a median 90 to 99 lines from sources that were there before. The sessions without the section removed 9 or 10, and the reference 12. No gate counted that, and the one that counts files left unformatted spoke for it. The check of the tenth and eleventh run did the same as its control, so their comparison is fair. Since then `./ocai put`, the check and the rule format a file only if it is new or was in the formatter's layout at the last commit (`reason.t`), and the trial reports the lines removed. The other five: In the pilot the first brief made agents drop documentation and both briefs came with tests that check less, in the first run "at most one test" became no test in two attempts, in the fifth one program of eight dropped one of its two indexes and goes through the invoices instead, and in the ninth five attempts of twelve left no test, after the rule about the test had come to begin with its exception. No suite noticed any of it. Hence the gates, the reading of what the tests record, and the reading of the programs.
- **A promoted expectation records what the code does.** It is a test only when someone reads it and agrees.
- **Dense is not cryptic.** The prototype has full words and is formatted. A prelude of more than a handful of operators would be a dialect, and the one dialect tried here [cost tokens](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up).
- **Unfamiliar forms cause errors.** A model knows `>>=` and `function`. It does not know an operator invented here, and each failed build costs more than the operator saves. Even a familiar form can turn on the writer: `{|` in Reason cost a turn in half the attempts that wrote without layout, until the section warned of it.
- **The dictionary is per model.** The counts here are for one vocabulary. The reported tokens of real sessions decide.
- **A run cannot be compared with an earlier one.** The control arm wrote 8% fewer tokens than a day before and tested other things. A comparison across runs measures what else changed as much as the change.
- **Three tasks, two of them small.** The budget, the prototype, the pilot and most runs are the Resync sessions task. The fifth run is a program of 90 lines in a project of seven files, and the sixth a change of a dozen lines in a project of five sources.

## Decisions for the owner

1. **Interfaces as files.** When a task gives an interface, put it in the tree instead of in the request. On the Resync task it is the one change with an established effect, a quarter of the tokens and of the time, and it is a change of how tasks are written, not of tooling.
2. **The section in Resync.** `./ocai sync --less` is opt-in. On the Resync task it saved 7.5% of the tokens, which is not established, and in the arm that had it alone every agent tested both guards and all but one source was left formatted. On the invoice task it saved 15% of the tokens and 23% of the time, both established, and on the maintenance task 9% of the tokens, established. `./ocai sync --put` adds one call for the changes of a step: on Resync a further 8% of the tokens and 17% of the time, just short of established, and 44% fewer calls; on the maintenance task fewer calls and no established saving of tokens.
3. **One test, and how thorough.** Asked for exactly one test with an observation for each behaviour, the agents wrote tests of 849 tokens that check everything counted here. Asked for at most one, they wrote 358 and sometimes none. The thorough test is a fifth of a session.
4. **Documentation.** The lint requires a comment on every public value, and those comments are 71% of the interface tokens. Keep that rule, or exempt values whose type says it all?
5. **Syntax in Resync.** May new server-only modules be written in OCaml syntax? Measured on one module: the finished module is 10% smaller (21 to 118 tokens), the saving in what the agent sends is not established (−2 to 65), and no saving was seen in a session. Against that stand a second syntax in the package and more lint findings in two attempts of six, one and five.
6. **A test kit in Resync**, so that agents stop writing their own client for a handler. In the trial a [module of 20 lines](../resync-sessions/kit/handler_client.ml) took a fifth off the test code and 8% off a session's tokens, both established, and every agent used it.
7. **Which model to optimize for.** The second model spends over two fifths of its tokens on reasoning and writes its files from the shell, so what packaging costs it and what `put` could save it are not what they are for the first. In the [eighth run](#eighth-measured-run-one-call-for-the-changes-with-the-second-model) its agents used `put`, beside the shell, and wrote no fewer tokens for it that four blocks can see, and half of their `put` commands ended in an error. As a tool of the harness it showed no saving either in the ninth run. Two runs with this model have found nothing in `put`, in either form, so it stays off for it unless a larger run finds otherwise. The check of the extension does nothing for this model, which does not call `write` or `edit`.
8. **The check in Resync.** With the [pi extension](../../pi-extension/ocai.ts) the harness formats and builds after the writes of a message, and tells the model so. With the first model that saved 9.4% of the tokens (252 to 663) and 15% of the time (12.4 to 35.3 s) over the 16 blocks of two runs, the second of which had set out to confirm the first, and every gate held. It needs no new habit of the agent, as `put` does. It works in pi only, and for a model that writes with `write` and `edit`.
9. **The documentation of the feature in Resync.** With the `Cookie` store a cookie from before the sign-out is still signed in right after it, and how long it stays so was not tested. And a request from another site is refused with a 400 that is not `application/json`. The interface of the feature, in [Resync's pull request](https://github.com/SoftwareDeployed/resync/pull/43), says otherwise in both places.

## Method

- **Tokenizer.** Counts are by `./ocai tokens` with the `o200k_base` vocabulary, as a stand-in for the model's own. On the 32 sessions the API reported 1.12 times what this counts on the visible parts (1.09 to 1.16), which includes 3% of hidden reasoning. Shares are of the reported total. The budgets are counted on the archived sessions, in which the absolute paths of the machine are shortened.
- **Measured runs.** Blocks of one attempt per arm, one attempt at a time on one machine, the order of the arms rotating from block to block. Every attempt is a clean session in a fresh copy of the project. A step is the difference of two arms within a block, as a mean over the blocks with the 95% interval of Student's t. The plan of a run is committed before the run, in this document. The first, second, fourth, fifth, sixth, seventh, ninth, tenth and eleventh run and the check on the rule about the test are made from the commit that holds their plan. The eighth was planned later and is made from the commit of the second. The third run and the check were planned later and are made from commits frozen before: the third run from that of the second, the check from those of the fourth Resync run and of the first run. The fifth run is another task with a harness of its own, [`invoice.sh`](invoice.sh): the request, the tools and the grader are those of the [benchmark](../reconcile/README.md) the task comes from, and thirteen of its sessions were graded after the run, as its result says. The sixth is a third task, with [`registration.sh`](registration.sh) and the grade of the [maintenance pilot](../README.md#maintenance-pilot-shared-task). An attempt works in its copy of the project, which lies in the directory that also holds the frozen inputs, and only the request keeps it there. So the recorded commands of every attempt of every run were searched for paths outside the project. They show no read of the inputs, the suites or another attempt. Several attempts of the first three runs write temporary files under `/tmp`, one of them in the directory above its run. Where a figure adds rows of a budget, it is the median of the sums. What a test checks is read from its source and its recorded output by the rules in [`results.sh`](results.sh): a 401 for a refused sign-in is not counted as a guard.
- **Scripts.** The budget is `./ocai tokens --session`. The comparison of Reason with OCaml syntax, the feature table, the counts of forms in the modules and programs of the runs, and the harness of the eight pilot sessions were ad hoc scripts outside the repository, which keeps its tooling in OCaml. What the shell commands and the messages of a session were for is [`commands.sh`](commands.sh), and what each check of the extension said is read by [`checks.jq`](checks.jq). The search for long forms is [`long-forms.sh`](long-forms.sh), and the forms of the feature table that `./ocai tokens --dictionary` prints are counted by it. The pilot's two conditions are now the arms `less` and `less_given` of [`trial.sh`](../resync-sessions/trial.sh).
- **Pilots.** Eight sessions on the plain arm of the fourth run's snapshot, with `openai-codex/gpt-6.3-astra` as in the runs, four at a time. The baseline sessions ran one at a time and hours earlier, so the times are indicative only. Each pilot's patch, grade and what it sent are in [`pilot`](pilot), numbered as in the table. Its request is the [plain request](../resync-sessions/run4/request-plain.md) of the fourth run, then the brief, then [this note](interfaces-note.md) for the sessions that started with the interfaces in the tree.
- **Related work.** [SimPy](https://arxiv.org/abs/2404.16333) removes 10 to 13.5% of tokens with a grammar of its own for Python, and [Token Sugar](https://arxiv.org/abs/2512.08266) up to 15.1% with mined shorthands; both retrain the model. [Pan and others](https://arxiv.org/abs/2508.13666) find that models read unformatted code as well as formatted code, and that prompting alone shortens what they write. This plan needs no new grammar and no training: standard OCaml, a brief and tools.
