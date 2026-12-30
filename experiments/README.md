# Comparing two OCaml agent workflows

**Primary question:** How much faster can an agent go from the same prompt to a working OCaml project with the skills and CLI than with standard OCaml tooling alone?

## Project builds

For each target, freeze one prompt, a minimal starting snapshot, a time budget and a shared acceptance suite before either run. Give both arms the same model, SDKs, build caches, resources and permissions. Do not give the enhanced arm an existing implementation or a target-specific script that already solves the task. If one exists, either exclude it from both arms or supply it to both and describe what remains to implement.

Time each fresh session from prompt delivery through its final handoff, including skill loading, exploration, coding, building, testing and fixes. Exclude common environment provisioning and independent grading. Count a time as successful only if that submission passes the same blind checks. Track timeouts and failures for both arms. For passing pairs report both times, **speedup = baseline time / enhanced time**, and seconds saved. Repeat with randomized order and report median paired speedup alongside pass rates. A faster failed build is not a win. Tokens, tool calls and compiler latency help explain results; they do not determine the winner.

## Run an automated comparison

The [invoice reconciliation benchmark](reconcile/README.md) launches fresh agents on the same CSV workflow, times them through a compiled executable and a public example, and grades their solutions independently. The [starter](reconcile/starter) provides the file readers, not a solution. Run the offline harness tests or supply a model to run paired trials:

```sh
./ocai demo reconcile
./ocai benchmark replay experiments/reconcile/sheet
./ocai benchmark run --out /tmp/reconcile-run --pairs 4 --seed 42 --pi openai-codex/gpt-6.3-astra
```

