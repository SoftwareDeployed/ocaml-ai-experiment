# Output tokens: where they go, and a plan to write less

The [four Resync runs](../resync-sessions/README.md) showed that looking things up faster is worth a few percent. A session's time is mostly the tokens the model writes: a median 32 s per 1,000 output tokens across the 32 measured sessions (27.5 to 40.8). This document counts where those tokens go, tests what OCaml's own features can remove, and sets out a plan.

**Eight pilot sessions say a large cut is within reach.** Two sessions given a 360-token brief on writing less wrote 4,837 and 5,540 output tokens, where the 16 plain sessions of the runs wrote a median 6,789. Four sessions that also started with the task's interfaces in the tree wrote 3,582 to 4,609, fewer than any measured session, and took 116 to 147 s against a median 215 s. All eight passed every hidden suite. Their own tests check less than the baseline's did, so part of that is not free. These are pilots: eight sessions, unpaired, four at a time. They show a direction and not a size.

**Most of the tokens are not code.** Code is a third of what an agent writes. Nearly 40% is packaging: paths, JSON escaping, argument names, text to find. Documentation that the request already contained is another 11%. So OCaml's syntax is one lever among several, and the plan below uses them all.

## Where the tokens go

Median of the 32 sessions of the four runs, 6,652 output tokens and 40 tool calls per session, as [`./ocai tokens --session`](#step-0-count-tokens-in-the-repository) counts what the model sent.

| What the model wrote | Tokens | Share |
| --- | ---: | ---: |
| Implementation code | 934 | 14.0% |
| Test code | 809 | 12.2% |
| Interface signatures | 310 | 4.7% |
| Build files | 191 | 2.9% |
| Documentation comments of interfaces | 761 | 11.4% |
| Other comments | 31 | 0.5% |
| Paths, in tool arguments and in commands | 750 | 11.3% |
| Argument names and JSON structure of tool calls | 615 | 9.2% |
| JSON escaping of file text: `\n` and `\"` | 417 | 6.3% |
| Text to find, in edits | 262 | 3.9% |
| Shell commands without their paths | 514 | 7.7% |
| Messages to the user and reasoning summaries | 174 | 2.6% |
| Hidden reasoning | 216 | 3.2% |
| Not accounted: call framing, tokenizer differences, paths the archive shortened | 534 | 8.0% |

- **Code is 34%**: 2,244 tokens of implementation, tests, signatures and build files.
- **Packaging is 39%**: paths, JSON structure, escaping, text to find and what is not accounted. None of it is program text.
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

**Syntax alone does not pay; idiom does.** The 64 Reason implementation and test files the agents wrote, converted to OCaml by `refmt` and laid out by `ocamlformat`, take 5% more tokens, not fewer: `f (g x) (h y)` is 9 tokens and `f(g(x), h(y))` is 7. Written with OCaml's idioms the same module is 17% smaller than dense Reason and 30% smaller than the reference. An [earlier trial](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up) found the same from the other side: the same agent wrote 24% more tokens in Reason syntax than in OCaml.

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
| Punning | `{ id = id; role = role }`, `~status:status` | `{ id; role }`, `~status` | 9 → 5, 8 → 5 |
| Optional arguments | `Option.value` on each | `?(store = Memory)` | 26 → 22 |
| `open` | `Dream.get`, `Dream.post`, … | `open Dream` | 1 less per use |
| Knowing the library | ``Dream.respond ~status:`Unauthorized ""`` | ``empty `Unauthorized`` | 7 → 3 |
| No layout | as formatted | on as few lines as the syntax allows, then the formatter | 8% less, 18% as sent |

What does not pay: one-letter names, a short alias for a module whose name is already one token, `>|=`, custom index operators, `let%lwt` where `let*` or `>>=` will do, and translating Reason to OCaml without changing how it is written.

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
- **Where sessions 5 and 6 differ from the baseline budget:** test code 809 → about 310, escaping 417 → about 155, implementation 934 → about 755, argument names and JSON structure 615 → 500, and no `read` calls at all. Paths and shell commands together did not shrink: 1,264 → about 1,390. The paths got shorter, and reading moved from `read` calls into shell commands.
- **With the interfaces in the tree** the interface text disappears from the output: 1,071 → 41 tokens in sessions 7 and 8.
- **Times follow the tokens.** Session 7 wrote 53% of the baseline's tokens in 54% of its time.
- **The tests are shorter, and they check less.** Six sessions wrote a printing test of 42 to 60 lines that records 6 to 16 observations, where a plain baseline test is a median 96 lines. One of the six checks the JSON codecs, which 27 of the 32 baseline sessions did, and three check the role guard, which 17 did. Two sessions wrote no test of their own, which the brief allows and one baseline session also did. So part of the drop in test code is checks left out, and the pilot cannot say how much.
- **Nothing was left unformatted.** Every source the eight sessions changed is exactly as `refmt` or `ocamlformat` writes it, and with the second brief the lint reports what it reports for the baseline.

What is left in sessions 7 and 8, about 3,800 tokens: implementation 730, shell commands 710, paths 660, argument names and JSON structure 500, text to find 260, build files 140, tests 0 and 265.

## Plan

The measure is the output tokens the API reports for a session, with the hidden suites as the gate. Between sessions they vary by 8% (a standard deviation of 521), and by 640 between the arms of a pair. At that spread four pairs can show a difference of about 1,350 tokens and six pairs one of about 900 (two-sided 5%, power 80%). Each run reports the mean difference with its 95% interval, and time with it.

Each step is measured against the step before it, in pairs, and not against the baseline of this document. The estimates in the table are of what a step removes from what the step before leaves.

Every step has the same gates:

- all hidden suites pass;
- documentation given by the task is kept word for word;
- the agent's own test covers the behaviours the task lists, and someone other than its author reads the promoted output;
- `./ocai lint` reports no more findings than the arm it is compared with;
- the files are as the formatter writes them.

| Step | What | Estimate per session | Evidence |
| --- | --- | ---: | --- |
| 0 | Count tokens in the repository | | prerequisite |
| 1 | The brief, generated by `./ocai sync` | −1,200 to −1,900 | pilot sessions 5 and 6 |
| 2 | Nothing given is retyped | −1,000 to −1,300 | pilot sessions 7 and 8 |
| 3 | Dense OCaml: rules, a small prelude, a token lint | −100 to −300 | prototype |
| 4 | Printing tests and a test kit | not known | none yet |
| 5 | Cheaper calls: `./ocai put`, handles | −600 to −900 | what sessions 7 and 8 still spend on paths, JSON structure and text to find, 1,420 tokens |
| 6 | All together, a second task, a second model | 3,300 or less, half the baseline | |

### Step 0: count tokens in the repository

**Done.** The first numbers of this document came from scripts outside the repository. They are now counted here, from what is archived: [`sent.jq`](../resync-sessions/sent.jq) keeps what the model sent in each session, and every archived session and [pilot](pilot) has its `sent.jsonl`.

1. `./ocai tokens FILE...` counts the tokens of files or of standard input. [`tokens.ml`](../../bin/tokens.ml) is byte-pair encoding in OCaml over the published `o200k_base` vocabulary, which `./ocai tokens --fetch` downloads once. On 18 files of this repository, sources, prose, patches and archives, it gives the same count as [tiktoken](https://github.com/openai/tiktoken) for every one.
2. `./ocai tokens --session SENT.jsonl` prints the budget of one session, and [`budget.jq`](budget.jq) the medians over many. [`results.sh`](results.sh) stores it for every attempt of a run.
3. `./ocai tokens --dictionary` prints which operators are one token and what a dozen OCaml forms cost, for the vocabulary in use, since every model family has its own.

```sh
./ocai tokens --fetch
./ocai tokens --session --json experiments/resync-sessions/run*/pair*/*/sent.jsonl \
  | jq -s -r -f experiments/output-tokens/budget.jq
```

Two things differ from the first count. A path in a command is now any unquoted word with a slash, so `$a/js` counts as one. And the archive shortens the machine's absolute paths, a median 88 tokens a session that the model did send and that are now in the last row.

### Step 1: the brief

1. `./ocai sync --less` adds a section on writing less to the block it generates in `AGENTS.md`. It derives the section from the project: the formatter commands that exist (`refmt`, and `ocamlformat` where there is an `.ocamlformat`), a long directory of the project as the example of a path to name once, the recipe for a printing test, few calls. Without a formatter it does not ask for code without layout. **Done**, with `less.t`.
2. The rule on comments names what to keep: documentation of interfaces, word for word, and reasons the code cannot show. The rule on tests asks for one observation for each behaviour the task lists. **Done.**
3. Measured run: [six blocks](#first-measured-run-the-brief-and-the-interfaces-in-the-tree) with the current CLI in every arm and the section in two.

The two pilot sessions wrote a mean 5,190 tokens.

### Step 2: nothing given is retyped

1. The trial harness gets a variant that starts with the task's interfaces in the tree, as the pilot did. It is a different task setup and is reported as one. **Done**: an arm of `trial.sh` whose name ends in `_given`.
2. `./ocai intf FILE` writes the interface of an implementation, from the signature the compiler inferred and the comments in the implementation, for the tasks in which the agent designs the interface. `show` already prints that signature.
3. `./ocai new lib|test NAME DIR` writes a Dune stanza that follows the project's naming, since a library name here is 7 tokens and is written twice.

The four pilot sessions wrote a median 3,960 tokens. That setup is not tooling, and step 6 reports it apart.

### Step 3: dense OCaml

1. **Rules**, added to the brief: `open` what you call; `>>=` and `function`; or-patterns with a local open; punning; `{ t with … }`; no lambda around a function; derivers before hand-written code; optional arguments with defaults; operators only from the one-token column; full words for names.
2. **OCaml syntax for new server-only modules**, where the project allows it. In Resync that is a decision for its owner.
3. **A small prelude**, opened for a directory by one line of Dune, `(env (_ (flags (:standard -open Kit))))`, which was tested. It holds only what mining shows to be frequent and what costs one token: candidates are `>>` for composition, `<$>` for mapping a promise, and `show` for printing tests. `./ocai bootstrap --kit` installs it.
4. **Mining**: `./ocai tokens --mine DIR` lists the repeated shapes that cost the most tokens in a project, which is how [Token Sugar](https://arxiv.org/abs/2512.08266) chose its shorthands. Resync has 922 `None` branches, 1,200 uses of `Js.` and 618 of `React.`.
5. **A token lint**: `./ocai lint --tokens` names a long form, its short form and the tokens between them. It advises and does not fail.
6. **`./ocai fmt`** formats what changed, so that writing without layout ends in one short command.

Measured on the tokens of implementation and test code, and on the number of failed builds: dense code must not cost more turns.

### Step 4: printing tests

The pilot showed the form works and the coverage does not look after itself. So this step starts from what a test has to cover.

1. The brief asks for one observation for each behaviour the task lists, and the gate checks it.
2. `./ocai new test` creates the `(test)` stanza and the empty `.expected` file.
3. A test kit in the project for its own domain, here a client for a Dream handler that keeps cookies and prints each answer. The [invoice task](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up) showed that a helper pays when the agent need not look it up, so the kit's interface goes into the summary.

### Step 5: cheaper calls

1. **`./ocai put`** reads every change of a step on standard input: a whole file, the new text of one definition or Dune stanza found by its name, text to add at the end, or a replacement of text. A directory is named once at the top and used as `$a`. Nothing is written unless every section applies. It then formats, builds the directories it touched and prints the first error. One call replaces a dozen `write` and `edit` calls, their paths, their text to find, and the format and build calls after them. **Done**, with `put.t`.
2. **`./ocai sync --put`** writes the section with a rule that asks for it, and the arm `put` of `trial.sh` starts with that. **Done.**
3. **Only then** look at what the harness itself can do, such as a write tool whose argument is not JSON.

### Step 6: together, and elsewhere

Six pairs or more with everything, against the current CLI. The run that starts with the interfaces in the tree is reported apart from the one that does not, since that part is how a task is handed over and not tooling. Then a second task in another project, since everything here was designed from traces of one task. Then a second model family, with its own dictionary.

Steps 0 to 2 are small and carry most of the expected saving. Steps 3 and 4 are where OCaml's features come in and are worth less on this task. Step 5 is the largest piece of work.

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

## Risks

- **Quality traded for tokens.** It happened twice in the pilot. The first brief made agents drop documentation, and both briefs produced tests that check less. No suite noticed either. Hence the gates.
- **A promoted expectation records what the code does.** It is a test only when someone reads it and agrees.
- **Dense is not cryptic.** The prototype has full words and is formatted. A prelude of more than a handful of operators would be a dialect, and the one dialect tried here [cost tokens](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up).
- **Unfamiliar forms cause errors.** A model knows `>>=` and `function`. It does not know an operator invented here, and each failed build costs more than the operator saves. The prelude stays small, and failed builds are counted.
- **The dictionary is per model.** The counts here are for one vocabulary. The reported tokens of real sessions decide.
- **One task.** The budget, the prototype and the pilot are all the Resync sessions task.

## Decisions for the owner

1. **Documentation.** The lint requires a comment on every public value, and those comments are 71% of the interface tokens. Keep that rule, or exempt values whose type says it all?
2. **Syntax in Resync.** May new server-only modules be written in OCaml syntax?
3. **A prelude opened by a flag** in Resync, or rules only?
4. **Interfaces as files** as the normal way to hand over a task.
5. **Which model to optimize for**, since the dictionary differs.

## Method

- **Tokenizer.** Counts are by `./ocai tokens` with the `o200k_base` vocabulary, as a stand-in for the model's own. On the 32 sessions the API reported 1.12 times what this counts on the visible parts (1.09 to 1.16), which includes 3% of hidden reasoning. Shares are of the reported total.
- **Scripts.** The budget is `./ocai tokens --session`. The comparison of Reason with OCaml syntax, the feature table and the harness of the eight pilot sessions were ad hoc scripts outside the repository, which keeps its tooling in OCaml. The pilot's two conditions are now the arms `less` and `less_given` of [`trial.sh`](../resync-sessions/trial.sh).
- **Pilots.** Eight sessions on the plain arm of the fourth run's snapshot, with `openai-codex/gpt-6.3-astra` as in the runs, four at a time. The baseline sessions ran one at a time and hours earlier, so the times are indicative only. Each pilot's patch, grade and what it sent are in [`pilot`](pilot), numbered as in the table. Its request is the [plain request](../resync-sessions/run4/request-plain.md) of the fourth run, then the brief, then [this note](interfaces-note.md) for the sessions that started with the interfaces in the tree.
- **Related work.** [SimPy](https://arxiv.org/abs/2404.16333) removes 10 to 13.5% of tokens with a grammar of its own for Python, and [Token Sugar](https://arxiv.org/abs/2512.08266) up to 15.1% with mined shorthands; both retrain the model. [Pan and others](https://arxiv.org/abs/2508.13666) find that models read unformatted code as well as formatted code, and that prompting alone shortens what they write. This plan needs no new grammar and no training: standard OCaml, a brief and tools.
