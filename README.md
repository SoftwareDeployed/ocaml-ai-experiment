# OCaml AI experiment

Does giving a coding agent a compact view of an OCaml API help it make a correct change with less effort? This project tests a [Blood-inspired workflow](https://github.com/anomalyco/blood/blob/HEAD/skills/blood/SKILL.md) against an agent using plain files and Dune. Both get the same starting code and task.

## Try it

Use OCaml 5.3 (the CLI depends on that compiler's `compiler-libs` API). From this directory, with opam initialized:

```sh
opam switch create . ocaml-base-compiler.5.3.0 --no-install
eval "$(opam env)"
opam install . --deps-only --with-test

./ocai map example/lib
./ocai show User_service.register
./ocai check
./ocai test
./ocai verify
```

`map` lists top-level names in `.mli` files. `show` prints a module interface or the declaration containing one name. Both use the OCaml parser, not regular expressions. They don't infer signatures from `.ml`, expand includes, or resolve dependencies. Pass a directory to narrow the search when modules share a name.

`check` runs `dune build @check`. `test` runs the example tests, including a seeded QCheck property. `verify` builds all targets and runs the full suite, including the CLI's Cram tests. These commands use Dune's normal cache; `test` selects a directory, not tests affected by an edit.

## Use the AI workflow

[AGENTS.md](AGENTS.md) defines the working agreement for agents and subagents. The [development skill](skills/ocai/SKILL.md) and [tooling improvement skill](skills/ocai-improve/SKILL.md) are discoverable through `.agents/skills`. When a tool falls short, reproduce the problem, research relevant upstream changes when allowed, add a regression check and replay the task. [Tooling notes](experiments/tooling.md) record examples and limitations.

For compiler-backed queries and workflow checks, add Python 3, a C compiler and the following opam packages to the 5.3 switch:

```sh
opam install merlin ocaml-index js_of_ocaml
./ocai check
./ocai type example/lib/user_service.ml 35:22
./ocai definition example/lib/user_service.ml 35:22
./ocai refs example/lib/user_service.ml 31:5
./ocai holes example/lib/user_service.ml
./ocai selftest
```

Use one-based lines and zero-based **byte** columns. `refs` includes definitions and declarations, not just callers. `selftest` checks the CLI against both Switchyard entry points and exercises the native OCaml callback. It doesn't require a device SDK.

## Switchyard: one OCaml app, four targets

Select stations, swap them or toggle step-free routing. Harbor to Summit takes 12 minutes via Market, or 14 minutes via Museum without stairs. The [OCaml screen](demos/core/switchyard.ml) owns hit testing, state, layout and drawing. A [software renderer](demos/core/surface.ml) generates the same RGBA frame for the browser and both native hosts. The hosts supply a window, forward taps and present pixels. No Java, Swift or WebView implementation is needed.

```sh
./ocai map demos
./ocai show Switchyard demos
./ocai test demo
DUNE_PROFILE=demos ./ocai refs demos/core/switchyard.ml 38:5
```

The browser target needs Binaryen 119+ on `PATH` (tested with 134.a), [wasm_of_ocaml](https://ocsigen.org/js_of_ocaml/latest/manual/wasm_overview) and a WebAssembly GC browser:

```sh
opam install wasm_of_ocaml-compiler.6.5.0
./ocai demo wasm
python3 -m http.server 8080 --bind 127.0.0.1 --directory demos/dist/web
```

Open <http://127.0.0.1:8080/>. The JavaScript loader and `.wasm` assets must be served together. Native targets use separate switches; activate the matching compiler before invoking the build command. See [Android setup](demos/android/README.md) and [Apple setup](demos/apple/README.md).

| Command | Output under `demos/dist/` | Target |
| --- | --- | --- |
| `./ocai demo wasm` | `web/` | WebAssembly GC |
| `./ocai demo android` | `Switchyard.apk` | ARM64 Android, debug signed |
| `./ocai demo macos` | `Switchyard.app` | macOS |
| `./ocai demo ios` | `Switchyard-iOS.app` | iOS Simulator, not a signed device build |

`./ocai verify` checks the active Dune profile, not all SDKs. See [Actions](https://github.com/SoftwareDeployed/ocaml-ai-experiment/actions) for CI logs and artifacts.

## Run a comparison

The [fixture](example/lib/user_service.mli) deliberately starts with case-sensitive keys. Keep that behavior on the starting branch. Use separate copies for the two attempts, and give only the enhanced agent the [skill](skills/ocai/SKILL.md) and CLI. See the [operator protocol](experiments/README.md) for the exact prompt, grading procedure, and metrics.
