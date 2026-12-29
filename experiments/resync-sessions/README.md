# Sign-in sessions in Resync: one feature in a real project

The earlier comparisons used small projects written for the purpose. This one asks fresh agents to add a feature to [Resync](https://github.com/SoftwareDeployed/resync), a Reason and OCaml 5.5.2 monorepo of 409 sources that the CLI had never been run in. The feature is real: [`reference.patch`](reference.patch) is the implementation written for Resync, as it stood when the run was frozen. It has since become [Resync pull request #43](https://github.com/SoftwareDeployed/resync/pull/43).

**In [four pairs](#result) every submission passed, and the agent with the CLI finished first each time, by a median 11.5 s on a task of about 190 s (1.069×).** Two of the four margins were under 4 s, and four pairs are too few to rule out chance for an effect this small.

A [pilot pair](#pilot) on a first version of the task had gone the other way: 246 s without the CLI and 307 s with it, both correct. It led to [three changes](../tooling.md#a-feature-in-a-real-project-the-summary-named-no-convention-and-most-code-had-no-interface) in the CLI, and the four pairs are the planned check of those changes.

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

### Both runs together

The CLI arm finished first in all eight pairs. Eight results in one direction happen by chance one time in 128. The median of the eight differences is **18.8 s** (1.102×). The CLI differs between the runs, so this says that an agent with either version finished sooner than one without. It does not rank the versions.

## Where the time goes

Each session can be split by what the model was producing at each moment. [`activity.jq`](activity.jq) shares a message's time among its parts by their length and sorts tool calls by what they do.

| Median seconds per session | Run 1 plain | Run 1 CLI | Run 2 plain | Run 2 CLI |
| --- | ---: | ---: | ---: | ---: |
| Writing files | 98.9 | 93.4 | 115.3 | 102.8 |
| Reading and searching | 59.8 | 54.6 | 76.7 | 57.8 |
| Building and testing | 17.0 | 14.6 | 18.2 | 20.5 |
| Reasoning and replies | 11.9 | 11.7 | 11.9 | 13.1 |
| Inside tools | 5.9 | 5.7 | 5.8 | 5.4 |

- **About half of every session is the model writing the feature**: four new files and a dozen edits, 4,000 to 5,000 output tokens. No lookup tool shortens that.
- **Reading and searching is about 30%**, and it is the share the CLI works on. Across the eight pairs it was shorter with the CLI in seven, by a median 13.2 s.
- **Part of each margin is not explained.** The CLI arm also spent less time writing in six of the eight pairs, a median 8.5 s, and wrote about 5% fewer tokens into files. The arms made about the same number of edits (a median 13 plain, 12 with the CLI) and builds (5.5 and 5), and nothing in the traces says the CLI caused the difference.
- **The ceiling for lookup tooling here is about 1.4 to 1.5×.** An agent that needed no lookups at all would save the whole reading share: 59.8 s of 197.1 s in the first run, 76.7 s of 231.6 s in the second. The measured 1.07 to 1.11× is a small part of that.

A much larger gain on a task like this has to come from the writing share: less code to write, through a library or a generator that does more per call, or a model that writes faster. On the [invoice task](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up) two helper modules cut writing time by 28%.

## Third run: what the project's derivers need

The first two runs were read for what the agents looked up. Read for what they wrote and built, they show one build error in 14 of the 16 sessions: `Unbound value string_of_json`, in both `Auth` files, right after the agent put `[@deriving json]` on a record. Six of the eight plain sessions hit it and all eight with the CLI. Each agent then looked up how the project uses the deriver, added `open Melange_json.Primitives` to both files and built again.

The task says to follow the project's `[@deriving json]` conventions, and the generated summary named the preprocessor. Neither says that a file which derives has to open the primitives. [`brief` now does](../tooling.md#the-same-build-error-in-14-of-16-sessions): for Resync its summary gains the line `Derivers in use: json in 10 files, 9 of which open Melange_json.Primitives; jsConverter in 1 file. A file that derives usually needs the same open.`

The plan, written before the run: four more pairs on the same task and suites, from the commit that freezes that change, alternating which arm runs first, reported whatever the outcome. Besides the times, the run counts the sessions of each arm in which a build fails on an unbound converter. The CLI of this run also has the `show` changes made after the second run, so the two cannot be told apart, and the change was designed from traces of this same task.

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
bash experiments/resync-sessions/archive.sh /tmp/resync-run run3
```

`snapshot.sh` copies the task, the suites and the CLI from one commit of this repository, so every arm of a run gets the same inputs. `trial.sh` writes the request, the agent's events, a [phase summary](phases.jq), its patch and the grade next to the project copy. `TRIAL_CHECK=patch:FILE` grades a saved patch again. A pilot submission fails that check, because the suites test the second version of the interface.
