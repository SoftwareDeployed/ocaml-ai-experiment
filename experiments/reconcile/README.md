# Prompt-to-working-build benchmark: invoice reconciliation

Two fresh agents get the [same task](prompt.md): turn two CSV exports into an auditable allocation report. Each starts with the same [Dune project](starter), including readers, integer-cent money helpers and an empty entry point. Neither gets allocation logic, example solutions, a build cache or the [grader](grade.py). The only treatment is the usage skill and local CLI installed by `./ocai bootstrap`, plus the instruction to use them. This measures **adding a working CLI to an existing project**, not building a whole product from scratch.

## Run

Use a clean checkout, 64-bit OCaml 5.3, Dune 3.12+, Python 3.10+ and a POSIX host. Run in a disposable environment without personal data or unrelated credentials. **This runs agent commands and generated native executables.** Temporary directories separate the inputs but aren't a security sandbox. Restrict filesystem and network access externally; only the agent's model connection should be necessary.

From the repository root:

```sh
# No model calls: includes a submission that prints only the example.
python3 -B experiments/reconcile/test_benchmark.py -v

# Real runs: supply a provider/model already configured in Pi.
python3 -B experiments/reconcile/run.py --out /tmp/reconcile-run \
  --pairs 4 --timeout 240 --seed 42 --pi openai-codex/gpt-6.3-astra
```

Choose a **new** output directory outside the starting project. This command makes eight independent model sessions; the default is one pair. Each receives the same time allowance. The seed picks the first arm, then the order alternates to balance run order. Pi uses fresh sessions, medium reasoning, no workspace instructions, extension or skill discovery, and the same read, shell and directory tools. Only the enhanced project has a local skill; the runner checks the Pi events for a successful skill read, `./ocai map` and `./ocai show`. These are usage checks, not enforcement against an adversarial agent.

Alternatively use `-- /absolute/path/to/agent [arguments...]` in place of `--pi ...`. The runner sends the task via stdin, sets the working directory to the disposable project and expects just the complete `main.ml` on stdout (raw or a single OCaml fence). Use a fresh agent with the same model, permissions and settings on every invocation. For this adapter the operator must audit tool use separately. Do not put secrets on the command line.

## What counts

1. Provisioning, bootstrap and the task-independent environment are outside the timer. Each project starts cold with the [Dune build cache disabled](https://dune.readthedocs.io/en/stable/reference/caches.html). Agents run sequentially so they don't compete for a local build slot.
2. The [monotonic clock](https://docs.python.org/3/library/time.html#time.monotonic) starts immediately before starting the agent with the prompt. It includes CLI startup, inference, reading the skill, inspection, checks, source handoff, a **fresh** `dune build main.exe` and an exact run of the public example. Both arms get one submission. An agent that changes starting files, times out, fails to build or fails the sample is not a successful completion.
3. After the pair, independently rebuild both eligible submissions with the original starter, using opaque IDs. The grader gets only an executable. It compares exact stdout for 48 reports: the example, seven boundary cases and 40 deterministic mixed batches. They exercise duplicate IDs, partial payments, invalid references, cross-currency and customer mismatches, ordering, large amounts and empty files. This grading time is excluded. There is no credit for passing the example alone.
4. `results.json` records order, source hashes, environment, handoff and elapsed seconds, each result and paired statistics. The runner keeps submissions as opaque `.ml` files, not model transcripts. `saved_s = plain − ocai`; `speedup = plain / ocai`. Only pairs where **both** pass get a ratio. Below 1 means the tools were slower. The median is over paired ratios, not a ratio of medians. The command exits nonzero if any pair is incomplete. Keep those failures in the report.

To examine a saved implementation without the agent, review its source, then from the repository root:

```sh
work=$(mktemp -d)
cp -R experiments/reconcile/starter "$work/app"
cp /tmp/reconcile-run/ID.ml "$work/app/main.ml"  # substitute the ID in results.json
(cd "$work/app" && dune build main.exe)
python3 -B experiments/reconcile/grade.py "$work/app/_build/default/main.exe"
```

Freeze the runner, prompt, tool version, starter and grader before timing. Model latency, provider caching and machine load can still vary. Report pass counts alongside timing; do not infer a general speedup from one task.
