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

## Run a comparison

The [fixture](example/lib/user_service.mli) deliberately starts with case-sensitive keys. Keep that behavior on the starting branch. Use separate copies for the two attempts, and give only the enhanced agent the [skill](skills/ocai/SKILL.md) and CLI. See the [operator protocol](experiments/README.md) for the exact prompt, grading procedure, and metrics.
