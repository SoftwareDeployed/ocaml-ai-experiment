# Pilot: case-insensitive registration

Both agents proposed byte-identical changes to `user_service.ml`: fold the lookup key with `String.lowercase_ascii`, but store the original user. Both kept the public signatures, updated the comments, and wrote regression tests that failed on the old implementation and passed on the proposed one.

| Attempt | Plain Dune | Skill + `ocai` |
| --- | --- | --- |
| 1: direct edits | Blocked by editor workspace | Blocked by editor workspace |
| 2: proposed replacements | Passed | Passed |
| Attempt 2 tool calls | 5 | 6 |
| Uncached input / output tokens | 5,922 / 863 | 6,433 / 907 |
| Cached input tokens | 26,090 | 32,275 |
| Elapsed (approx.) | 36 s | 33 s |

The enhanced agent used `map`, `show`, `test`, and `verify`. It still read the same implementation, interface, and tests as the baseline. On this small fixture, interface lookup added context rather than replacing a file read. One pair cannot establish a speed or correctness advantage. A better next task would involve finding an unfamiliar API among many modules.

## Conditions and limits

- Same [task](README.md), fresh GPT-6.3 Astra sessions, 16-call instruction, separate copies, Dune release profile with shared cache disabled, OCaml 5.3.0, Dune 3.25.0, QCheck 0.91. Tool calls count reads and shell invocations, not the final structured submission. Tokens are sums of per-turn usage, including instructions, not unique source tokens.
- The first pair could not submit edits from temporary directories. The second pair returned replacements without writing files. Both agents ran Dune only on the starting code. Their copies preceded the `small_nat` to `int_bound` test-generator compatibility fix.
- The operator checked edit scope, matched each replacement exactly once, and ran the proposed modules constrained by their interfaces, submitted tests and separate acceptance checks in memory with `ocaml -stdin`. Both submissions also passed against the updated generator. The unchanged fixture failed the acceptance check at the first mixed-case lookup, as intended.
- This was a workflow smoke test, not a blinded benchmark. The operator knew the labels, access restrictions were by instruction, and the proposed changes did not go through a full Dune build. No trial changes were merged into the starting fixture.
