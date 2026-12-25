# Comparing two OCaml agent workflows

**Primary question:** How much faster can an agent go from the same prompt to a working OCaml project with the skills and CLI than with standard OCaml tooling alone?

## Project builds

For each target, freeze one prompt, a minimal starting snapshot, a time budget and a shared acceptance suite before either run. Give both arms the same model, SDKs, build caches, resources and permissions. Do not give the enhanced arm an existing implementation or a target-specific script that already solves the task. If one exists, either exclude it from both arms or supply it to both and describe what remains to implement.

Time each fresh session from prompt delivery through its final handoff, including skill loading, exploration, coding, building, testing and fixes. Exclude common environment provisioning and independent grading. Count a time as successful only if that submission passes the same blind checks. Track timeouts and failures for both arms. For passing pairs report both times, **speedup = baseline time / enhanced time**, and seconds saved. Repeat with randomized order and report median paired speedup alongside pass rates. A faster failed build is not a win. Tokens, tool calls and compiler latency help explain results; they do not determine the winner.

Use the controls and logging format below, substituting the project-specific snapshot and grader. The existing scripts only implement the smaller maintenance pilot, not a from-scratch project comparison.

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
