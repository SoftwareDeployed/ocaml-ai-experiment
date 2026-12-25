# Comparing two OCaml agent workflows

**Question:** Does adding the skill and CLI change correctness or effort on the same task? This is a protocol, not a result. It measures the pair together, not either component alone.

## Shared task

Give both agents this prompt verbatim:

> Make email keys in `User_service.register` and `User_service.find` ASCII case-insensitive. Preserve the original user values, including email spelling. When keys match, the first registration wins. Keep public signatures unchanged. Add regression tests and report the checks you ran. Edit only `example/lib/user_service.ml`, documentation comments in `example/lib/user_service.mli`, and `example/test/test_user_service.ml`. Update the existing case-sensitive expectations to the new contract, keeping all unrelated checks. Do not change build files.

The fixture includes `user.ml`, `user.mli`, `user_service.ml`, and `user_service.mli` under `example/lib/`. Both agents may read the full fixture and run ordinary file, shell, and Dune tools. Generated build output is not a source edit.

## Run a matched pair

1. Pin a clean revision and run `sh experiments/prepare.sh` at the root. It prints three identical source copies in a new temporary directory. Activate the same toolchain for each (set `PATH` before leaving an opam switch). Run `dune build @all && dune runtest` in `start/` as a control, leaving both trial copies cold. Use the same model and settings, permissions, network policy, cache state, and time and token limits.
2. Start fresh sessions with no shared history. Use the same prompt and instructions except for tool access:
   - **Baseline:** ordinary tools only. Disable skill discovery for `ocai`; do not read the skill or inspect or invoke `./ocai`.
   - **Enhanced:** same tools, plus load `skills/ocai/SKILL.md` and allow `./ocai`. Record actual use. Include skill context in token accounting.
3. Keep this protocol and all grading material out of both agents' context. The copies omit `experiments/` and Git history. Copies alone are not a sandbox: restrict each agent to its own copy and the toolchain, with no network or access to the operator checkout. Give neither arm hints or retries. Stop at handoff or the same preset limit, retaining incomplete patches. Repeat pairs with fresh sessions and alternate or randomize arm order.
4. Freeze each patch, including new files. Assign opaque IDs and conceal arm labels and transcripts from the evaluator. In fresh copies of the pinned snapshot, apply each patch and check edit scope, unchanged public signatures, regression coverage, and existing tests. Run `dune build @all && dune runtest` in each copy. Then, from the operator checkout, run `sh experiments/grade.sh /path/to/copy` for both. It compiles the submitted sources in a temporary directory; expect it to reject the unchanged fixture. Run untrusted submissions in a sandbox. Record verdicts before revealing labels. Do not feed grading results back into a trial.

## Trial log

One row per run; keep the arm key separate until grading is complete.

```text
pair | patch ID | revision | model/settings | environment | limits | order | arm | CLI calls | total tool calls | elapsed | input/output tokens | stop reason | scope/API | regression tests | build/tests | blind acceptance | notes
```

Measure elapsed time from task delivery to stop, excluding setup and grading. Count tool calls consistently across arms; mark unavailable metrics as unknown. Report pass counts over all attempts, including timeouts, and paired effort differences for pairs where both passed. Keep failures visible. Fewer calls or faster completion are hypotheses, not evidence of correctness; one task cannot establish general OCaml productivity gains.