In the [latest four pairs](reconcile/README.md#summary-delivered-up-front) eight fresh Pi subagents passed all 48 reports each, and the tooling was faster in three pairs: a median 5.95 seconds shorter (1.295×). That run put a generated project summary in the enhanced request and started both arms from a documented starter. The [run before it](reconcile/README.md#starting-from-one-call) was a median 2.76 seconds faster with one `./ocai brief` call. The [four earliest runs](reconcile/README.md#measured-results) are separate. There the tooling took a median 1.3–3.4 seconds longer, and only the last of them recorded session fingerprints. The [demo](reconcile/README.md#try-both-implementations) compares the original [plain](reconcile/pilot/9ef0a13bd3bc.ml) and [enhanced](reconcile/pilot/d9d2194fd43f.ml) implementations from pair 2.

Use a disposable environment for generated executables. See the [protocol and adapter contract](reconcile/README.md) for limits, another agent CLI, and replay. The older `prepare.sh` and `grade.sh` below remain specific to the registration fixture.

## A feature in a real project

[Sign-in sessions in Resync](resync-sessions/README.md) is the first comparison outside a project written for the purpose: a Reason and OCaml 5.5.2 monorepo of 409 sources, a feature that touches both compilation targets, and hidden suites that run natively and in Node. Over four runs of four pairs, each after a change to the tooling, all 32 submissions passed. The tooling arm finished first in 10 of the 16 pairs, by a median 10.3 seconds on a task of about 215 seconds (1.049×), which is not distinguishable from chance. It was ahead in all eight pairs of the first two runs, by medians of 11.5 seconds (1.069×) and 22.7 seconds (1.112×), and in two of the eight after them, where the medians were 6.1 seconds (0.974×) and 14.9 seconds (0.932×) slower. Each change did what it was aimed at: fewer calls before the first edit, a build error gone from every session, searches of library sources replaced by one command. What repeats in the times is smaller: less reading and searching in 14 pairs of 16, by a median 6.2 seconds. How long a session takes is decided by how much code the agent chooses to write, which moved single pairs by up to 39 seconds, and by how fast the model answers. About half of each session is the model writing the feature, which lookup tooling cannot shorten, so the ceiling for this kind of tooling on this task is about 1.4 to 1.5×. A pilot pair on an earlier version of the task, before the changes it prompted, had been 61 seconds slower with the tooling.

[Output tokens](output-tokens/README.md) counts where the tokens of those sessions went and plans how to write fewer. Code is a third of what an agent writes, and 31% is the packaging of tool calls. Measured runs then compared setups, most of them on the Resync task, one on the invoice task and one on the maintenance task. Starting with the task's interfaces already in the tree saves 25% of the output tokens and 24% of the time. A generated section that asks the agent to write less saves 7.5% of the tokens, which six blocks do not establish, and makes its tests check more. One call for all the changes of a step, `./ocai put`, saves a further 8% of the tokens and 17% of the time, which eight blocks leave just short of established, and makes 44% fewer calls. A second model wrote 20% fewer tokens with the section and the interfaces. Asked for the new module in OCaml syntax instead of Reason, agents left a module 10% smaller; the saving in what they sent is not established, and none was seen in a session. On the invoice task the section saved 15% of the output tokens and 23% of the time, both established, and on the maintenance task 9% of the tokens, established; `./ocai put` saved calls there, and a saving of tokens is not established. A test kit of 20 lines in the starting tree of the Resync task took a fifth off the test code the agents sent and 8% off a session's tokens, both established. With the second model `./ocai put` was used and saved nothing that four blocks can see, and no more when a pi extension offered it as a tool of the harness. The check of that extension, with which the harness formats and builds after the writes of a message, saved the first model 9.4% of a session's tokens and 15% of the time over two runs, the second of which confirmed the first. The control arm wrote 8% fewer tokens than the same arm had a day earlier with the same request, so only arms of one run are compared.

## Direct-edit reruns without Neovim

[Eight additional fresh agents](direct-edits/README.md) edited and built the registration and WebAssembly projects directly. All eight passed. In two pairs per task the tooling took a median 4.25 seconds longer for registration and 0.27 seconds longer for WebAssembly. Both WebAssembly pairs now have two completed builds. The old pilots below used different submission protocols; don't pool their timings.

## WebAssembly pilot: time through a compiled app

Two pairs of fresh agents built the browser behavior from the same prompt. **The only pair with two completed builds took 20.775 seconds longer with the skill and CLI (0.76×).** The second baseline submitted working source but did not compile it within the trial. It does not count as a timed build.

| Pair | Plain OCaml | Skill + ocai | Chromium checks, plain / enhanced |
| --- | ---: | ---: | ---: |
| 1 | 67.193 s (10 calls) | 87.968 s (11 calls) | 389/389 · 389/389 |
| 2 | Incomplete (11 calls) | 76.518 s (10 calls) | 389/389 after grading build · 389/389 |

**Prompt** (shared by both arms):

```text
Create a working OCaml WebAssembly transit comparison app. Implement all browser behavior in a single board.ml, using the supplied transit library for stations and routing. A static HTML shell is provided at evaluation: two empty <select> elements #from and #to, a <button id="swap">Swap</button>, an unchecked <input id="step" type="checkbox">, and two <output> elements #route and #delta. Its deferred script is board.js. Populate each select with station names exactly in library order. Default to Harbor → Summit, fastest. On initial load and every change to either select or checkbox, and every swap click, update both outputs synchronously. Swap reverses endpoints, preserving step-free mode. #route must be the selected-mode itinerary as exact station names separated by " > ", then " | N min" (example: Harbor > Market > Central > Stadium > Summit | 12 min). #delta always shows the extra time for step-free relative to fastest as "+D min", regardless of mode. Use the library’s path if tied. Same station: one name, 0 min and +0 min. Handle repeated edits and swaps. No other page changes, handcoded routes, added files, embedded JavaScript, or network calls. Compile to WebAssembly before submitting.
```

**Setup.** Each cold copy contained only `dune-project`, `demos/core/dune` and the Network, Router and Trip sources and interfaces from [b1ed213](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/b1ed213/demos/core). No browser implementation, Git history, tests or grading files. Only the enhanced copy got `./ocai bootstrap` and instructions to use the installed skill, `map` and `show`. Both arms received the same [bytecode-to-Wasm](https://ocsigen.org/js_of_ocaml/latest/manual/wasm_overview) build recipe and returned one OCaml code block. This measures implementing and building the browser app on a shared library, not creating the library or provisioning a toolchain.

- GPT-6.3 Astra, OCaml 5.3.0, Dune 3.25.0, js_of_ocaml and wasm_of_ocaml 6.5.0 without PPX, Binaryen 134. Parallel starts, randomized directory assignment, shared Dune cache disabled, 14 calls and 240 s per agent. No network. Elapsed time is prompt delivery to source handoff, including any build attempts, not the later agent completion notification. Calls exclude that notification.
- The operator rebuilt each submission in a fresh copy with `dune build --root . demos/core/transit.cma`, `ocamlfind ocamlc` with `js_of_ocaml`, then `wasm_of_ocaml --effects=cps`. Three agents produced both a loader and Wasm asset during the trial. All three matched the independent rebuilds byte for byte. The editor blocked the second baseline's stdin compilation; its 78.990 s handoff was source only. The grader compiled it without edits.
- The same browser checks ran against all four builds. They verified option order, endpoints, mode, exact itinerary, duration and extra time after each action, covering all 128 station/mode combinations and 130 swaps. The grader computed minimum times independently and used the pinned router to resolve ties. Forcing the delta to zero made the grader fail.
- Both enhanced agents queried a nonexistent `Transit` module before looking up the actual interfaces. The skill now explains how to avoid that error. The change is unmeasured. Editor restrictions affected both arms, isolation was by instruction and the operator knew the labels. One complete pair cannot establish a speedup.

## Switchyard pilot: build a command from the same prompt

We gave two fresh agents identical copies of `dune-project` and `demos/core/` from [076de88](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/076de88), with no CLI application, Git history or grading material. Only the enhanced copy got `./ocai bootstrap`. Both agents had the same task:

> In the supplied OCaml project implement a new runnable connection-board command as one OCaml source file (no external packages). Reuse the supplied public OCaml interfaces and route logic. The command reads lines from stdin up to EOF. Each line contains two exact station names separated by whitespace; accept tabs, leading/trailing spaces and multiple separators. For a valid pair print ONE line in this format: <fastest minutes>|<step-free minutes>|<step-free station names in travel order, including the origin, separated by '>'>. Example: Harbor Summit prints 12|14|Harbor>Museum>Library>Stadium>Summit. Identical endpoints give two zeros and the one name. Unknown stations or a wrong number of names including an empty line print ERROR. Continue processing after errors. No other output. Include a small separate smoke-test transcript as data in the response.

| Prompt to source handoff | Plain Dune | Usage skill + ocai |
| --- | ---: | ---: |
| Elapsed | 53.264 s | 57.101 s |
| Top-level tool calls | 8 | 7 |
| Independent acceptance | 137/137 | 137/137 |

**No speedup in this pair:** 0.93×, or 3.837 seconds longer with the tools. The enhanced agent used `map` and `show` for Network, Planner, Router and Trip. Both tried a nonexistent standard-library call before fixing their programs. After grading, we added a [version-specific lookup example](../consumer/SKILL.md) to the skill. That change has not been timed.

- GPT-6.3 Astra, OCaml 5.3.0, Dune 3.25.0, cold copies, shared Dune cache disabled, parallel starts, 240 seconds and 14 calls per agent. Both were told to stay within the project, avoid the network, build the library, test in memory and return source plus a smoke transcript. Calls count a batch as one and exclude the completion message.
- The operator compiled each returned program with `ocamlc` against a clean copy of the same library, outside the timer. The same independent grader checked all 64 ordered pairs with two whitespace formats, eight bad inputs and recovery on a final line without a newline. It computed minimum times from the graph and checked every step-free edge, allowing ties.
- Two earlier attempts with structured submissions produced passing plain programs (43.0 s and 45.3 s) but no enhanced submission. Those sessions were cancelled after the budget without a recorded tool call. Neither pair contributes a speed ratio. For the completed pair, both agents started one directory above the project and returned source in chat.
- This was an exploratory single-command task, not a timed build of the four apps. Access restrictions were by instruction, and the operator knew the labels. One complete pair cannot establish a general productivity effect.

## Maintenance pilot: shared task

Give both agents this prompt verbatim:

> Make email keys in `User_service.register` and `User_service.find` ASCII case-insensitive. Preserve the original user values, including email spelling. When keys match, the first registration wins. Keep public signatures unchanged. Add regression tests and report the checks you ran. Edit only `example/lib/user_service.ml`, documentation comments in `example/lib/user_service.mli`, and `example/test/test_user_service.ml`. Update the existing case-sensitive expectations to the new contract, keeping all unrelated checks. Do not change build files.

The fixture includes `user.ml`, `user.mli`, `user_service.ml`, and `user_service.mli` under `example/lib/`. Both agents may read the full fixture and run ordinary file, shell, and Dune tools. Generated build output is not a source edit.

## Run a matched pair

1. Pin a clean revision and run `sh experiments/prepare.sh` at the root. It prints the paths to three copies of the same application in a new temporary directory. Only `enhanced/` gets `./ocai bootstrap` during setup; `start/` and `baseline/` have no CLI, scripts or skills. Activate the same toolchain for each (set `PATH` before leaving an opam switch). Run `dune build @all && dune runtest` in `start/` as a control, leaving both trial copies cold. Use the same model and settings, permissions, network policy, cache state, and time and token limits.
2. Start fresh sessions with no shared history. Use the same prompt and instructions except for tool access:
   - **Baseline:** ordinary tools only. Disable any external `ocai` skill discovery or commands.
   - **Enhanced:** same tools, plus load `.agents/skills/ocai/SKILL.md` and allow `./ocai`. Record actual use. Include skill context in token accounting.
3. Keep this protocol and all grading material out of both agents' context. The copies omit `experiments/` and Git history. Copies alone are not a sandbox: restrict each agent to its own copy and the toolchain, with no network or access to the operator checkout. Give neither arm hints or retries. Stop at handoff or the same preset limit, retaining incomplete patches. Repeat pairs with fresh sessions and alternate or randomize arm order.
4. Freeze each patch against its own pre-trial copy, including new files but excluding generated `_build/` output. The preinstalled CLI and skill are not part of the patch. Assign opaque IDs and conceal arm labels and transcripts from the evaluator. In fresh copies of the pinned snapshot, apply each patch and check edit scope, unchanged public signatures, regression coverage, and existing tests. Run `dune build @all && dune runtest` in each copy. Then, from the operator checkout, run `sh experiments/grade.sh /path/to/copy` for both. It compiles the submitted sources in a temporary directory; expect it to reject the unchanged fixture. Run untrusted submissions in a sandbox. Record verdicts before revealing labels. Do not feed grading results back into a trial.

## Trial log

One row per run; keep the arm key separate until grading is complete.

```text
pair | patch ID | revision | model/settings | environment | limits | order | arm | CLI calls | total tool calls | elapsed | input/output tokens | stop reason | scope/API | regression tests | build/tests | blind acceptance | notes
```

Measure elapsed time from task delivery to stop, excluding setup and grading. Count tool calls consistently across arms; mark unavailable metrics as unknown. Report pass counts over all attempts, including timeouts, and paired effort differences for pairs where both passed. Keep failures visible. Fewer calls or faster completion are hypotheses, not evidence of correctness; one task cannot establish general OCaml productivity gains.
