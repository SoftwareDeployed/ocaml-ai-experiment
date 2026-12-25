# Direct edits in fresh Pi sessions

Two pairs per task, first plain then enhanced in pair 1, reversed in pair 2. No editor blocked a write or build. This measures the **time to finish a working change**, not application runtime. Times link to the actual submissions.

| Task | Pair | Plain | Skill + ocai | Extra time with ocai | Calls, plain / ocai |
| --- | --- | ---: | ---: | ---: | ---: |
| Registration | 1 | [23.348 s](0b6c2912a267.patch) | [27.415 s](0901737393a7.patch) | 4.067 s | 7 / 9 |
| Registration | 2 | [22.521 s](f1dc43d08d87.patch) | [26.957 s](9307dedb4370.patch) | 4.436 s | 7 / 9 |
| WebAssembly | 1 | [32.207 s](2963cacde1d1.ml) | [32.971 s](5e77b8c9e26f.ml) | 0.764 s | 10 / 7 |
| WebAssembly | 2 | [32.554 s](c6988c8db396.ml) | [32.327 s](3813ed533f23.ml) | -0.227 s | 9 / 7 |

The median paired difference with ocai was **+4.25 s** for registration (0.844×) and **+0.27 s** for WebAssembly (0.992×). The latter split one win each. Two pairs cannot establish a general speedup.

## What changed

The [registration](../README.md#maintenance-pilot-shared-task) and [browser](../README.md#webassembly-pilot-time-through-a-compiled-app) task prompts are unchanged. Unlike earlier attempts, agents directly edited their disposable copies and handed off the saved files. This was not an editor-on/editor-off A/B test. The skill, submission protocol and scheduling also changed.

- Pi 1.11.0, GPT-6.3 Astra (medium), 240 seconds each, sequential cold projects, shared Dune cache disabled. Each child started with [the same session checks](../reconcile/README.md#clean-child-sessions) as the audited invoice trial, but both arms also had `edit,write`. All eight session fingerprints are distinct from each other and the eight invoice sessions. All direct-edit sessions shared one system fingerprint. It differs from the invoice fingerprint because the tool list changed.
- Each agent received the task, the [access instruction](../reconcile/common.ml) for its arm (using “the project APIs”), then the same instructions to stay in its project, use no network, edit directly, keep outputs in `_build`, run the supplied build and respond briefly. Only the enhanced copy received the [usage-only tool](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/0586c31/consumer). No parent conversation, auto-discovered skills, grading code or previous answers were supplied. This is context isolation, not an OS sandbox.
- Elapsed time includes process startup, exploration, edits, tests or compilation, fixes and final response. Independent rebuilds and grading were outside the clock. Only passing pairs count. We did not merge any trial edit into the starting fixture.

## Registration

[Results and hashes](registration.json). 16 calls maximum; QCheck 0.91 and Dune release profile. The supplied check was `dune build --root . @all && dune runtest --root .`. All four patches changed only the three permitted files, kept the public interface, built, passed their tests and the [independent assertions](../acceptance.ml), and failed their regression test with the original implementation.

To check one patch from the repository root, use a **disposable copy**:

```sh
work=$(mktemp -d)
cp -R dune-project example "$work/"
patch="$PWD/experiments/direct-edits/0901737393a7.patch"
(cd "$work" && export DUNE_PROFILE=release DUNE_CACHE=disabled && git apply "$patch" && dune build @all && dune runtest)
sh experiments/grade.sh "$work"
```

## WebAssembly

[Results and hashes](wasm.json). 14 calls maximum. The starter was `dune-project`, `demos/core/dune` and only Network, Router and Trip sources and interfaces, as in the original pilot. The four rebuilt loaders and Wasm assets matched the agents’ builds byte for byte. Each passed **389/389** Chromium checks on the same HTML shell, covering 128 station/mode combinations and 130 swaps. Minimum times were checked independently against the graph and the supplied router broke ties. A forced incorrect delta failed the browser control.

With OCaml 5.3.0, Dune 3.25.0, js_of_ocaml and wasm_of_ocaml 6.5.0 and Binaryen 134, copy a submission to `board.ml` in that starter and run the shared build recipe:

```sh
dune build --root . demos/core/transit.cma
mkdir -p _build/web
ocamlfind ocamlc -package js_of_ocaml -I _build/default/demos/core/.transit.objs/byte -c -o _build/web/board.cmo board.ml
ocamlfind ocamlc -package js_of_ocaml -linkpkg -I _build/default/demos/core/.transit.objs/byte _build/default/demos/core/transit.cma _build/web/board.cmo -o _build/web/board.bc
wasm_of_ocaml --effects=cps -o _build/web/board.js _build/web/board.bc
```
