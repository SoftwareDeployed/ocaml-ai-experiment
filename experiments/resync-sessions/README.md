# Sign-in sessions in Resync: one feature in a real project

The earlier comparisons used small projects written for the purpose. This one asks fresh agents to add a feature to [Resync](https://github.com/SoftwareDeployed/resync), a Reason and OCaml 5.5.2 monorepo of 409 sources that the CLI had never been run in. The feature is real: [`reference.patch`](reference.patch) is the implementation written for Resync.

A [pilot pair](#pilot) on a first version of the task found no speedup: 246 s without the CLI and 307 s with it, both correct. It led to [three changes](../tooling.md#a-feature-in-a-real-project-the-summary-named-no-convention-and-most-code-had-no-interface) in the CLI. The [planned check](#planned-check) of those changes is four pairs on the second version of the task.

## Task

[`task.md`](task.md) asks for three things.

1. JSON codecs for `Auth.user` and `Auth.auth_state` in both builds of the module, the one Melange compiles for the browser and the native one, following the project's `[@deriving json]` convention and writing the same JSON on both.
2. `Server_builder.with_dream_middleware` and `Server_builder.handler`.
3. A new Dream library with one module, `AuthSession`: cookie sessions holding one `Auth.user`, routes for sign-in, sign-out and the current state, guards, and three stores.

The request gives every signature and the behavior in words. It names the package, but not the files, the Dune setup or how the project derives JSON.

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

## Planned check

Four pairs on the task above, from the commit that froze the CLI changes, this task and these suites. The result is reported whatever it is. A pair counts toward the comparison only if both submissions pass.

## Reproduce

You need a clone of Resync that has the base commit, its toolchain (OCaml 5.5.2, Dune, Reason, Melange and Node, here loaded by sourcing a script), its `node_modules` for the `tilia` package, and this repository's own OCaml 5.3 switch. The defaults at the top of each script are the paths used here; override them with `RESYNC`, `RESYNC_ENV`, `RESYNC_NODE_MODULES` and `OCAI_SWITCH_BIN`.

```sh
bash experiments/resync-sessions/snapshot.sh /tmp/resync-snap HEAD
# Check the grader without a model: the reference passes, an unchanged tree fails.
TRIAL_CHECK=reference bash experiments/resync-sessions/trial.sh /tmp/resync-snap /tmp/resync-check plain
TRIAL_CHECK=nothing bash experiments/resync-sessions/trial.sh /tmp/resync-snap /tmp/resync-check ocai
# Four pairs with a model.
bash experiments/resync-sessions/pairs.sh /tmp/resync-snap /tmp/resync-run 1 4
```

`snapshot.sh` copies the task, the suites and the CLI from one commit of this repository, so every arm of a run gets the same inputs. `trial.sh` writes the request, the agent's events, a [phase summary](phases.jq), its patch and the grade next to the project copy. `TRIAL_CHECK=patch:FILE` grades a saved patch again.
