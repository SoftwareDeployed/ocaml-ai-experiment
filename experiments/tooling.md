# Workflow improvements from real tasks

## Switchyard: missing callers in Merlin

`./ocai refs` on `Switchyard.tap` originally found neither app entry point. The native callback was compiled by a separate shell script and the Wasm executable is enabled only in the `demos` profile. Dune's [project index](https://dune.readthedocs.io/en/stable/reference/aliases/ocaml-index.html) indexes build targets, not every source on disk. See [executable settings](https://dune.readthedocs.io/en/stable/reference/dune/executable.html) and `dune build --help` for `enabled_if` and `DUNE_PROFILE`.

**Fix:** give the native entry a Dune stanza, run cross-target queries under `DUNE_PROFILE=demos`, and check both callers with `./ocai selftest`. Verified on OCaml 5.3.0, Dune 3.25.0, Merlin and ocaml-index 5.6-503. The default profile still omits the optional browser bridge. The C and Objective-C hosts look up the callback by string; check them separately with `rg switchyard_frame demos`.

## Switchyard: Android partial linking

The [Android cross-compiler](https://github.com/ocaml-cross/opam-cross-android/tree/386b2b24b105188cb7b1ec7e82ef357a999626e2) built all OCaml modules but `-output-obj` failed at startup linking. `ocamlfind -toolchain android ocamlopt -config` showed `native_pack_linker: false -r -o`. The fix was to use `-output-complete-obj` with a `.so` output and the C adapter object, letting the cross-compiler link its matching runtime directly. See [OCaml's native compiler options](https://ocaml.org/manual/5.4/native.html).

**Replay:** `./ocai demo android` built a signed, aligned APK with OCaml 5.4.1 and NDK r29. Its AArch64 library exports the NativeActivity entry point, OCaml startup and `Switchyard` functions. There is no `classes.dex`. This verifies packaging, not interaction on a device.

## Limits of the experiment

The original demo implementations were not a controlled comparison. The interaction-test worker used the skill, `map`, `show`, and Merlin to inspect the app before adding regression cases. The integration run used `check`, `test demo`, `verify` and the platform build commands. No productivity claim follows from these builds. The [first paired pilot](pilot.md) describes a separate task.
