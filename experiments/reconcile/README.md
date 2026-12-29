# Prompt-to-working-build benchmark: invoice reconciliation

Two fresh agents get the [same task](prompt.md): turn two CSV exports into an auditable allocation report. Each starts with the same [Dune project](starter), including readers, integer-cent money helpers and an empty entry point. Runs since the interface standard start from a [documented copy](documented) whose modules differ only in comments and one marker. Neither gets allocation logic, example solutions, a build cache or the [grader](grade.ml). The only treatment is the usage skill and local CLI installed by `./ocai bootstrap`, plus the instruction to use them. This measures **adding a working CLI to an existing project**, not building a whole product from scratch.

## Try both implementations

From the repository root with 64-bit OCaml 5.3 and Dune 3.12+, no agent or model required:

```sh
./ocai demo reconcile                                  # bundled sample, both programs
./ocai demo reconcile both invoices.csv payments.csv    # compare your exports
./ocai demo reconcile plain invoices.csv payments.csv   # grouped list implementation
./ocai demo reconcile ocai invoices.csv payments.csv    # queue implementation
```

The [invoices](sample/invoices.csv) and [payments](sample/payments.csv) illustrate the [input contract](prompt.md): header row, unquoted fields, unique invoice numbers, ISO dates, and positive amounts with exactly two decimals. These are benchmark programs, not validators for arbitrary bank formats. Use matching exports only. Both read local files and write a CSV report to stdout.

For the sample, T1's 30.00 pays the earlier invoice A in full (20.50) and applies 9.50 to B. T2 references A specifically, so its 1.00 remains unapplied even though B still has 35.50 outstanding.

```csv
kind,transaction,invoice,currency,amount
APPLY,T1,A,USD,20.50
APPLY,T1,B,USD,9.50
UNAPPLIED,T2,,USD,1.00
OPEN,,B,USD,35.50
```

[Dune builds](dune) the two archived submissions from the original run’s pair 2 against the same readers. In `both` mode the launcher emits a single report only if both exit successfully and agree byte for byte. Agreement alone is not a correctness test; the [independent grader](grade.ml) checks each submission separately. Running the finished apps is not a measurement of agent speed.

## Measured results

**In the latest run the tooling arm was faster in three of four pairs, by a median 5.95 s (1.295×). In the run before it the tooling was faster in all four, by a median 2.76 s (1.128×). In the four runs before that it took a median 1.3–3.4 s longer.** All 48 submissions passed 48 reports each. The runs used the same task, acceptance cases, model, toolchain, seed, order and 240-second limit. The last two runs changed the tooling and the enhanced arm's instructions and used the OCaml port of the runner and grader. The latest also starts both arms from a documented copy of the starter. Times include compiling and running the public example. Speedup is the median of plain time divided by enhanced time within each pair; below 1 means the tools took longer.

### Summary delivered up front

Three probes showed that the task's helper modules [pay only when the agent need not look them up](../tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up). The [revised tooling](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/d480f885e62494732aedf90328f5e8ec912babbe) adds `./ocai sync`, which writes the `brief` into the project's `AGENTS.md`, and `./ocai lint`, which checks that interfaces document every value and how it fails. Both arms now start from a [documented copy](documented) of the starter that passes the lint. Its modules differ from the original only in comments and one marker. The runner puts the generated `AGENTS.md` in the enhanced request, standing in for a harness that loads it, and requires no lookup. The task, acceptance cases, model, seed and limit are unchanged, and the plain request is byte-identical to the earlier runs.

| Pair | First | Plain | Summary up front | Time saved with ocai | Calls, plain / ocai |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | [25.351 s](sheet/594b3cf5e6dc.ml) | [29.237 s](sheet/0950530ec7eb.ml) | -3.886 s | 7 / 1 |
| 2 | ocai | [26.986 s](sheet/ec96925e4ca7.ml) | [21.827 s](sheet/928b8a2c6c03.ml) | 5.159 s | 7 / 0 |
| 3 | plain | [27.231 s](sheet/8b87f609577d.ml) | [20.125 s](sheet/9e37717e6464.ml) | 7.106 s | 7 / 0 |
| 4 | ocai | [25.788 s](sheet/a9fa1dc52fc5.ml) | [19.054 s](sheet/cd6129af4210.ml) | 6.734 s | 7 / 0 |

