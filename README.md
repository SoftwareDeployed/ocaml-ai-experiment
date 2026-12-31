# OCaml AI experiment

**Can an AI agent build the same working OCaml project substantially faster with `ocai` than without it?** Give two fresh agents the same prompt and starting files. One uses standard OCaml tools; the other also gets the [Blood-inspired workflow](https://github.com/anomalyco/blood/blob/HEAD/skills/blood/SKILL.md), skills and CLI.

The primary metric is elapsed time from prompt to a working submission that passes the same acceptance checks, not compiler speed or token count. Report failures alongside speedups. The demos are candidate benchmark tasks, not evidence of a speedup on their own.

## Add the tools to another project

From this checkout, with OCaml 5.3 and Dune 3.12+ on `PATH`. The installed copy then builds with the target project's own compiler, OCaml 5.3 to 5.5:

```sh
./ocai bootstrap /path/to/my-project
cd /path/to/my-project
./ocai brief
./ocai lint
./ocai sync      # optional: put the summary in AGENTS.md
./ocai check
./ocai test
```

This installs a local `./ocai` and one [usage-only skill](consumer/SKILL.md) with its support files under `.agents/skills/ocai/`. It leaves `AGENTS.md`, build files and other skills alone. It does **not** install the self-improvement instructions, demos or experiment. Run it again to update an installed copy. It records what it wrote in `.agents/skills/ocai/.installed`, replaces the files you have not edited, and stops without changing anything if one of them was edited or was not installed by it. Symlinked skill directories are rejected. No dependency installs or global configuration changes are made.

`sync` is the one command that touches `AGENTS.md`, and only when you run it. It writes the `brief` into a generated block, where agents load it without a call, and leaves the rest of the file alone. `./ocai verify` then fails while that block is stale. `./ocai sync --less` adds a section to that block that asks agents to [write fewer output tokens](experiments/output-tokens/README.md): dense code, no layout where the project has a formatter, few calls, short paths and, where the project has tests, one printing test. The block keeps the section until `--no-less` takes it out.

`brief`, `map`, `show`, `lint` and `sync` use the [OCaml parser](bin/ocai.ml). They read Reason sources (`.re`, `.rei`) the same way as OCaml ones; `map`, `show` and `lint` then need `refmt` on `PATH`. Directories that Dune ignores through `(dirs ...)`, `(data_only_dirs ...)` or `(vendored_dirs ...)` are skipped unless you name one. For `type`, `definition`, `refs` and `holes`, install `merlin` and `yojson` in the same switch. The [OCaml adapter](bin/merlin_query.ml) runs Merlin and formats its JSON responses. `refs` also needs `ocaml-index`. Run commands from the target root. The installed `test` runs that project's `dune runtest`, not the fixture below. Restart or reload your agent to discover the new skill.

## Try it in this repository

Use OCaml 5.3 for this repository; its benchmark and demos are tested only there. From this directory, with opam initialized:

```sh
opam switch create . ocaml-base-compiler.5.3.0 --no-install
eval "$(opam env)"
opam install . --deps-only --with-test

./ocai brief example
./ocai map example/lib
./ocai show User_service.register
./ocai check
./ocai test
./ocai verify
```

`brief` is the starting point for an agent. One call lists the Dune and OCaml sources with sizes, then prints the Dune files, interfaces and modules without an interface in full, up to 8 KB. Interfaces over that budget are summarized by symbol, and implementations behind an interface are listed but not printed. Hidden directories, build output and links are skipped. Above 200 sources it prints totals two directory levels down, the libraries and preprocessors the Dune files name with how many stanzas use each, and the interfaces by symbol, so you see what the tree is built from and narrow with `./ocai brief DIR`. In either form one line names the derivers the sources use, such as `json in 10 files, 9 of which open Melange_json.Primitives`: a deriver needs helpers in scope, and new code that leaves the open out fails its first build.

`source` is `show` for implementations. `./ocai source scope,Session.invalidate "$(ocamlfind query dream)"` prints the definitions of those names as written, each with its file and line, where you would otherwise search for the definition and read around it. A name bound in several modules is printed for each, and a module name limits the search to that file. A name that is not under an installed library's directory is also looked up in the directories next to it whose names begin alike, such as `dream` for `dream-pure`.

`put` applies every change of a step in one call. About 30% of what an agent writes is the packaging of its tool calls: a path in every call, the JSON around it, the text an edit has to find. `put` reads the changes from standard input, with a directory named once and a definition addressed by its name:

```sh
./ocai put <<'EOF'
a=some/long/directory
== $a/new_file.ml
the whole text of a new file
== $a/old_file.ml @ name
the new text of the definition of name
== $a/dune @ name
the new text of the stanza with (name name)
== $a/old_file.ml +
text to add at the end
== $a/notes.md ~
text to find
==>
its replacement
EOF
```

Nothing is written unless every section applies. It then formats the changed sources, with `refmt` and, where the project has an `.ocamlformat`, with `ocamlformat`, type-checks them wherever they are compiled and prints the errors. `--no-format` and `--no-build` leave those steps out. `./ocai sync --put` asks agents to use it.

For pi, the coding agent harness, this repository is a package with an extension, [`pi-extension/ocai.ts`](pi-extension/ocai.ts). In a project,

```sh
pi install -l git:github.com/SoftwareDeployed/ocaml-ai-experiment@COMMIT
```

adds it to `.pi/settings.json`, and pi installs it for everyone who trusts the project. COMMIT is one of the branch `pi`, which has the files of the package alone: pi clones the repository into the project, where an agent that searches would find the records of the experiments too. `./ocai package` makes the next one. The extension does three things that a harness can do and a shell command cannot:

- **`put` as a tool.** The agent calls a tool `put` with the text of the changes as its one argument. There is no here-document to quote and no shell variable to set. Nothing is changed unless every section applies. Then each file is changed by a call of pi's own `write` or `edit`, so an editor that shows changes for review shows these too, and a second `put` goes on from the text under review. From there on each file is on its own: one can fail, or be turned down, and the others stay. `./ocai sync --put-tool` writes the rule for it.
- **A check after each step.** After the `write` and `edit` calls of a message, also those that `put` makes, it looks once at the OCaml, Reason and Dune files they changed, as `./ocai put --after PATH...` does: it formats them, type-checks them wherever they are compiled, copies included, and adds the errors to the message's last result: those in the changed files, and those in other files there that Dune did not report before the session's first change. It tells the model so in its instructions, and not through `AGENTS.md`, which other harnesses read too. A file with a layout of its own keeps it, and so does one that holds more than the change, since somebody else may be writing it. A change that an editor shows for review is looked at once it is on disk, together with the others of the same prompt: the agent gets what came of it with the result of a call, or with the next prompt. It is not formatted, since somebody has read it as it is. Where `dune` is not on the `PATH` of pi, as in one that an app has started, everything runs through `opam exec --`. Where that fails too the check is off and the model is told nothing.
- **Given files stay as they are.** A `write`, an `edit` or a `put` that would change a file listed in `.ocai-protected`, one path on a line, is refused, under whatever name the call gives it: links are followed. The shell can still change such a file.

The check is stopped after 120 seconds, or as many as `OCAI_PI_SECONDS` says, and the look at what was there before after 30 for all the files of a message. pi keeps the package in `.pi/git/` of the project, which belongs in its `.gitignore`, and Dune builds the program that does the work there at the first start. When the commit in the settings changes, each checkout needs `pi update --extensions` once. To load only some of the three, the settings name them: `{"source": "git:...", "extensions": ["pi-extension/check.ts"]}`. `OCAI_PI` narrows them for one session, as in `OCAI_PI=check`, and `OCAI_PI=` leaves everything out. To try the extension without installing it: `pi -e pi-extension/ocai.ts`. The extension is TypeScript, the one part of the tooling that is not OCaml, and leaves the work to `bin/after.ml` and `ocai put --plan`. Its test runs pi itself with a model that follows a script (`test/dev/extension.t`). The check has been measured with a model that calls `write` and `edit`: over two runs a session wrote [9.4% fewer tokens and took 15% less time](experiments/output-tokens/README.md#eleventh-measured-run-the-whole-session-as-the-measure). `put` as a tool has been measured with one that writes from the shell: it was used and [saved no tokens](experiments/output-tokens/README.md#ninth-measured-run-put-as-a-tool-of-the-harness) that six blocks can see. It still wrote to the disk itself then.

`tokens` counts what text costs a model to write, which is what a session's time is made of. `./ocai tokens FILE...` counts files, `./ocai tokens --session SENT.jsonl` says where the output tokens of a recorded session went, `./ocai tokens --dictionary` prints which operators are one token and what some twenty OCaml forms cost, and `./ocai tokens --mine DIR` what a shorthand could save in a project: the module prefixes its sources write, with what opening each module would save, and the lines they write most often. The saving is an estimate for each prefix on its own: it counts the source again with that prefix left out and does not check what an open would shadow. It is byte-pair encoding in OCaml over the `o200k_base` vocabulary, which `./ocai tokens --fetch` downloads once; [the plan for writing less](experiments/output-tokens/README.md) is built on it.

`expand` shows what derivers generated. `./ocai expand lib/user.ml` lists the generated values by type, and `./ocai expand lib/user.ml user` prints the code for one type, so you can see how a derived codec treats an unknown field without reading the deriver's sources. It reads the tree Dune preprocessed at the last build, for OCaml and Reason sources of native and Melange libraries, and says when the source is newer than that build.

`lint` checks that interfaces are sufficient on their own, so an agent has no reason to open an implementation. It reports a public value without documentation, a value that can raise without saying so, an undocumented type whose `[@@deriving ...]` adds public values, and a module behind an interface that uses the file system, clock, randomness or standard streams directly. Fix the last by taking the service as an argument, or mark the one module that owns it with `[@@@ocai.edge]`. The check reads syntax, one module at a time. It follows helpers in the same file, not calls into other modules.

`map` lists top-level names in `.mli` files. `show` prints a module interface or the declaration containing one name, as written and with its documentation comments. To inspect several at once, run `./ocai show User,User_service.register example/lib`. Batch queries share a directory scan and label each result with its source file. A name that does not exist is reported first with the names it could have meant, and an ambiguous module with its candidate files. Either fails the command, and the other queries are still answered. Of a recursive group of types `show` prints the members asked for. Both use the OCaml parser, not regular expressions, and don't resolve dependencies. Pass a directory to narrow the search when modules share a name.

A module without an interface file has no written contract, but the compiler inferred one. `show` falls back to it: `./ocai show Store lib` reads the compiled interface from the last Dune build, and `./ocai show Yojson "$(ocamlfind query yojson)"` reads one from an installed library. The same fallback answers for a name that a written interface leaves to an `include` or a deriver, such as `./ocai show Alcotest.check "$(ocamlfind query alcotest)"`. The output says it was inferred and names the file. It has no documentation and is as current as the build.

`check` runs `dune build @check`. `test` runs the example tests, including a seeded QCheck property. `verify` builds the active profile and runs Dune tests, including the CLI’s Cram tests. `./ocai benchmark test` runs the separate offline benchmark suite. These commands use Dune's normal cache; `test` selects a directory, not tests affected by an edit.

## Use the AI workflow

[AGENTS.md](AGENTS.md) defines the working agreement for agents and subagents. The [development skill](skills/ocai/SKILL.md) and [tooling improvement skill](skills/ocai-improve/SKILL.md) are discoverable through `.agents/skills`. When a tool falls short, reproduce the problem, research relevant upstream changes when allowed, add a regression check and replay the task. [Tooling notes](experiments/tooling.md) record examples and limitations.

For compiler-backed queries and workflow checks, add a C compiler and the following opam packages to the 5.3 switch:

```sh
opam install merlin ocaml-index yojson js_of_ocaml
./ocai check
./ocai type example/lib/user_service.ml 35:22
./ocai definition example/lib/user_service.ml 35:22
./ocai refs example/lib/user_service.ml 31:5
./ocai holes example/lib/user_service.ml
./ocai selftest
```

Use one-based lines and zero-based **byte** columns. `refs` includes definitions and declarations, not just callers. `selftest` checks the CLI against both Switchyard entry points and exercises the native OCaml callback. It doesn't require a device SDK.

## Try a practical OCaml demo

Reconcile an invoice ledger against bank payments. The two programs are the actual OCaml submissions from [one timed pair](experiments/reconcile/README.md#try-both-implementations), not a second implementation in the benchmark harness. With 64-bit OCaml 5.3 and Dune 3.12+, run:

```sh
./ocai demo reconcile                                  # included sample, both implementations
./ocai demo reconcile both invoices.csv payments.csv    # your files, same unquoted CSV format
```

The sample splits a 30.00 payment across two invoices and leaves a second payment unapplied because its referenced invoice is already paid. The command prints one CSV report only if both programs agree. Select `plain` or `ocai` instead of `both` to run one. [See input examples](experiments/reconcile/sample) or [run a timed comparison](#run-a-comparison).

## Switchyard: one OCaml app, four targets

[Download Switchyard for all four targets](https://github.com/SoftwareDeployed/ocaml-ai-experiment/releases/tag/switchyard-preview-076de88). The Apple Silicon ZIPs contain one app each. Open the Mac app in Finder; install the iOS app in Xcode Simulator.

Select stations, swap them or toggle step-free routing. Harbor to Summit takes 12 minutes via Market, or 14 minutes via Museum without stairs. [Trip](demos/core/trip.ml) shares selection, swapping and route state across targets. On Apple platforms, [OCaml describes the screen](demos/core/apple_screen.ml) and the Objective-C adapter creates native AppKit or UIKit controls. The browser and Android use an [OCaml pixel renderer](demos/core/switchyard.ml). No Java, Swift or WebView implementation is needed.

```sh
./ocai map demos
./ocai show Switchyard demos
./ocai test demo
DUNE_PROFILE=demos ./ocai refs demos/core/trip.ml 5:5
```

### How much is OCaml?

| Switchyard target | OCaml source lines | Platform source lines | OCaml share |
| --- | ---: | ---: | ---: |
| WebAssembly | 401 | 31 HTML/CSS | 92.8% |
| Android | 373 | 122 C | 75.4% |
| macOS | 181 | 270 Objective-C | 40.1% |
| iOS Simulator | 181 | 273 Objective-C | 39.9% |
| All four, shared lines counted once | 495 | 511 | 49.2% |

These are nonblank, non-comment application lines in the [preview](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/076de88/demos), not binary sizes or a measure of effort. Count the linked OCaml modules (`.ml` and `.mli`) and the host for each target. For [Apple](demos/apple/Switchyard.m), count the shared code and the active platform branch, excluding conditional directives and embedded smoke tests. Exclude generated code, runtimes, tests, manifests and build scripts. The Apple adapters create and lay out native controls; route selection, state transitions and the screen model are OCaml. The two invoice programs above use only OCaml for application code.

### Build and run

The browser target needs Binaryen 119+ on `PATH` (tested with 134.a), [wasm_of_ocaml](https://ocsigen.org/js_of_ocaml/latest/manual/wasm_overview) and a WebAssembly GC browser:

```sh
opam install wasm_of_ocaml-compiler.6.5.0
./ocai demo wasm
```

Serve `demos/dist/web/` with a local static HTTP server, for example on <http://127.0.0.1:8080/>. Serve the JavaScript loader and `.wasm` assets together with the `application/wasm` MIME type for Wasm. Native targets use separate switches; activate the matching compiler before invoking the build command. See [Android setup](demos/android/README.md) and [Apple setup](demos/apple/README.md).

| Command | Output under `demos/dist/` | Target |
| --- | --- | --- |
| `./ocai demo wasm` | `web/` | WebAssembly GC |
| `./ocai demo android` | `Switchyard.apk` | ARM64 Android, debug signed |
| `./ocai demo macos` | `Switchyard.app` | macOS |
| `./ocai demo ios` | `Switchyard-iOS.app` | iOS Simulator, not a signed device build |

For the iOS download, **don't open the app in Finder**. From this checkout on an Apple Silicon Mac with full Xcode and an iOS Simulator runtime, run:

```sh
sh demos/apple/simulator.sh "$HOME/Downloads/Switchyard-iOS-simulator.zip"
```

The launcher finds Device Hub (Xcode 27) or Simulator (earlier Xcodes), boots an iPhone and installs the ZIP. To check the installed copy without reinstalling, run `sh demos/apple/simulator.sh --smoke-test`. It relaunches Switchyard, checks both routes and the swap button, then exits. See [Apple setup](demos/apple/README.md) for runtime installation and manual launch.

`./ocai verify` checks the active Dune profile, not all SDKs. See [Actions](https://github.com/SoftwareDeployed/ocaml-ai-experiment/actions) for CI logs and artifacts.

## Run a comparison

The [invoice reconciliation benchmark](experiments/reconcile/README.md) times two fresh agents implementing the same OCaml CLI with and without the tooling. It builds each submission, runs a public example and checks 48 reports independently. In the [latest four pairs](experiments/reconcile/README.md#summary-delivered-up-front) the tooling was faster in three, by a median **5.95 seconds** per pair (1.295×). That followed [`./ocai sync` and `./ocai lint`](experiments/tooling.md#invoice-reconciliation-a-library-pays-only-when-the-agent-need-not-look-it-up), which put a project summary the agent can trust in front of it. In the one slower pair the agent made a lookup anyway. All eight programs passed in verified, independent Pi sessions. The [run before](experiments/reconcile/README.md#starting-from-one-call) was a median 2.76 seconds faster, and the [four before that](experiments/reconcile/README.md#measured-results) were 1.3–3.4 seconds slower. This is one small task with four pairs per run: confirmed fixes, not a general speedup.

```sh
./ocai benchmark replay experiments/reconcile/sheet    # latest run, offline
./ocai benchmark replay experiments/reconcile/brief    # one-call summary run
./ocai benchmark replay experiments/reconcile/audited  # last run with the earlier tooling
./ocai benchmark replay                               # original run, offline
./ocai benchmark test                                 # offline regressions, all six archives
./ocai benchmark run --help                           # configure new timed pairs
```

The [runner](experiments/reconcile/run.ml), [grader](experiments/reconcile/grade.ml), [replay](experiments/reconcile/replay.ml) and [tests](experiments/reconcile/test_benchmark.ml) are OCaml. They use Yojson, Mtime and Digestif from the project dependencies and are not installed by `bootstrap`. Setup and independent grading are outside the timer. Replay checks the recorded inputs and statistics; it does not measure new agent times.

The [direct-edit reruns](experiments/direct-edits/README.md) also tested registration and WebAssembly without Neovim. All eight submissions built and passed independent checks.

On a real project the gain was small and is not established. [Adding sign-in sessions to Resync](experiments/resync-sessions/README.md), a Reason and OCaml monorepo of 409 sources, was measured in four runs of four pairs, each after a change to the tooling. The tooling was faster in all eight pairs of the first two runs, by medians of **11.5 seconds** (1.069×) and **22.7 seconds** (1.112×), and in two of the eight after them, where the medians were 6.1 seconds (0.974×) and 14.9 seconds (0.932×) slower. Over the sixteen pairs it was ahead in ten, by a median **10.3 seconds** (1.049×), a split that chance alone produces almost half the time. All 32 submissions passed hidden suites on both compilation targets. Each change did what it was aimed at, and what repeats in every run is less reading and searching, in 14 pairs of 16. About half of each session is the model writing the feature, and about 30% is reading and searching, the only share this tooling works on, so its ceiling on such a task is about 1.4 to 1.5×.

What an agent writes costs more than what it looks up, so the next step was to [count its output tokens](experiments/output-tokens/README.md). Code is a third of them and the packaging of tool calls 31%. Measured runs followed, most on the same Resync task, one on the invoice task and one on the maintenance task, each compared only within itself, since the same request wrote 8% fewer tokens a day later. Starting with the interfaces the task gives already in the tree saved **25% of the output tokens and 24% of the time**. A section that `./ocai sync --less` generates, asking the agent to write less, saved 7.5% of the tokens, which six blocks do not establish; in the arm that had it alone every agent tested both guards of the task and all but one source was left formatted. `./ocai put`, one call for all the changes of a step, saved a further 8% of the tokens and 17% of the time, which eight blocks leave just short of established, and made 44% fewer calls. Every submission passed the hidden suites. A second model, in a third run, wrote 20% fewer tokens with the section and the interfaces. Two of its tests recorded something no suite had: with sessions kept in a cookie, a cookie from before the sign-out is still signed in right after it. Asked for the new module in OCaml syntax instead of Reason, agents left a module 10% smaller, with a median 21.5 opening parentheses where a Reason module has 72; the saving in what they sent is not established, and none was seen in a session, of which the module is an eighth. On the invoice task, where the program is nearly all of the output, the section saved **15% of the output tokens and 23% of the time**, and all 16 programs passed all 48 reports. On the maintenance task it saved 9% of the output tokens, and `./ocai put` made a median two calls where there were five, with no established saving of tokens. A test kit of 20 lines in the tree of the Resync task, a client for a handler that every agent had written anew, took a fifth off the test code and **8% off a session's tokens**. With the second model, which writes its files from the shell, `./ocai put` was used and saved nothing that four blocks can see, and no more as a tool of the harness, which the pi extension makes of it. The check of that extension, with which the harness formats and builds after the writes of a message, took **9.4% off a session's tokens** and 15% off its time with the first model, over two runs of which the second set out to confirm the first. No prelude of operators was built: in the modules of the second run `./ocai tokens --mine` finds no qualified name written more than three times.

For the smaller maintenance pilot, the [fixture](example/lib/user_service.mli) deliberately starts with case-sensitive keys. Keep that behavior on the starting branch. Use separate copies for the two attempts, and give only the enhanced agent the [usage skill](consumer/SKILL.md) and CLI. See the [operator protocol](experiments/README.md) for the exact prompt, grading procedure, and metrics.
