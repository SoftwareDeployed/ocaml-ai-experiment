Write less. Output tokens are the cost of this task: every token you write, in files and in commands, takes time.

1. Dense code. Open the modules you call (`open Dream;`, `open Auth;`) instead of qualifying each name. Prefer `>>=` from `Lwt.Infix`, `fun | A => … | B => …`, or-patterns, punning and pipelines to nested calls. Use plain one-word names such as `request` and `user`; abbreviations save nothing. Write a comment only for a reason the code cannot show.
2. No layout. Write each source file with as few line breaks and as little indentation as the syntax allows. Format once at the end: `refmt --in-place FILES` for Reason, `ocamlformat --inplace FILES` for OCaml.
3. Few calls. Create a file with one `write` call. Put all changes to an existing file in one `edit` call, and make each text to find the shortest line that is unique.
4. One test. Write at most one test executable of your own. Let it print what it observes, one line per check, and declare it with `(test (name NAME) ...)` beside an empty `NAME.expected` file. Run `dune test DIR` once, then `dune promote` records the output; read it to check it. Do not write assertions.