[Raw results](sheet/results.json) · [Instructions given to the enhanced arm](sheet/instructions.md) · [All eight programs](sheet)

Median elapsed time was **26.39 s plain vs 20.98 s with ocai**. The median of the four differences was **5.95 s shorter** with ocai (**1.295×**). In three pairs the enhanced agent made no call and finished 5.2–7.1 s sooner. In pair 1 it ran `./ocai show` once anyway and finished 3.9 s later than plain, so the summary does not always stop a lookup. All eight sessions had distinct fingerprints and the same system instructions.

The limits of the run below apply here too: one small task, four pairs, and a change designed from traces of this task. Two things also differ from every earlier run: both arms start from the documented starter, and the enhanced request is about 2.7 KB longer. Do not compare absolute times across runs. The plain arm was slower here than in the previous run (26.39 s against 24.42 s), which may come from the longer interfaces or from the day's model latency; this run cannot tell.

### Starting from one call

[Timestamped traces](../tooling.md#invoice-reconciliation-discovery-took-extra-model-turns) showed that the earlier gap was extra model turns, not tool run time. The [revised tooling](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/f8f60abe10f71b53485695d6248182ddb054c94d) adds `./ocai brief`, which prints the source list, Dune files and interfaces in one call. In that run the enhanced request named that command instead of asking the agent to read the skill first. The task, starter, acceptance cases, model, seed and limit are unchanged, and the plain request is byte-identical to the earlier runs.

| Pair | First | Plain | CLI with `brief` | Time saved with ocai | Calls, plain / ocai |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | [24.889 s](brief/eb5da9c2a801.ml) | [22.522 s](brief/ae10200da7a0.ml) | 2.367 s | 7 / 1 |
| 2 | ocai | [23.561 s](brief/672bf77bb306.ml) | [21.931 s](brief/e9f8a6bd9668.ml) | 1.630 s | 7 / 1 |
| 3 | plain | [23.943 s](brief/b89ef89f2985.ml) | [20.796 s](brief/66a4d7bbe3cf.ml) | 3.147 s | 7 / 1 |
| 4 | ocai | [25.081 s](brief/61e7b0ffcaec.ml) | [20.428 s](brief/8c565d170b03.ml) | 4.653 s | 7 / 1 |

[Raw results](brief/results.json) · [All eight programs](brief)

Median elapsed time was **24.42 s plain vs 21.36 s with ocai**. The median of the four differences was **2.76 s shorter** with ocai (**1.128×**), and ocai was faster in every pair. The enhanced agent made one call before writing the program; the plain agent made seven. All eight sessions had distinct fingerprints and the same system instructions.

Read this as a fix confirmed on the task it was diagnosed on, not a general result. The change was designed from traces of this same task, and the run has four pairs. About 15 s of each attempt is the model writing the program, which the tooling does not touch, so the possible gain here is a few seconds. The enhanced arm's instructions also changed, so the runs below stay separate.

### Verified fresh sessions

With the [audited runner](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/cbafa3caea6d5db240f37cc61c43cce7fae39778/experiments/reconcile), all eight Pi processes had distinct session fingerprints, the same system instructions except for the working directory, and one expected request apiece. The agent-facing tools were identical to the previous two runs. The [session checks](#clean-child-sessions) run before the build and count toward elapsed time for both arms.

| Pair | First | Plain | Skill + ocai | Extra time with ocai | Calls, plain / ocai |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | [24.995 s](audited/02741330638a.ml) | [27.279 s](audited/23dacb016201.ml) | 2.284 s | 7 / 7 |
| 2 | ocai | [23.900 s](audited/55ae13b595e9.ml) | [28.318 s](audited/ad5b3095813c.ml) | 4.418 s | 7 / 6 |
| 3 | plain | [23.917 s](audited/99430e3316ca.ml) | [27.465 s](audited/b07e8954f5f8.ml) | 3.548 s | 7 / 7 |
| 4 | ocai | [23.670 s](audited/1307e97613e8.ml) | [26.609 s](audited/dd12945e553a.ml) | 2.939 s | 7 / 6 |

[Raw results](audited/results.json) · [All eight programs](audited)

Median elapsed time was **23.91 s plain vs 27.37 s with ocai**. The median of the four differences was **3.24 s longer** with ocai (**0.880×**), not the difference between the two medians. Plain was faster before compilation in every pair.

### No-editor repeat before adding session checks

We first repeated the [batched run](#after-batching-interface-lookups) from the same commit with Neovim and Pi IDE variables removed. The existing runner already used fresh Pi processes with extensions disabled. It did not keep session fingerprints. This is a repeat, **not** a controlled measurement of Neovim overhead.

| Pair | First | Plain | Skill + ocai | Extra time with ocai | Calls, plain / ocai |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | [24.831 s](no-ide/22d53e5f682f.ml) | [27.597 s](no-ide/23efbb549b76.ml) | 2.766 s | 7 / 3 |
| 2 | ocai | [23.739 s](no-ide/c3f06074d462.ml) | [23.007 s](no-ide/e3ca143bbf8f.ml) | -0.732 s | 7 / 2 |
| 3 | plain | [24.160 s](no-ide/d26e265a30c2.ml) | [25.368 s](no-ide/c54c1e0be27e.ml) | 1.208 s | 7 / 5 |
| 4 | ocai | [23.109 s](no-ide/594327026332.ml) | [24.545 s](no-ide/d2a49c7bf944.ml) | 1.436 s | 7 / 3 |

[Raw results](no-ide/results.json) · [All eight programs](no-ide)

The tools were faster in pair 2 but took a median **1.32 s longer** across the four pairs (**0.947×**). Both no-editor runs are reported separately; neither agent edited files in this task.

### After batching interface lookups

The [revised tooling](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/0586c311f600db7a5b16d55fce33f56714eee7e6) supports multiple queries per call, avoids a cold native link and uses a shorter skill. The enhanced agents made **18 calls versus 28** for plain OCaml. They took a median **3.34 s longer** per pair (**0.883×**). The required workflow was unchanged: read the skill and use both `map` and `show`. The runner checks those operations, not whether agents combined queries.

| Pair | First | Plain | Skill + ocai | Extra time with ocai | Calls, plain / ocai |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | [24.069 s](batched/1c0a4d9f4633.ml) | [29.608 s](batched/3825e23ca268.ml) | 5.539 s | 7 / 3 |
| 2 | ocai | [23.282 s](batched/5440f0651969.ml) | [24.430 s](batched/18be3244374c.ml) | 1.148 s | 7 / 3 |
| 3 | plain | [25.933 s](batched/d0ef3d67b144.ml) | [25.936 s](batched/5e5a1d2e4546.ml) | 0.003 s | 7 / 6 |
| 4 | ocai | [24.165 s](batched/55eb5b79588c.ml) | [31.389 s](batched/aefb3bf6f61c.ml) | 7.224 s | 7 / 6 |

[Raw results](batched/results.json) · [All eight programs](batched)

Compilation and the example took 0.277–0.315 s after source handoff. The gap was already present at handoff. [Cold lookups got faster](../tooling.md#batching-the-lookups), but four pairs per version cannot distinguish a small overall change from normal timing variation.

### Original tooling

The enhanced agents made 23 calls versus 28 for plain OCaml. Requiring the skill, `map` and `show` took a median **3.35 s longer** per pair (**0.876×**).

| Pair | First | Plain | Skill + ocai | Extra time with ocai | Calls, plain / ocai |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | plain | [23.113 s](pilot/47759ae0c968.ml) | [27.304 s](pilot/7e8bd5fa02d2.ml) | 4.191 s | 7 / 6 |
| 2 | ocai | [23.709 s](pilot/9ef0a13bd3bc.ml) | [26.211 s](pilot/d9d2194fd43f.ml) | 2.502 s | 7 / 6 |
| 3 | plain | [23.521 s](pilot/6eaea7e23227.ml) | [27.952 s](pilot/847ce615854b.ml) | 4.431 s | 7 / 6 |
| 4 | ocai | [23.608 s](pilot/b4225b28962c.ml) | [26.072 s](pilot/b86ad403f64a.ml) | 2.464 s | 7 / 5 |

[Raw results](pilot/results.json) · [Plain implementation](pilot/9ef0a13bd3bc.ml) · [With ocai](pilot/d9d2194fd43f.ml) · [Frozen benchmark](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/b9f38944ef58b1d3c1877c73e44a1f35354eb71f/experiments/reconcile)

Each time links to the corresponding OCaml program. For example, in pair 2 the plain version sorts lists within each account; the enhanced version sorts once and fills account queues. The runner copies only `starter/`, never the saved implementations.

We ran the command below on Linux x86-64 with Pi 1.11.0, GPT-6.3 Astra (medium), OCaml 5.3.0 and Dune 3.25.0. Project boundaries and the no-network rule were instructions, not OS isolation. The 48 inputs contain 763 invoices and 1,615 payments. All eight submissions also passed a separate replay with renamed files, CRLF invoices and no final newline in the payments. The extra case did not affect ranking.

The difference was already present at source handoff in every pair. After handoff, compilation and the example took 0.270–0.338 s for either workflow. [Cold-start measurements](../tooling.md#invoice-reconciliation-cold-interface-lookups) help separate CLI overhead from the rest of the run. This is a small two-interface task, not a general estimate of agent performance.

An earlier four-pair trial also passed all checks (0.913×, plain faster in all four). Its in-memory runner recorded the hash of an older file on disk, so we repeated the trial from the committed files. The original-tooling table and JSON contain **only** that repeat.

## Run

Use a clean checkout on a POSIX host with 64-bit OCaml 5.3 and Dune 3.12+. Run `opam install . --deps-only --with-test` for the OCaml dependencies (including Yojson, Mtime and Digestif). Run in a disposable environment without personal data or unrelated credentials. **This runs agent commands and generated native executables.** Temporary directories separate the inputs but aren't a security sandbox. Restrict filesystem and network access externally; only the agent's model connection should be necessary.

From the repository root:

```sh
# No model calls: each command rebuilds eight programs and checks 384 reports.
./ocai benchmark replay                               # original tooling
./ocai benchmark replay experiments/reconcile/batched  # revised tooling
./ocai benchmark replay experiments/reconcile/no-ide   # same runner without IDE variables
./ocai benchmark replay experiments/reconcile/audited  # verified child sessions
./ocai benchmark replay experiments/reconcile/brief    # one-call summary
./ocai benchmark replay experiments/reconcile/sheet    # summary up front, latest

# Real runs: supply a provider/model already configured in Pi.
./ocai benchmark run --out /tmp/reconcile-run \
  --pairs 4 --timeout 240 --seed 42 --pi openai-codex/gpt-6.3-astra
```

Choose a **new** output directory outside the starting project. This command makes eight independent model sessions; the default is one pair. Each receives the same time allowance. The seed picks the first arm, then the order alternates to balance run order. Pi uses fresh sessions, medium reasoning, no workspace instructions, extension or skill discovery, and the same read, shell and directory tools. Only the enhanced project has the CLI, its skill and an `AGENTS.md` written by `./ocai sync`. The runner puts that file in the enhanced [request](common.ml), standing in for a harness that loads project instructions, and requires no lookup. Earlier runs required a skill read with `./ocai map` and `./ocai show`, then one `./ocai brief` call. These are usage checks, not enforcement against an adversarial agent.

Alternatively use `-- /absolute/path/to/agent [arguments...]` in place of `--pi ...`. The runner sends the task via stdin, sets the working directory to the disposable project and expects just the complete `main.ml` on stdout (raw or a single OCaml fence). Use a fresh agent with the same model, permissions and settings on every invocation. For this adapter the operator must audit tool use separately. Do not put secrets on the command line.

## Clean child sessions

Each Pi attempt starts a **new process** in a fresh temporary project. The [runner](run.ml) sends the task and one arm-specific access instruction over stdin. It never passes the operator's chat, a previous solution, or a grader response. Only the enhanced directory contains the usage skill and CLI. Both arms have the same built-in `read,bash,ls` tools. The enhanced request carries the generated project summary, so no lookup is required.

The runner uses [Pi's ephemeral mode](https://docs.pi.dev/latest/sessions) with [context files, automatic skills, extensions and MCP disabled](https://docs.pi.dev/latest/cli). It removes parent session and Neovim variables. With Pi 1.11.0 it checks the [JSON events](https://docs.pi.dev/latest/json) for one [unparented session](https://docs.pi.dev/latest/session-format) in the expected directory, a new ID, the standard system sections, the allowed tools, and exactly the requested user message without follow-ups. A different system prompt (apart from the working directory) invalidates the attempt.

New Pi results store hashes of the session ID, system sections and full user request, not transcripts, paths or raw session IDs. Replay checks distinct IDs and matching hashes; it cannot prove what a remote model saw. Fresh sessions don't disable provider-side prefix caching or create an OS sandbox. The [pilot](pilot), [batched](batched) and [no-IDE](no-ide) records predate these checks. Replay accepts their exact historical runner hash and checks the original inputs, scores and sources without claiming a session audit.

## Replay saved results

The first four published comparisons predate the OCaml operator. [Replay](replay.ml) recognizes their two historical runner hashes and original grader hash and checks their seed-42 order. The [fifth](brief) and [sixth](sheet) came from the OCaml operator at [f8f60ab](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/f8f60abe10f71b53485695d6248182ddb054c94d) and [d480f88](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/d480f885e62494732aedf90328f5e8ec912babbe). Their runner and grader fingerprints are recognized the same way, so they stay replayable after later tooling changes. The [40 mixed batches](cases/batches.json) are frozen **inputs**, not expected answers. The [grader](grade.ml) computes reports from scratch, without linking the implementation under test. The [regression suite](test_benchmark.ml) checks the digest of every input and expected report against the pre-port oracle. Each archived run is also checked against the [instructions](common.ml) its enhanced agents received and the starter it began from. Runs with a generated summary keep its exact text as `instructions.md`. The historical timing files and submissions are unchanged.

New runs use OCaml's seeded random state for the first arm, then alternate. They fingerprint the runner and installed tooling together, and the grader and input batches together. Use the same checkout to replay those runs. For historical runs with seeds other than 0 or 42 use the [original checkout](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/a8312ac/experiments/reconcile).

Run `./ocai benchmark replay /tmp/reconcile-run` to verify another complete run. Only use trusted directories: **replay executes the submitted code**. It checks the prompt, starter, runner, grader and source hashes before building, recomputes paired statistics, and regrades each program in a fresh directory with the Dune build cache disabled. It rejects incomplete pairs or missing sources rather than presenting a partial run as the archived result.

The times are the original agent measurements, not how long it takes to rebuild existing code. The hashes check consistency, not the authenticity of the timing record. For the regression suite (including a sample-only submission that must fail), run `./ocai benchmark test`. The benchmark commands are repository-only; `bootstrap` does not install them.

## What counts

1. Provisioning, bootstrap, generating the project summary and the task-independent environment are outside the timer. Each project starts cold with the [Dune build cache disabled](https://dune.readthedocs.io/en/stable/reference/caches.html). Agents run sequentially so they don't compete for a local build slot.
2. The [monotonic clock](https://erratique.ch/software/mtime/doc/Mtime_clock/index.html) starts immediately before starting the agent with the prompt. It includes CLI startup, inference, lookups, inspection, checks, source handoff, a **fresh** `dune build main.exe` and an exact run of the public example. Both arms get one submission. An agent that changes starting files, times out, fails to build or fails the sample is not a successful completion.
3. After the pair, independently rebuild both eligible submissions with the original starter, using opaque IDs. The grader gets only an executable. It compares exact stdout for 48 reports: the example, seven boundary cases and 40 deterministic mixed batches. They exercise duplicate IDs, partial payments, invalid references, cross-currency and customer mismatches, ordering, large amounts and empty files. This grading time is excluded. There is no credit for passing the example alone.
4. `results.json` records order, source hashes, environment, handoff and elapsed seconds, each result and paired statistics. The runner keeps submissions as opaque `.ml` files, not model transcripts. `saved_s = plain − ocai`; `speedup = plain / ocai`. Only pairs where **both** pass get a ratio. Below 1 means the tools were slower. The median is over paired ratios, not a ratio of medians. The command exits nonzero if any pair is incomplete. Keep those failures in the report.

To examine a saved implementation without the agent, review its source, then from the repository root:

```sh
work=$(mktemp -d)
cp -R experiments/reconcile/starter "$work/app"
cp /tmp/reconcile-run/ID.ml "$work/app/main.ml"  # substitute the ID in results.json
(cd "$work/app" && dune build main.exe)
./ocai benchmark grade "$work/app/_build/default/main.exe"
```

Freeze the runner, prompt, tool version, starter and grader before timing. Model latency, provider caching and machine load can still vary. Report pass counts alongside timing; do not infer a general speedup from one task.
