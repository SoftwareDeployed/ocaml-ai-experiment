# Sign-in sessions in Resync: one feature in a real project

The earlier comparisons used small projects written for the purpose. This one asks fresh agents to add a feature to [Resync](https://github.com/SoftwareDeployed/resync), a Reason and OCaml 5.5.2 monorepo of 409 sources that the CLI had never been run in. The feature is real: [`reference.patch`](reference.patch) is the implementation written for Resync, as it stood when the run was frozen. It has since become [Resync pull request #43](https://github.com/SoftwareDeployed/resync/pull/43).

**Over three runs of four pairs every submission passed, and the agent with the CLI finished first in 9 of the 12 pairs, by a median 17.6 s on a task that took 160 to 270 s (1.082×).** It was ahead in all eight pairs of the first two runs and in one of four in the third. With no real difference between the arms, a split of 9 to 3 or wider comes up about one time in seven.

| Run | New in the CLI | CLI ahead | Median plain | Median with the CLI | Median saved | Speedup |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| [First](#result) | summary of a large tree, inferred signatures | 4 of 4 | 197.1 s | 187.2 s | 11.5 s | 1.069× |
| [Second](#second-run-declarations-as-written) | `show` prints declarations as written | 4 of 4 | 231.6 s | 203.1 s | 22.7 s | 1.112× |
| [Third](#third-run-what-the-projects-derivers-need) | derivers in use and what their files open | 1 of 4 | 225.8 s | 232.8 s | −6.1 s | 0.974× |
| All | | 9 of 12 | | | 17.6 s | 1.082× |

What repeats in every run is smaller than those margins. The agent with the CLI spent less time reading and searching in 11 of the 12 pairs, by a median 10.1 s, and reached its first edit sooner in 10. Time spent writing favoured neither arm and moved single pairs by up to 26 s either way. [Where the time goes](#where-the-time-goes) has the numbers.

A [pilot pair](#pilot) on a first version of the task had gone the other way: 246 s without the CLI and 307 s with it, both correct. It led to [three changes](../tooling.md#a-feature-in-a-real-project-the-summary-named-no-convention-and-most-code-had-no-interface) in the CLI, and the first run is the planned check of those changes.

## Task

[`task.md`](task.md) asks for three things.

1. JSON codecs for `Auth.user` and `Auth.auth_state` in both builds of the module, the one Melange compiles for the browser and the native one, following the project's `[@deriving json]` convention and writing the same JSON on both.
2. `Server_builder.with_dream_middleware` and `Server_builder.handler`.
3. A new Dream library with one module, `AuthSession`: cookie sessions holding one `Auth.user`, routes for sign-in, sign-out and the current state, guards, and three stores.

The request gives every signature and the behavior in words. It names the package and the convention, but not the files or the Dune and preprocessor setup.

A submission passes if all of these hold.

| Check | What runs |
| --- | --- |
| Browser library | `dune build` of the Melange build of `Auth` |
| Native suite | [11 tests](acceptance-native/acceptance_test.re) that drive a server in process like a browser keeping its cookies |
| Node suite | [5 tests](acceptance-js/AuthCodecTest.re) of the browser build of `Auth`, run by Node |
| Existing tests | the 6 tests of the auth package and the 39 of the Dream middleware |

The suites are the reference feature's own tests. Mutating the reference seven ways (no origin check, no new session at sign-in, wrong status for a wrong role, a damaged session raising, the readiness probe behind the middlewares, the native decoder refusing unknown fields, the browser encoder renaming a case) fails one suite each time.

## Setup

Each attempt runs in a new Git repository holding Resync at commit [`b4f72f0`](https://github.com/SoftwareDeployed/resync/commit/b4f72f0b19feb2b8b1b286242daf4633b13c5b42), with no other branch or history. The auth library, its tests and the middleware tests are built before the timer starts.

The arm with the CLI also gets `./ocai bootstrap` and `./ocai sync` before the timer starts, so the CLI is built and `AGENTS.md` ends with the generated summary. Nothing else differs.

Both arms are [Pi](https://github.com/badlogic/pi-mono) sessions with `openai-codex/gpt-6.3-astra` at medium thinking and the tools `read`, `bash`, `ls`, `edit` and `write`. They have no skills, context files, extensions or network. The request is Resync's `AGENTS.md`, the task and one line saying which tools are allowed. Time runs from launching the agent to its exit, with a limit of 30 minutes. Grading happens after the exit.

Pairs run one after another on a shared machine. Odd pairs start with the plain arm and even pairs with the CLI arm.

## Pilot

The first version of the task had string codecs named `to_json` and `of_json`, a module named `Session`, and a request that also named every file. One pair ran, plain arm first, with the CLI at commit `e210d4d`. Its [task](pilot/task.md), [hidden suite](pilot/acceptance_test.re) and both submissions are in [`pilot`](pilot).

| | Plain | With the CLI |
| --- | ---: | ---: |
| Seconds, launch to exit | 246 | 307 |
| Seconds the model worked | 230 | 288 |
| Seconds in tools | 6 | 7 |
| Turns | 37 | 41 |
| Tool calls | 45 | 49 |
| Output tokens | 8,207 | 9,457 |
| Hidden suite | 10 of 10 | 10 of 10 |
| Existing tests | 45 of 45 | 45 of 45 |

One pair says nothing reliable about speed. The [call lists](pilot/ocai/calls.tsv) say more. The agent with the CLI used it in two calls: `./ocai help`, then `brief` on the package with `show Server_builder`. From there it read the same files and searched the same installed sources as the [plain agent](pilot/plain/calls.tsv). Each made 15 calls before its first edit, and each spent several of them in the sources of Dream and of JSON libraries.

The pilot is not part of the result below. Its task differs, and the interface it specified did not follow Resync's JSON convention.

## Result

The plan, written before the run: four pairs on the task above, from the commit that froze the CLI changes, this task and these suites, reported whatever the outcome. A pair counts only if both submissions pass. The run used commit [`0692431`](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/069243197f57e955e8db1c0b68d1005b33d733e8). All eight submissions passed every check.

| Pair | Ran first | Plain | With the CLI | Saved | Speedup |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | 211.0 s | 182.9 s | 28.1 s | 1.154× |
| 2 | CLI | 200.2 s | 196.6 s | 3.6 s | 1.018× |
| 3 | plain | 194.1 s | 191.4 s | 2.7 s | 1.014× |
| 4 | CLI | 182.9 s | 163.5 s | 19.4 s | 1.119× |

Median elapsed time was **197.1 s plain against 187.2 s with the CLI**. The median of the four differences was **11.5 s shorter** with the CLI (**1.069×**). `saved = plain − CLI` and `speedup = plain / CLI`, as in the other benchmarks; [`results.json`](run1/results.json) has every number.

The CLI arm was ahead in all four pairs, whichever arm ran first. That alone is weak evidence: with four pairs, four results in the same direction happen by chance one time in eight. Two margins were under 4 s, about what two runs of the same arm differ by here (the four plain runs span 28 s).

### Where the difference came from

| Median of four | Plain | With the CLI |
| --- | ---: | ---: |
| Tool calls before the first edit | 15.5 | 11.5 |
| Seconds to the first edit | 46.6 | 39.8 |
| Turns | 27 | 26 |
| Tool calls | 43 | 41 |
| Output tokens | 6,590 | 6,175 |
| Calls that used the CLI | 0 | 6.5 |

Every agent with the CLI opened with one call that ran `./ocai help` and `brief` on the two directories it was about to change, which is what the generated summary told it to do. Each then used `show` on Dream's installed interface for its session declarations. The plain agents searched Dream with `rg` or `grep` five to nine times a session, the agents with the CLI two to four. All four read the inferred signature of `Melange_json`, a library that ships no `.mli`. All four used `brief` or `show` again later, on the test directory or on the modules they had just written.

These counts come from the full commands in the raw events and are in [`results.json`](run1/results.json). The call lists in [`run1`](run1), for example [pair 1 with the CLI](run1/pair1/ocai/calls.tsv) and [without](run1/pair1/plain/calls.tsv), show only the first 160 characters of each command, so a chained call can hide its later commands.

Both arms still opened Dream's implementation files, three to six times a session. Its interface does not say what happens to a session call when the middleware is missing, and the task needed to know.

The start is where the CLI saved time: a median 4 fewer calls and 7 s before the first edit. After that the two arms did the same work. The two large margins are the pairs in which the CLI arm also needed fewer turns overall (25 against 32, and 22 against 27). In the other two it took one or two turns more and finished about 3 s ahead.

About 93% of every session was the model working, and 3 to 7 s were spent in tools. The CLI does not touch that part.

No agent ran `./ocai lint`. Six put `[@deriving json]` on the types in the interface, and two wrote the four codec signatures out without documentation. The lint reads syntax before preprocessing, so it does not see the values a deriver adds: only those two got findings, eight each.

### Limits

This is one task, one model and four pairs on a machine shared with other work. The request gave every signature, so no agent had to design anything. The pilot cannot be compared with the run: its task, its request and the CLI all differ.

The Resync branch moved on after the run. A review of the reference found that Dream's origin check refuses a sign-in from an https page when a proxy in front of the server ends TLS, and that Dream leaves `Secure` off the session cookie there, so the branch now carries its own origin check and marks the cookie itself. It also gained a browser client, `AuthClient`, tested in Node against a running server. An [independent review](https://github.com/SoftwareDeployed/resync/pull/43#issuecomment-8177288463) of the branch then found six more things to change, among them session answers without a cache policy and client calls whose answers could cross. None of this is in the task: the task, suites and [`reference.patch`](reference.patch) here are the ones the runs used. The final branch still passes those suites.

## Second run: declarations as written

The call lists of the first run showed a defect in `show`. The agents with the CLI ran 29 `show` commands and cut the output of 23 down with `head`, `cut`, `grep` or `tail`. It printed OCaml documentation comments as one-line attributes with escaped newlines: 3,582 bytes and a line of 1,162 characters for seven of Dream's session declarations. [`show` now prints declarations as written](../tooling.md#what-that-run-showed-about-show-and-the-lint), which is 3,097 bytes with no line over 148 characters for the same seven.

The plan, written before the run: four more pairs on the same task and suites, from the commit that freezes that change, alternating which arm runs first, reported whatever the outcome.

The run used commit [`d860aa9`](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/d860aa9ba4f45daa964f181d7d759fc8b4f92e6a). The task, the suites and both requests are byte for byte those of the first run. What differs is the CLI the agents could call: `show` prints declarations as written, and the lint has one more rule. All eight submissions passed every check.

| Pair | Ran first | Plain | With the CLI | Saved | Speedup |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | 233.9 s | 215.7 s | 18.2 s | 1.084× |
| 2 | CLI | 229.2 s | 212.2 s | 17.0 s | 1.080× |
| 3 | plain | 253.6 s | 182.7 s | 70.9 s | 1.388× |
| 4 | CLI | 221.1 s | 193.9 s | 27.2 s | 1.140× |

Median elapsed time was **231.6 s plain against 203.1 s with the CLI**. The median of the four differences was **22.7 s shorter** with the CLI (**1.112×**), and the CLI arm was ahead in all four pairs again. [`results.json`](run2/results.json) has every number.

| Median of four | Plain | With the CLI |
| --- | ---: | ---: |
| Tool calls before the first edit | 16.5 | 9.5 |
| Seconds to the first edit | 52.6 | 41.6 |
| Turns | 29 | 27 |
| Tool calls | 51.5 | 39.5 |
| Output tokens | 7,309 | 6,415 |
| Calls that used the CLI | 0 | 7 |

Read the margin with care.

- **One pair is much larger than the rest.** In pair 3 the plain agent made its first eight edits one per turn and took 43 turns, where the other fifteen sessions of the two runs took 22 to 32. About 26 s of that pair's 71 s is time spent writing files, which the CLI does not touch. The other three pairs are 17 to 27 s apart.
- **Times do not compare across the runs.** The plain arm had the same inputs in both and took a median 231.6 s here against 197.1 s an hour earlier. Compare pairs within a run.
- **Other work shared the machine during pairs 1 and 2**: a database container, a browser check, builds and tests of the Resync branch, and this repository's test suites at low priority. Time inside tools was 4.3 to 7.8 s a session, against 3.1 to 7.1 s in the first run. During pairs 3 and 4 only log analysis ran.

### What changed in the sessions, and what did not

- **No agent cut `show` output by columns.** In the first run 4 of 29 commands did, and that is how documentation was lost. Agents still cut by lines: 26 of 34 commands were cut down, against 23 of 29.
- **Printing as written cost something too.** `Dream.request` names a value and a type, and the type is one line of a recursive group that is 131 lines as written. Two agents asked for it in a batch and kept the first 60 or 70 lines, so what followed the group never reached them. One asked again. The first run printed the same batch in 39 long lines.
- **A wrong name still cost a whole batch.** In one session here and two in the first run an agent guessed `Dream.session` among up to 12 names, got only an error, and sent the batch again.
- **No agent ran `./ocai lint`, as before.** With its new rule the lint reports the derived types that the first run's lint could not see: four findings in each of the six submissions that put `[@deriving json]` in the interface.

This run does not show that printing declarations as written made agents faster, and it does not show the opposite. It shows the CLI arm ahead again, and it shows two defects in `show` that the [next change](../tooling.md#what-the-second-run-showed-a-wrong-name-cost-a-whole-batch) fixes: a wrong name no longer costs the batch, and a name in a group prints its own declaration.

After these two runs the CLI arm had finished first in all eight pairs, by a median 18.8 s (1.102×). Eight results in one direction happen by chance one time in 128. The [third run](#third-run-what-the-projects-derivers-need) did not continue that.

## Third run: what the project's derivers need

The first two runs were read for what the agents looked up. Read for what they wrote and built, they show one build error in 14 of the 16 sessions: `Unbound value string_of_json`, in both `Auth` files, right after the agent put `[@deriving json]` on a record. Six of the eight plain sessions hit it and all eight with the CLI. Each agent then looked up how the project uses the deriver, added `open Melange_json.Primitives` to both files and built again.

The task says to follow the project's `[@deriving json]` conventions, and the generated summary named the preprocessor. Neither says that a file which derives has to open the primitives. [`brief` now does](../tooling.md#the-same-build-error-in-14-of-16-sessions): for Resync its summary gains the line `Derivers in use: json in 10 files, 9 of which open Melange_json.Primitives; jsConverter in 1 file. A file that derives usually needs the same open.`

The plan, written before the run: four more pairs on the same task and suites, from the commit that freezes that change, alternating which arm runs first, reported whatever the outcome. Besides the times, the run counts the sessions of each arm in which a build fails on an unbound converter. The CLI of this run also has the `show` changes made after the second run, so the two cannot be told apart, and the change was designed from traces of this same task.

The run used commit [`a69c904`](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/a69c904755a12ad9e8cc613990cfe264e9276a0a). The task, the suites and the plain request are byte for byte those of the first two runs, and the request of the CLI arm differs from the second run's by that one line. All eight submissions passed every check.

| Pair | Ran first | Plain | With the CLI | Saved | Speedup |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | 212.4 s | 229.5 s | −17.1 s | 0.925× |
| 2 | CLI | 271.9 s | 240.1 s | 31.8 s | 1.132× |
| 3 | plain | 233.4 s | 236.0 s | −2.6 s | 0.989× |
| 4 | CLI | 218.1 s | 227.7 s | −9.6 s | 0.958× |

Median elapsed time was **225.8 s plain against 232.8 s with the CLI**. The agent with the CLI finished first in one pair of four, and the median of the four differences is **6.1 s longer** with the CLI (**0.974×**). [`results.json`](run3/results.json) has every number.

| Median of four | Plain | With the CLI |
| --- | ---: | ---: |
| Tool calls before the first edit | 15.5 | 9 |
| Seconds to the first edit | 61.2 | 37.0 |
| Turns | 28 | 31.5 |
| Tool calls | 44 | 38 |
| Output tokens | 6,793 | 6,756 |
| Calls that used the CLI | 0 | 7.5 |

- **The line did what it was for.** All four sessions with the CLI opened `Melange_json.Primitives` in their first edit of both `Auth` files, and none failed a build on an unbound converter. In the first two runs no session of either arm had the open at its first edit, and all eight with the CLI failed that build. Here three of the four plain sessions failed it.
- **The CLI arm started sooner and looked up less, as before.** It reached its first edit sooner in all four pairs, by 2.4 to 34.1 s, and spent less time reading and searching in all four, by 0.6 to 24.2 s.
- **Then it wrote more.** It spent more time writing files in all four pairs, by 2.4 to 25.9 s. In pairs 1 and 4 much of the extra is test code of the agent's own, 80 lines against 44 and 173 against 135, which the task does not ask for and the hidden suites do not read. In pair 3 the plain agent read for 97 s, the longest of any session, and then wrote the feature in 93 s, the shortest of the run.
- **The model answered more slowly and less evenly.** Sessions produced 26.9 to 34.0 output tokens per second of model time, a median 31.7, against medians of 36.5 in the first run and 34.6 in the second. A tenth of that is about 20 s on this task.
- **Other work shared the machine**: this repository's builds and tests, and checks of the next change in a Resync worktree, all at low priority. Time inside tools was 4.2 to 6.3 s a session, as in the earlier runs.

The build error costs a failed build, a lookup and two edits, an estimated 10 to 15 s. It is gone from the CLI arm, and this run cannot show that in the times: the four plain sessions alone span 60 s.

## Fourth run: the code behind a name, and what a deriver generated

Every session of the first three runs went into the sources of two libraries, in both arms.

- **The JSON deriver.** The task fixes the JSON on both builds, and whether `[@deriving json]` writes it is in no interface. In each run a session made a median 5.5 to 6 calls into the deriver's sources without the CLI and 4 to 4.5 with it. Five of the 24 sessions instead printed the code the deriver had generated, with `ocamlc -dsource` on a tree Dune keeps in its build directory, and three of those first guessed a wrong path. [`./ocai expand FILE TYPE`](../tooling.md#agents-printed-the-generated-code-by-hand-and-guessed-its-path) now prints that code.
- **Dream.** Its interface does not say what a session call does without the middleware, or in which order `scope` applies its middlewares. In each run a session read implementation files of installed libraries a median 6 to 8 times without the CLI and 4 to 6 with it, nearly always a part of a file after a search for a definition. [`./ocai source NAME,... DIR`](../tooling.md#two-calls-for-every-definition-an-interface-leaves-out) now prints the definitions themselves.

The plan, written before the run: four more pairs on the same task and suites, from the commit that freezes both commands, alternating which arm runs first, reported whatever the outcome. The third run showed that four pairs cannot measure a change of this size in the times, so the measures are set here: whether the sessions with the CLI call the two commands at all, the calls into the deriver's sources and the reads of library sources in each arm, and the seconds spent reading and searching within each pair. The two commands cannot be told apart, and both were designed from traces of this same task.

## All runs together

The agent with the CLI finished first in 9 of the 12 pairs. The median of the twelve differences is **17.6 s** (1.082×), their mean 15.8 s and their standard deviation 23.3 s. With no real difference between the arms, a split of 9 to 3 or wider comes up about one time in seven, so this is suggestive and not settled.

The CLI differs between the runs. The pairs say that an agent with some version of it more often finished sooner than one without. They do not rank the versions: a spread of 23 s between pairs hides any change worth 10 s unless there are several dozen pairs, and each run has four.

## Where the time goes

Each session can be split by what the model was producing at each moment. [`activity.jq`](activity.jq) shares a message's time among its parts by their length and sorts tool calls by what they do, and [`pooled.jq`](pooled.jq) puts the runs together. A difference is plain minus CLI within a pair.

| Seconds per session | Plain, median | With the CLI, median | Pairs with less in the CLI arm | Median difference |
| --- | ---: | ---: | ---: | ---: |
| Whole session | 219.6 | 204.4 | 9 of 12 | 17.6 |
| To the first edit | 51.7 | 39.0 | 10 of 12 | 12.0 |
| Writing files | 109.7 | 105.0 | 6 of 12 | 0.2 |
| Reading and searching | 70.7 | 64.0 | 11 of 12 | 10.1 |
| Building and testing | 18.5 | 19.1 | 9 of 12 | 2.8 |
| Reasoning and replies | 12.4 | 12.9 | 6 of 12 | 0.3 |
| Inside tools | 5.6 | 5.8 | 5 of 12 | −0.4 |

- **About half of every session is the model writing the feature**: four new files and a dozen edits, 4,000 to 5,100 output tokens. No lookup tool shortens that.
- **Reading and searching is about 30%, and it is where the CLI helps.** It was shorter with the CLI in 11 of the 12 pairs, by a median 10.1 s, and the CLI arm reached its first edit sooner in 10.
- **Writing decides single pairs and favours neither arm.** After two runs the CLI arm seemed to write less: it had spent less time writing in six of eight pairs, by a median 8.5 s, and nothing in the traces said why. The third run went the other way in all four pairs. Over twelve pairs the median difference is 0.2 s.
- **What repeats is the reading: about 10 s a session**, near 1.05× on this task. The medians of the first two runs, 11.5 and 22.7 s, also held a difference in writing that the third run did not repeat.
- **The ceiling for lookup tooling here is about 1.4 to 1.5×.** An agent that needed no lookups at all would save the whole reading share: 59.8 s of 197.1 s in the first run, 76.7 s of 231.6 s in the second and 71.3 s of 225.8 s in the third.

A much larger gain on a task like this has to come from the writing share: less code to write, through a library or a generator that does more per call, or a model that writes faster. On the [invoice task](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up) two helper modules cut writing time by 28%.

### What the agents wrote

The writing share splits by the kind of file ([`written.jq`](written.jq)).

| Seconds per session | Plain, median | With the CLI, median | Pairs with less in the CLI arm | Median difference |
| --- | ---: | ---: | ---: | ---: |
| Interfaces | 29.4 | 31.7 | 2 of 12 | −1.9 |
| Implementations | 35.7 | 35.4 | 8 of 12 | 1.0 |
| Tests | 27.9 | 20.0 | 7 of 12 | 2.0 |
| Build files | 15.0 | 14.1 | 8 of 12 | 0.2 |

- **An eighth of every session went into typing out the request.** The request spells out `AuthSession.rei` in full and two signatures of `Server_builder`, documentation included. Copying them into files took 24.5 to 31.9 s in every one of the 24 sessions, a median 26.9 s or 12.5% of a session. An interface handed over as a file in the tree would cost an agent nothing, with or without the CLI.
- **Test code varies most.** A session added between 38 and 184 lines of tests of its own. At 12.5 to 38.9 s it has the widest range of the four kinds, and it is the largest part of the swing in writing time.
- **The arms declare the codecs differently.** In the native interface every plain session put `[@@deriving json]` on the two types. Eight of the twelve sessions with the CLI wrote the four signatures out instead, without documentation, which is about 2 s more of interface text. The lint then reports eight undocumented values where it reports four undocumented derived types for the others. No agent ran the lint.
- **The implementation is the floor.** About 35 s for the code itself and 14 to 15 s for the Dune files, in both arms.

## Reproduce

You need a clone of Resync that has the base commit, its toolchain (OCaml 5.5.2, Dune, Reason, Melange and Node, here loaded by sourcing a script), its `node_modules` for the `tilia` package, and this repository's own OCaml 5.3 switch. The defaults at the top of each script are the paths used here; override them with `RESYNC`, `RESYNC_ENV`, `RESYNC_NODE_MODULES` and `OCAI_SWITCH_BIN`.

```sh
bash experiments/resync-sessions/snapshot.sh /tmp/resync-snap HEAD
# Check the grader without a model: the reference passes, an unchanged tree fails.
TRIAL_CHECK=reference bash experiments/resync-sessions/trial.sh /tmp/resync-snap /tmp/resync-check plain
TRIAL_CHECK=nothing bash experiments/resync-sessions/trial.sh /tmp/resync-snap /tmp/resync-check ocai
# Grade a saved submission again.
TRIAL_CHECK=patch:$PWD/experiments/resync-sessions/run2/pair1/ocai/agent.patch \
  bash experiments/resync-sessions/trial.sh /tmp/resync-snap /tmp/resync-replay plain
# Four pairs with a model, then the statistics and the archive.
bash experiments/resync-sessions/pairs.sh /tmp/resync-snap /tmp/resync-run 1 4
bash experiments/resync-sessions/results.sh /tmp/resync-run
bash experiments/resync-sessions/archive.sh /tmp/resync-run run4
# The archived runs together.
jq -s -f experiments/resync-sessions/pooled.jq experiments/resync-sessions/run[1-9]*/results.json
```

`snapshot.sh` copies the task, the suites and the CLI from one commit of this repository, so every arm of a run gets the same inputs. `trial.sh` writes the request, the agent's events, a [phase summary](phases.jq), its patch and the grade next to the project copy. `TRIAL_CHECK=patch:FILE` grades a saved patch again. A pilot submission fails that check, because the suites test the second version of the interface.
