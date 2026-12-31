# Workflow improvements from real tasks

## A feature in a real project: the summary named no convention, and most code had no interface

The first paired trial in [Resync](https://github.com/SoftwareDeployed/resync) asked for sign-in sessions: JSON for the shared `Auth` module on both targets, two functions on the server builder and a new Dream library, with the interfaces given in the request. Both agents passed the hidden suite. The plain agent took 246 s and the agent with the CLI 307 s. That is one pair, so it says nothing reliable about speed, but the [traces](resync-sessions/README.md#pilot) show where the time went.

- **94% of each run was the model working**: 230 s and 288 s, against 6 s and 7 s in tools. A turn cost 6 to 7 s, and there were 37 and 41 of them. On a task like this the CLI can only save time by removing turns.
- **The agent with the CLI used it twice in 49 calls**: `./ocai help`, then `brief` on the package together with `show Server_builder`. After that it read the same files and searched the same installed sources as the plain agent. Each made 15 calls before its first edit.
- **The generated summary in `AGENTS.md` was 3.8 KB of directory totals and the root Dune file.** It named no interface and nothing the project is built from.
- **Only 19 of the 409 sources have an interface file**, and the JSON library both agents needed ships no `.mli`. `map` and `show` had nothing to say about either. The agents read implementations instead: Dream's session code, `StoreJson.re` and the sources of two JSON libraries.

Writing the feature by hand first, I also designed its interface against the wrong convention: string codecs named `to_json` and `of_json`, in a project where those names mean `[@deriving json]` codecs on `Melange_json.t`. 32 Dune stanzas use that preprocessor on one target or the other. Nothing in the summary pointed to it, and the pilot ran on that first interface.

**Change:** three additions, all for trees where interfaces are rare.

- Above 200 sources `brief`, and so the `sync` block, prints the libraries and preprocessors named in the Dune files with the number of stanzas using each, then the interfaces by symbol within half the budget. Twin directories that give a module the same symbols share a line. The root Dune files are listed, no longer printed. For Resync this is 5.3 KB and begins `melange.js 34, server-reason-react.js 23, yojson 19, melange-json-native 17`.
- `show` falls back to the compiled interface when a module has no interface file. It finds the `.cmi` in Dune's object directories after a build, or in an installed library's directory, reads it with the compiler's `Cmi_format` and prints it with the printer `ocamlc -i` uses. The output says it was inferred and names the file. In Resync the 44.7 KB `middleware.ml` shows as 7.5 KB and the 41 KB router as 13.7 KB, each in about 60 ms, and `./ocai show Melange_json "$(ocamlfind query melange-json-native)"` answers for the library without an `.mli`. A module built for two targets is ambiguous until the directory says which.
- The `sync` block of a large tree says to run `brief` on the directory to change and `show` for modules that are only called.

`dune test test` covers these in `brief.t`, `sync.t` and `inferred.t`. An inferred signature has no documentation and is as current as the last build.

**Result:** the planned check was four pairs from the frozen change, alternating which arm ran first, on the [second version of the task](resync-sessions/README.md#task), reported whatever the outcome. In that [run](resync-sessions/README.md#result) all eight submissions passed, and the agent with the CLI finished first in every pair, by 2.7, 3.6, 19.4 and 28.1 s: a median 11.5 s on a task of about 190 s (1.069×). Four results in one direction happen by chance one time in eight, and two of the margins are within what two runs of one arm differ by, so this is a small effect and not yet a firm one.

The agents now used the CLI as intended. Each opened with `brief` on the two directories it would change, then `show` on Dream's installed interface, and all four read the inferred signature of `Melange_json`. They made a median 11.5 calls before the first edit against 15.5, and started editing 7 s sooner. After that the arms did the same work. Both still opened Dream's implementation three to six times a session, because its interface does not say how a session call fails without the middleware. About 93% of each session was the model working, which the CLI does not touch.

The lint missed something here. Six agents declared the codecs by putting `[@deriving json]` on the types in the interface. The lint reads syntax before preprocessing, so values a deriver adds are invisible to it and their missing documentation went unreported.

### What that run showed about `show` and the lint

The four agents with the CLI ran 29 `show` commands and cut the output of 23 down with `head`, `cut`, `grep` or `tail`. For seven of Dream's session declarations it printed 3,582 bytes in 21 lines, one of them 1,162 characters long. The OCaml printer turns a documentation comment into an `[@@ocaml.doc "..."]` attribute on one line with escaped newlines, and an agent that keeps the first 130 characters of each line throws most of it away.

**Change:** `show` now prints OCaml declarations as written, as it already did for Reason. The parser attaches a documentation comment as an attribute with its own location, so each declaration is widened to cover the comments before, after and inside it, and a comment the parser gives to two neighbours is printed once. The same seven declarations take 3,097 bytes and no line is longer than 148 characters.

The lint now reports a type in an interface that carries `[@@deriving ...]` and has no documentation. The values a deriver adds are written nowhere, so the type's comment is the one place to describe them. `dune test test` covers both in `written.t`, `lint.t` and `reason.t`.

**Result:** the planned check was four more pairs on the same task from the frozen change, alternating which arm ran first, reported whatever the outcome. In that [second run](resync-sessions/README.md#second-run-declarations-as-written) all eight submissions passed and the agent with the CLI finished first in every pair again, by 17.0, 18.2, 27.2 and 70.9 s: a median 22.7 s on a task of about 230 s (1.112×). The largest margin owes about 26 s to a plain agent that made its edits one per turn. Over both runs the CLI arm was ahead in eight pairs of eight, by a median 18.8 s (1.102×).

The run does not show that printing as written made agents faster. No agent cut `show` output by columns any more, where 4 of 29 commands had; agents still cut it by lines, 26 of 34 commands against 23 of 29. The lint's new rule reported the derived types in six of the eight submissions. No agent ran the lint.

[Splitting each session by what the model was producing](resync-sessions/README.md#where-the-time-goes) puts the gain in proportion. About half of a session is the model writing the feature, and about 30% is reading and searching, the only share a lookup tool works on. Without any lookups at all the task would be about 1.4 to 1.5× faster; the CLI measured 1.07 to 1.11×.

### What the second run showed: a wrong name cost a whole batch

Across both runs the eight agents with the CLI asked `show` for 156 names and asked for 27 of them twice. Two defects account for 24 of those, and a third left a query unanswered.

- **One wrong name failed a whole batch: 21 of the 27.** In three of the eight sessions an agent guessed `Dream.session` among 3 to 12 names. `show` printed the error and nothing else, so the agent sent the batch again with the name corrected.
- **A name in a recursive group of types printed the whole group: 3 of the 27.** `Dream.request` is one line of a group that is 131 lines as written. An agent that asked for five names and kept the first 70 lines saw one of them and asked for the others again. This is a cost of printing declarations as written: the same answer was 39 long lines before.
- **A name behind an `include` did not exist.** `Alcotest.check`, `run` and `test_case` reach the interface through an `include`, and `show` reads syntax. The agent went on without them.

**Change:**

- A query that names nothing is reported first and the command still fails, but the other queries are answered. The message lists the names it could have meant: `ocai: unknown symbol: Dream.session. Close names in Dream: session_field, set_session_field, …`. The error comes before any answer, so output cut short with `head` cannot look complete.
- Of a recursive group of types `show` prints the members asked for, each as written, in OCaml and in Reason. `Dream.request` is now 3 lines.
- A name the interface does not write is looked up in the compiled interface, which holds what an `include` or a deriver adds. The answer says where it came from. Like every inferred signature it has no documentation and is as current as the last build.

Two sources shaped the first point. [Anthropic's notes on writing tools for agents](https://www.anthropic.com/engineering/writing-tools-for-agents) ask for error responses that say what to do next, and for responses that survive being cut. The [OCaml manual](https://ocaml.org/manual/5.3/doccomments.html) gives the rules by which the parser attaches a documentation comment, including one comment to two neighbours.

`dune test test` covers these in `interfaces.t`, `written.t`, `inferred.t` and `reason.t`. Run again on the same installed libraries, the seven commands that failed or were cut short in the sessions now answer. The 11-name batch prints its ten declarations after the error. The five-name batch with `Dream.request` is 38 lines where it was 156. `Alcotest.check` comes from the compiled interface. On a submission that derives its codecs in the interface, `show Auth.user_to_json` prints `val user_to_json : user -> Yojson.Basic.t` where it said unknown symbol.

**Not measured.** These change what happens after a wrong guess, which cost one extra call in about half the sessions. On this task that is a few seconds, and four pairs cannot resolve a difference that small.

### The same build error in 14 of 16 sessions

Reading the 16 sessions of the two runs for what the agents wrote, not what they read, showed one build error in 14 of them: `Unbound value string_of_json`, in both `Auth` files, right after the agent put `[@deriving json]` on a record. Six of the eight plain agents hit it and all eight with the CLI. Each then looked the convention up, with `rg 'open Melange_json'` or by reading a demo's model, added `open Melange_json.Primitives` to both files and built again: a failed build, a lookup and two edits.

The summary named `melange-json.ppx` among the preprocessors. It did not say how the project uses it. That is the same gap as the [pilot's](#a-feature-in-a-real-project-the-summary-named-no-convention-and-most-code-had-no-interface), one step further in.

This is not peculiar to one library. A deriver calls converters for the primitive types and expects them in scope. [melange-json](https://ocaml.org/p/melange-json-native/2.0.0/doc/README.html) asks for `open Melange_json.Primitives`, and [ppx_yojson_conv](https://github.com/janestreet/ppx_yojson_conv) for `open Ppx_yojson_conv_lib.Yojson_conv.Primitives`, as the [OCaml cookbook](https://ocaml.org/cookbook/deserialise-from-json/ppx_yojson_conv) shows.

**Change:** `brief`, and so the `sync` block, names the derivers the sources use, the number of files using each and what at least half of those files open. For Resync the line is `Derivers in use: json in 10 files, 9 of which open Melange_json.Primitives; jsConverter in 1 file. A file that derives usually needs the same open.` It is counted from the text of every source, so a deriver named in a comment counts too; the whole brief of Resync's 392 sources still takes 130 ms. `dune test test` covers it in `derivers.t`.

**Result:** the planned check was four pairs from the frozen change, alternating which arm ran first, reported whatever the outcome, with the error as the sharper measure: how many sessions of each arm still fail a build on an unbound converter. The run also carried the `show` changes above, which cannot be separated from it, and the design came from traces of this same task.

In that [third run](resync-sessions/README.md#third-run-what-the-projects-derivers-need) all eight submissions passed, and the error went where the line was read. All four sessions with the CLI opened the primitives in their first edit of both files and none failed a build on an unbound converter, where all eight had in the first two runs. Three of the four plain sessions still failed it.

The times do not show it. The agent with the CLI finished first in one pair of four, with differences of −17.1, −9.6, −2.6 and 31.8 s: a median 6.1 s longer (0.974×). It started editing sooner and read less in every pair, as before, and then spent more time writing in every pair, much of it on tests of its own. Over the three runs the CLI arm was ahead in 9 pairs of 12, by a median 17.6 s (1.082×).

**What this run corrected.** After two runs the CLI arm looked 19 s faster, and part of that was a difference in writing that nothing in the traces explained. The third run reversed it, so that part was chance. [What repeats](resync-sessions/README.md#where-the-time-goes) is about 10 s less reading and searching, in 11 pairs of 12. The differences between pairs have a standard deviation of 23 s, so four pairs cannot measure a change worth 10 to 15 s. A change of that size is checked by what it is for, here the build error, and the time is reported with it.

### Agents printed the generated code by hand, and guessed its path

The task fixes the JSON on both builds: a user is an object, a state is a tagged array, a decoder ignores other fields and raises for another shape. Whether `[@deriving json]` does that is in no interface. So the agents went into the deriver. In each of the three runs a session made a median 5.5 to 6 calls into its sources without the CLI and 4 to 4.5 with it, most of them an `rg` over a file of the preprocessor.

Five of the 24 sessions did something better. They printed what the deriver had generated, with `ocamlc -dsource -stop-after parsing` on a tree Dune keeps in its build directory. The generated code answers the question directly: for `auth_state` on the Melange build it tests for an array, reads the tag, and raises `expected ["Authenticated", _] or ["Anonymous"]` for anything else. But the agent has to know that the tree exists and where. Three of the five first guessed a wrong path for the Melange build, which Dune keeps in a hidden `.melange_src` directory under the name of the Reason source.

Dune has a command for this, [`dune describe pp`](https://dune.readthedocs.io/en/stable/reference/cli.html). In Resync it prints the native `Auth.ml` in 105 ms, and for the Reason source of the Melange build it stops with an internal error (Dune 3.25.0). Dune's maintainers have noted that it [already stores the output of preprocessing](https://github.com/ocaml/dune/issues/4470) for every library.

**Change:** `./ocai expand FILE [TYPE]` reads that stored tree. Without a type it lists the generated values by type, such as `user: user_of_json, user_to_json`. With one it prints the generated code, without the bindings a deriver adds only to silence warnings. It works for OCaml and Reason sources of native and Melange libraries and for types inside modules. It says when the source is newer than the build, and it names the reason when there is no tree. The `Derivers in use` line of the summary now ends with `To see how a deriver encodes a type, build and run ./ocai expand FILE TYPE: it prints the generated code.` `dune test test` covers it in `expand.t`. On Resync it was checked against both `Auth` builds with the project's compiler, and on a fixture against libraries with `(include_subdirs ...)`.

It answers after a build, not before one. What an agent wants to know before writing, such as the name of the attribute that lets a decoder ignore unknown fields, is still in the deriver's sources or its documentation.

**Result:** the planned check was four pairs from the frozen change, alternating which arm ran first, reported whatever the outcome. The [third run](#the-same-build-error-in-14-of-16-sessions) had shown that four pairs cannot measure a change of this size in the times, so the measures were set beforehand: whether the sessions with the CLI call `expand` at all, whether any still prints generated code by hand, and the calls into the deriver's sources in each arm. In that [fourth run](resync-sessions/README.md#fourth-run-the-code-behind-a-name-and-what-a-deriver-generated) all eight submissions passed.

- Every session with the CLI called `expand`, 3 to 5 times, starting right after the first build of the codecs.
- None of them went back into the deriver's sources after its first edit. All four plain sessions did, and so had 9 of the 12 sessions with the CLI in the earlier runs.
- No session of either arm printed generated code by hand.
- Before the first edit nothing changed, as expected: three of the four still searched the preprocessor for the attribute that lets a decoder ignore unknown fields. Over a whole session they made a median 3 calls into the deriver's sources, against 4.5 without the CLI.

The times do not show it; they are with the result for `source` below.

### Two calls for every definition an interface leaves out

Dream's interface does not say what a session call does when the session middleware is missing, or in which order `scope` applies its middlewares. The task needs both. So every one of the first 16 sessions went into Dream's `server/session.ml` and 15 into `server/router.ml`, with a search, a read or both. Of their 43 reads of those two files, 42 were of a part of the file, after an `rg` for a definition such as `invalidate`, `getter` or `let scope`. That is two calls, often two turns, for each thing the agent wanted to know. `show` does not help: it prints what the interface says.

**Change:** `./ocai source NAME[,NAME...] [DIR]` prints the definitions of names as written, with file and line, from the implementations under DIR, which can be an installed library's directory. A name bound in several modules is printed for each, `Module.name` limits the search to one file, a name that is not defined is reported first while the others are answered, and a file that does not parse is skipped. For Dream, `./ocai source invalidate_session,session_field,set_session_field,origin_referrer_check "$(ocamlfind query dream)"` answers in 48 ms with 76 lines: the forwarding definitions in `dream.ml`, the ones behind them in `server/session.ml`, and the whole origin check. The summary's lead paragraph now mentions the command. `dune test test` covers it in `source.t`.

**Result:** in the [same four pairs](resync-sessions/README.md#fourth-run-the-code-behind-a-name-and-what-a-deriver-generated) every session with the CLI called `source`, 2 to 6 times. It replaced the searches and not the reading. The sessions with the CLI searched Dream's sources with `rg` or `grep` a median 1.5 times, against 6.5 without the CLI and 4 to 6 with it in the earlier runs. They read library sources a median 3.5 times against 4, as before: mostly stretches of 120 to 160 lines around the definitions it had printed. A definition says what one call does. The agents also wanted to see how the session back ends fit together, and read for that.

Neither command shows in the times. The agent with the CLI finished first in one pair of four, a median 14.9 s behind (0.932×). Reading and searching was shorter with the CLI in three pairs of four. Reading and building together, where a build followed by `expand` is counted, was shorter in one. Two things moved the times more than either command: one plain agent submitted no tests of its own and finished 81 s ahead of its partner, and the model answered two of the sessions with the CLI 13% and 17% more slowly than their partners.

Over the four runs the CLI arm was ahead in 10 pairs of 16, by a median 10.3 s (1.049×), which is [not distinguishable from chance](resync-sessions/README.md#all-runs-together). What repeats is less reading and searching, in 14 pairs of 16.

### What the fourth run showed: a name in the library next door

In one of the four sessions the agent asked `source` for three of Dream's definitions under the directory of `dream-pure`. Dream installs as three directories, and the definitions are in `dream`. `source` answered `no definition of ...` three times, and the agent went back to `rg` and to reading two files.

**Change:** a name that is not defined under an installed library's directory is looked up in the directories next to it whose names begin alike, here `dream` and `dream-httpaf`, and the answer says that it came from there. The same command now prints the three definitions in 52 ms. Only an absolute DIR is treated this way, so a search of the project stays in the directory given. `dune test test` covers it in `source.t`.

**Not measured.** It changes what happens after a wrong guess, which one session of four made.

### An eighth of every session went into typing out the request

Splitting the writing by kind of file showed a cost that no CLI command touches. The request spells out one interface in full and two signatures of another, documentation included, and every agent typed them into files: 20.3 to 31.9 s in each of the 32 sessions of the four runs, a median 26.9 s or 12.6% of a session. It is the same in both arms.

**Change:** the [workflow skill](../skills/ocai/SKILL.md) now says to hand over an interface as a file in the tree and to name the file in the request.

**Not measured.** It would change the task of this comparison for both arms.

### What the author's own checks missed

Before the pull request I had reviewed the feature myself and made 25 hand-made mutations of it, each caught by a test. A reviewer in a clean context then read the same ten commits in under three minutes and found six things to change:

- session answers without a cache policy;
- default ports compared as different origins;
- a session table whose expiry column loses precision in PostgreSQL;
- client calls whose answers could cross and leave the wrong user in the page;
- two limits of Dream's session stores that the guide did not state.

I checked each one before acting on it, and each was real. None is a defect a mutation could reveal: a mutation tests the tests against the code that exists, not against what is missing.

**Change:** the [usage skill](../skills/ocai/SKILL.md) now asks for a read by someone who has not seen the work before a feature is handed off. The review and the four commits it led to are on [the pull request](https://github.com/SoftwareDeployed/resync/pull/43#issuecomment-8177288463).

### Updating an installed copy

Every change above had to reach the Resync checkout, and each time `bootstrap` refused: it never replaced a file that differed, so the only way to update was to delete the installed copy first. It now records the digest of each file it writes in `.agents/skills/ocai/.installed`. On a later run a file that still has its recorded digest is replaced by the new version, written in full beside the old one and then renamed over it. A file that was edited, or that no record covers, still stops the run before anything changes, and the message says what to remove. `sh scripts/test-bootstrap.sh` covers an update of the skill and of the launcher, a local edit, and a copy installed before records existed. This did not go through the paired run: it changes setup, not what an agent does.

## Installing into a real project: newer compilers, Reason and a large tree

The first run of the installed CLI in [Resync](https://github.com/SoftwareDeployed/resync), a Reason and OCaml 5.5.2 monorepo of 409 sources, failed in three ways.

- **It did not build.** `bin/ocai.ml` matched on `Longident.Ldot (path, name)`, whose fields carry locations since OCaml 5.4. The lint now prints identifiers with `Pprintast.longident` instead of taking them apart, which is the same on every release.
- **It ignored most of the code.** Only `.ml` and `.mli` counted as sources, and 183 of the files are `.re`. Reason files are now read alike: `.rei` is an interface and `.re` an implementation. `brief` prints them as text. `map`, `show` and `lint` take the syntax tree from `refmt --print binary` through `Pparse.read_ast`, the same route Dune uses for the [Reason dialect](https://dune.readthedocs.io/en/stable/reference/dune-project/dialect.html). `show` prints Reason declarations as written, using refmt's item locations, which cover the documentation comment. The edge marker in Reason is `[@ocai.edge];`.
- **The root summary was 24.7 KB.** It walked `vendor/`, which the root `(dirs packages demos)` excludes from the build, and listed 130 directories and hundreds of omitted files. `brief` now skips what Dune's `(dirs ...)`, `(data_only_dirs ...)` and `(vendored_dirs ...)` exclude. Above 200 sources it prints totals two levels down with only that directory's own Dune files, and omitted files are counted, not listed. The same summary is now 3.3 KB.

`sh scripts/test-cli-compat.sh` builds the installed copy and runs its Cram tests with whatever toolchain is on `PATH`; CI runs it on OCaml 5.4.1 and 5.5.2, and it passed locally on 5.5.2 with Reason 3.18.0. `dune test test` covers Reason, the Dune directory rules and the large-tree form.

Still open: `type`, `definition`, `refs` and `holes` need an `ocamlmerlin` binary, which that project's switch does not have. Twin `js/` and `native/` directories define the same module twice, so `show Auth` needs a directory; in a batch the other queries are [now still answered](#what-the-second-run-showed-a-wrong-name-cost-a-whole-batch). Upgrading an installed copy meant deleting it first, because `bootstrap` refused to replace changed files; it [now updates in place](#updating-an-installed-copy). The dune reader understands plain and quoted names, `:standard` and `\` exclusions; other forms keep every directory. Its first version took `(dirs "src")` literally and hid 62 files until a second look at the totals.

## Invoice reconciliation: a library pays only when the agent need not look it up

Three diagnostic setups with the plain agent, all answers passing 48/48, showed what the task's two helper modules are worth. With no helpers the agent wrote the CSV and money handling itself: no lookups, 20.6 s of writing, 21.1 s in total and 3,512 bytes. With the helpers it read them in two turns (7.1 s) and wrote for 14.9 s: 22.0 s and 2,699 bytes. The helpers cut writing by 28% but cost more to discover than they saved. With the `./ocai brief` output placed in the request the total fell to 18.7 s. One turn remained, because every agent opened `feed.ml` and `money.ml`: the interfaces did not say how the readers behave or fail.

Stock Dune already gives the fast loop at this size (84 OCaml files): 71 ms to type-check after an edit, about 0.4 s to rerun only the affected test, a five-line type error and a shrunk property-test failure. A syntax dialect did not help either: in Reason syntax the same agent passed 4 of 4 but took 26.8 s against 21.9 s, wrote 24% more tokens, and once spent three extra turns checking its own syntax with `refmt`.

**Change:** two commands make the library reach the agent without a lookup. `./ocai sync` writes the `brief` into a generated block in [`AGENTS.md`](https://agents.md/), where harnesses load it up front, and `--check` (also run by the installed `./ocai verify`) fails when it is stale. `./ocai lint` checks that interfaces are sufficient on their own: every public value documented, a value that can raise saying so (odoc's [`@raise`](https://ocaml.org/p/odoc/latest/doc/odoc_for_authors.html) or plain prose), and no direct use of the file system, clock, randomness or standard streams behind an interface unless the module is marked `[@@@ocai.edge]`. The generated block states whether the lint is clean, so an agent knows when to trust an interface. On the original starter the lint reports exactly the gaps that sent agents into the implementations.

The lint is syntactic and per module. It follows helpers in the same file, not calls into other modules, and a local name that shadows a listed function is a false positive. Existing linters such as [zanuda](https://github.com/Kakadu/zanuda) work on a fully compiled project and do not check these rules ([survey](https://sim642.eu/blog/2024/05/01/ocaml-linting)). `dune test test` covers both commands and `sh scripts/test-bootstrap.sh` an installed copy.

The benchmark now starts both arms from a [documented copy](reconcile/documented) of the starter that passes the lint. Its modules differ from the original only in comments and the edge marker. The enhanced arm's request carries the generated `AGENTS.md`, standing in for a harness that loads it. Earlier runs stay replayable against the original starter and their own instructions.

Replaying the task before freezing the change, two enhanced sessions each made no call and finished in 17.1 s and 17.2 s, both passing 48/48.

**Result:** the planned check was one four-pair run from the frozen change with the unchanged task, acceptance cases, model, seed and limit, reported whatever the outcome. In that [matched run](reconcile/README.md#summary-delivered-up-front) the enhanced agent finished a median 5.95 s sooner (1.295×). In three pairs it made no call and was 5.2–7.1 s faster. In the fourth it ran `./ocai show` anyway and was 3.9 s slower, so the summary does not always stop a lookup. Both arms started from the documented starter, so absolute times are not comparable with earlier runs. This repository's own `example` and `demos` interfaces still have lint findings; they are trial inputs or older code and were left as they are.

## Invoice reconciliation: discovery took extra model turns

In all four [paired runs](reconcile/README.md#measured-results) the enhanced agents reached a working program a median 1.3–3.4 s later. Timestamped Pi events for two diagnostic pairs (all four answers passed 48/48) showed where. The plain agent used three model turns: `ls`, one parallel batch of six reads, then the program. The enhanced agent used four or five: read the skill, run `map` and `show`, then go back for `dune`, a listing or the implementations. Each of those turns cost 1.2–4.3 s of model time, even when the action took 5 ms to run. Writing the program took about 15 s in both arms, and the cold lookup itself 0.55–0.60 s.

Cached-token totals put 16 of 17 saved plain attempts at three turns (median handoff 23.5 s). Enhanced attempts took a median 25.4 s with four turns (6 runs) and 27.0 s with five (9 runs). The lookup replaced two `.mli` reads that cost the plain agent nothing extra, and the skill had to be read before the CLI could be used.

**Change:** `./ocai brief [DIR]` lists the sources with sizes and prints the Dune files, interfaces and modules without an interface in one call, up to 8 KB. Interfaces over the budget are summarized by symbol. Implementations behind an interface are listed, not printed. The [usage skill](../consumer/SKILL.md)'s description now names this first command, so an agent with skill discovery has it before opening the file. For that run the benchmark's [enhanced request](reconcile/common.ml) carried the same two lines instead of asking the agent to read the skill. Earlier runs are still replayed against the instructions they received.

[Dune's `describe workspace`](https://dune.readthedocs.io/en/stable/reference/cli.html) already reports modules and artifact paths (28 ms and 1,085 bytes for this starter) but prints neither stanzas nor interfaces. The budgeted digest follows [Aider's repository map](https://aider.chat/docs/repomap.html). `dune test test` covers links, hidden and build directories, the budget and the 200-file listing limit. `sh scripts/test-bootstrap.sh` covers an installed copy. Replaying the task before freezing the change, two enhanced sessions each used two turns: `./ocai brief`, then the program. They finished in 18.1 s and 19.6 s and passed 48/48.

**Result:** the planned check was one four-pair run from the frozen change with the unchanged task, starter, acceptance cases, model, seed and limit, reported whatever the outcome. In that [matched run](reconcile/README.md#starting-from-one-call) the enhanced agent made one call per attempt and finished a median 2.76 s sooner (1.128×), faster in all four pairs. This confirms the fix on the task it was diagnosed on. Four pairs on one small starter do not show a general speedup, and about 15 s of each attempt is the model writing the program. `brief` still pays the cold parser build (0.5–0.7 s here), and `show` still reprints doc comments as attributes (915 bytes for 618 bytes of interface here).

## Removing the interpreter dependency

Blocking the Python executable used to break both installation and benchmark startup. The [installer](../bin/bootstrap.ml) and [Merlin adapter](../bin/merlin_query.ml) now build as OCaml bytecode. Only the adapter needs Yojson. When forwarding a saved source file to Merlin, reset the file descriptor with [Unix.lseek](https://ocaml.org/manual/5.3/api/Unix.html): seeking inside a buffered channel left the inherited descriptor at EOF. The bootstrap test covers a project path with spaces, byte columns, CRLF, conflicts and all four queries with both interpreter names blocked.

The [OCaml benchmark](reconcile/README.md#replay-saved-results) uses [Mtime](https://erratique.ch/software/mtime/doc/Mtime_clock/index.html) for elapsed time, [Unix](https://ocaml.org/manual/5.3/api/Unix.html) for child process groups and [Digestif](https://ocaml.org/p/digestif/latest/doc/README.html) for SHA-256. Compare the exact same 48 CSV input pairs and expected reports with `./ocai benchmark test`. Replaying a program confirms correctness, not a change in prompt-to-completion time.

## Invoice reconciliation: replaying the full comparison

The initial archive had four timing pairs but only the two sources from pair 2. The six other submissions were recovered from the original run and matched their recorded hashes. [Replay](reconcile/replay.ml) checks every entry before compiling in fresh directories with the [Dune build cache disabled](https://dune.readthedocs.io/en/stable/reference/caches.html). Run `./ocai benchmark replay` to verify the 384 reports and recompute the paired statistics. This cannot reproduce past model latency; use `./ocai benchmark run --help` for new trials.

## Invoice reconciliation: cold interface lookups

In the [paired runs](reconcile/README.md#measured-results), the enhanced agents made 23 calls against 28 for plain OCaml but were slower before compilation. The two supplied interfaces total 618 bytes; the original usage skill alone was 1,920 bytes, compared with 696 bytes after the change below. The skill and the required lookups add context even when the task already names both modules.

After grading, we timed `./ocai map`, `./ocai show Feed` and `./ocai show Money` in five freshly bootstrapped copies of [the starter](reconcile/starter). With OCaml 5.3.0, Dune 3.25.0 and [shared caching disabled](https://dune.readthedocs.io/en/stable/reference/caches.html), the median for all three commands was 0.762 s cold and 0.113 s on immediate repeat. The first [`dune exec`](https://manpages.debian.org/testing/ocaml-dune/dune-exec.1.en.html) builds the parser. These separate measurements cannot explain the whole 3.35 s gap. A useful next comparison is optional, targeted lookup versus mandatory discovery on a larger codebase. Don't prebuild one side or change the rules mid-pair.

### Batching the lookups

The installed CLI now uses [Dune's bytecode target](https://dune.readthedocs.io/en/stable/reference/dune/executable.html) to avoid a cold native link. `./ocai map && ./ocai show Feed,Money` inspects both [module interfaces](https://ocaml.org/docs/modules) in one shell call. The [shorter usage skill](../consumer/SKILL.md) points to help for less common operations, following [progressive disclosure](https://agentskills.io/specification.md). Bootstrap still builds nothing in advance. The repository CLI retains the native executable.

In six alternating cold pairs against [db2fc57](https://github.com/SoftwareDeployed/ocaml-ai-experiment/tree/db2fc57), the old three calls took a median 1.200 s and the new two took 0.811 s on the same starter. The median paired speedup for lookup was 1.51×. The declarations matched byte for byte after removing the new source labels. These are **lookup times**, not agent completion times; compare within this run rather than against the earlier five samples. `./ocai verify` checks batch output and atomic failure. `./ocai selftest` checks that the installed CLI builds only the bytecode parser, not the application.

We then [repeated four pairs](reconcile/README.md#after-batching-interface-lookups) with the same model, prompt, seed, timeout, runner and grader. The enhanced agents made 18 calls instead of 23 in the original run, but the median paired penalty was effectively unchanged (3.34 s versus 3.35 s). This result does not support spending more effort on parser startup alone. To regrade the second run: `./ocai benchmark replay experiments/reconcile/batched`.

### Check every agent starts clean

The earlier runner started fresh Pi processes but discarded the [session headers](https://docs.pi.dev/latest/json). A successful CLI call did not by itself show that no history was carried over. The [session audit](reconcile/README.md#clean-child-sessions) checks the directory, absence of a parent, unique session IDs, system sections, tools and exact initial prompt. Offline tests cover a fork, repeated ID, extra user turn, wrong project, changed prompt and injected skill. Verify with `./ocai benchmark test`. This tests the observed Pi protocol, not filesystem isolation.

## WebAssembly pilot: look up a module, not a library

Both enhanced agents ran `./ocai show Transit demos/core` and got `unknown module`. The [Dune library](https://dune.readthedocs.io/en/latest/reference/dune/library.html) is named `transit`, but `(wrapped false)` exposes Network, Router and Trip directly in the trial. On the frozen snapshot, `ocamlobjinfo` confirmed those three units. `./ocai map demos/core` listed them and `./ocai show Router.shortest demos/core` returned the signature. Both skills now point agents to names from `map`. The bootstrap regression checks an unwrapped library whose name differs from its module.

For independent grading inside another project, use `dune build --root . demos/core/transit.cma`. [Dune’s default workspace discovery](https://dune.readthedocs.io/en/stable/usage.html) put the first grader’s build products in the parent workspace. With the explicit root, all three timed builds reproduced byte for byte. This was an operator issue outside the timers.

## Switchyard pilot: verify standard-library names before writing code

Both [connection-board submissions](README.md#switchyard-pilot-build-a-command-from-the-same-prompt) initially failed on `In_channel.iter_lines`. OCaml 5.3's [In_channel](https://ocaml.org/manual/5.3/api/In_channel.html) provides `input_line` and `fold_lines`, not `iter_lines`. The existing `show` command accepts the installed library directory from [`ocamlc -where`](https://ocaml.org/manual/5.3/comp.html). Both skills now show how to check that interface. On 5.3.0, `./ocai show In_channel.input_line "$(ocamlc -where)"` returned `t -> string option` in both the checkout and a fresh installation; querying `iter_lines` failed as expected. The bootstrap test now checks the installed lookup. Its effect on task time is unmeasured.

## Installing the workflow in other projects

Copying the development tree brought in project-specific tasks and instructions, including instructions to change the tools during ordinary work. `./ocai bootstrap PROJECT` now copies an explicit file list and a [usage-only skill](../consumer/SKILL.md). The parser builds in the skill's own [Dune root](https://manpages.debian.org/testing/ocaml-dune/dune-exec.1.en.html), under a [normally ignored directory](https://dune.readthedocs.io/en/stable/reference/dune/dirs.html). See the [Agent Skills directory format](https://agentskills.io/specification). `sh scripts/test-bootstrap.sh` verified project-relative queries, repeat installation, conflict handling and isolated trial setup on Dune 3.25.0. The parser still requires OCaml 5.3.

## Switchyard: Apple artifacts and launch checks

Both the outer and inner ZIPs in the original macOS download passed CRC checks, but GitHub wrapped the signed app archive in another `macOS.zip`. Use [single-file uploads](https://github.blog/changelog/2026-02-26-github-actions-now-supports-uploading-and-downloading-non-zipped-artifacts/) with `archive: false` and verify the extracted bundle, including execute permissions. This does not change old artifacts.

A Mac launching an iOS simulator app directly aborts in `dyld` before OCaml starts. The original artifact's Mach-O platform was 7 (`iOS Simulator`), not macOS. Use [Xcode Simulator](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) via `sh demos/apple/simulator.sh PATH`. Check the actual controls on each platform, not just compilation: the Apple workflow requires a successful `--smoke-test` before uploading an app. Linux-side CLI mocks can check archive handling and invocation, not the UI.

### Finding the simulator window

`open -a Simulator` can fail even with full Xcode. Xcode 27 uses [Device Hub](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub) instead. The launcher now resolves the app inside the [selected Xcode](https://developer.apple.com/documentation/xcode/configuring-command-line-tools-settings), boots an iPhone with [simctl](https://developer.apple.com/documentation/xcode/interacting-with-devices-using-the-command-line), and opens Device Hub or the earlier Simulator. `sh scripts/test-simulator.sh` reproduces the missing name lookup and checks both layouts with mock commands. To check a real Mac without installing the demo, run `sh demos/apple/simulator.sh --open`. The [preview workflow](../.github/workflows/preview.yml) tests the published ZIPs on the hosted runner's Xcode version, not both versions.

### Checking a short-lived simulator process

On [Xcode 27.1](https://github.com/SoftwareDeployed/ocaml-ai-experiment/actions/runs/51846068971/attempts/1) the released app opened normally, but the separate `simctl launch --console` smoke test returned a PID without the app's success line. A PID alone doesn't distinguish a completed test from a crash. [Apple's simctl guide](https://developer.apple.com/documentation/xcode/interacting-with-devices-using-the-command-line) points to `xcrun simctl help`; see `xcrun simctl help launch` for stdout and stderr redirection.

Redirecting `--stdout` to a file on the Mac also [returned a PID but no file](https://github.com/SoftwareDeployed/ocaml-ai-experiment/actions/runs/51851893514). `sh demos/apple/simulator.sh --smoke-test` now relaunches the installed copy using the [blocking console](https://developer.apple.com/videos/play/wwdc2019/418/?time=1566): `--console-pty` for Device Hub and `--console` for earlier Simulator. The launcher normalizes terminal line endings and requires both a single PID and the exact success line from [the native controls test](../demos/apple/Switchyard.m). `sh scripts/test-simulator.sh` rejects PID-only output, a near match and a failed launch even if it printed the marker. A screenshot alone can't verify the controls.

## Switchyard: missing callers in Merlin

`./ocai refs` on `Switchyard.tap` originally found neither app entry point. The native callback was compiled by a separate shell script and the Wasm executable is enabled only in the `demos` profile. Dune's [project index](https://dune.readthedocs.io/en/stable/reference/aliases/ocaml-index.html) indexes build targets, not every source on disk. See [executable settings](https://dune.readthedocs.io/en/stable/reference/dune/executable.html) and `dune build --help` for `enabled_if` and `DUNE_PROFILE`.

**Fix:** give the native entry a Dune stanza, run cross-target queries under `DUNE_PROFILE=demos`, and check both callers with `./ocai selftest`. Verified on OCaml 5.3.0, Dune 3.25.0, Merlin and ocaml-index 5.6-503. The default profile still omits the optional browser bridge. The C and Objective-C hosts look up callbacks by string; check them separately with `rg 'switchyard_(frame|window)' demos`. The Apple entry now uses `Apple_screen.view` rather than pixel taps.

## Switchyard: Android partial linking

The [Android cross-compiler](https://github.com/ocaml-cross/opam-cross-android/tree/386b2b24b105188cb7b1ec7e82ef357a999626e2) built all OCaml modules but `-output-obj` failed at startup linking. `ocamlfind -toolchain android ocamlopt -config` showed `native_pack_linker: false -r -o`. The fix was to use `-output-complete-obj` with a `.so` output and the C adapter object, letting the cross-compiler link its matching runtime directly. See [OCaml's native compiler options](https://ocaml.org/manual/5.4/native.html).

**Replay:** `./ocai demo android` built a signed, aligned APK with OCaml 5.4.1 and NDK r29. Its AArch64 library exports the NativeActivity entry point, OCaml startup and `Switchyard` functions. There is no `classes.dex`. These checks verify packaging only.

**Runtime check:** The [preview APK](https://github.com/SoftwareDeployed/ocaml-ai-experiment/releases/tag/switchyard-preview-076de88) installed byte for byte on an ARM64 Android 8.0 emulator. With no KVM, [software emulation](https://developer.android.com/studio/run/emulator-commandline) was slow. An Android System UI dialog obscured the first capture even though `am start -W` reported success. Check `adb shell dumpsys window windows` for the focused activity before comparing `adb exec-out screencap -p` with `Switchyard.render`. On the 360 × 648 display, the centered 360 × 600 image matched every pixel at launch and after seven taps, including both station pickers and the step-free toggle. A cold restart reset the 14-minute trip to 12 minutes. This was not a physical phone test.

## Resync: what an agent writes

Four runs on Resync had made lookups faster and the sessions barely shorter. [A session's time is what the model writes](output-tokens/README.md): a median 32 s per 1,000 output tokens. Counting where those tokens go showed that code is a third of them, that 31% is the packaging of tool calls, with a further tenth not accounted for, and that 11% is documentation the request already contained.

**Change:** `./ocai tokens` counts what text costs a model to write. It is byte-pair encoding in OCaml over a published vocabulary and agrees with the reference tokenizer on every file and sample it was tried on. `--session` says where the output tokens of a recorded session went, `--commands` what its shell commands were for, and `--dictionary` which operators are one token and what some twenty OCaml forms cost. A symbol is not cheaper than a word, and Reason converted to OCaml by the tools is 5% longer: what pays is idiom, derivers and writing without layout.

**Change:** `./ocai sync --less` adds a section to the generated block of `AGENTS.md` that asks for less, in the project's terms: dense code, no layout where the project has a formatter, few calls, and one test that prints what it observes and lets `dune promote` record it.

**Result:** the planned check was six blocks of three arms on the sessions task, the order rotating, reported whatever the outcome. In the [first run](output-tokens/README.md#first-measured-run-the-brief-and-the-interfaces-in-the-tree) all 18 attempts passed.

- The section saved 441 output tokens a session, 7.5%, with an interval from −22 to 904: fewer in all six blocks and not established. No time was saved that six blocks can see.
- It changed what the agents did more than how much they wrote. In the arm that had the section alone every attempt tests both guards of the task, where two of six tested the one and none the other without it, and all but one of its sources are left formatted, where the others left three unformatted each.
- Starting with the interfaces the task gives already in the tree saved a further 1,343 tokens, 25%, and 40 s, 24%, both established. That is a change of how a task is handed over, not of tooling. Two of those six attempts wrote no test of their own.
- A pilot had promised three times as much for the section. It was compared with sessions of the day before, and the control arm of the run wrote 8% fewer tokens than the same arm had then with the same request. A check of ten more sessions found the same drop with the tooling of that day unchanged, so a run is compared only within itself.

Two things in that run cost the agents turns, and both went into the section before the next run. It had said "at most one test", and two attempts that started with the interfaces wrote none: it now asks for exactly one. And code written without layout runs into a trap in Reason, where a `switch` on one line easily begins with `{|`, the start of a string: the formatter failed on it in six of the twelve attempts that had the section. The section now says to keep the space. In the second run no attempt met the trap and every attempt wrote a test that checks all the behaviours counted, at more than twice the tokens that arm's tests had before.

**Change:** `./ocai put` applies every change of a step in one call. It reads the changes on standard input, with a directory named once and a section for each change: a whole file, the new text of a definition or a Dune stanza found by its name, text to add at the end, or text to find and its replacement. Nothing is written unless every section applies and stays inside the project. It then formats the changed sources, builds their directories and prints the first error. `./ocai sync --put` asks agents to use it. An independent review found a partial write, paths that left the project and a stanza matched by a name in a comment; those are corrected and in `put.t`.

**Result:** the planned check was eight blocks of two arms that both start with the section and the interfaces, one of them with `put`, reported whatever the outcome. In the [second run](output-tokens/README.md#second-measured-run-one-call-for-the-changes) all 16 attempts passed.

- With `put` the sessions wrote 370 tokens fewer, 8%, and took 25.6 s less, 17%. Both intervals reach zero by a hair, from −25 to 766 tokens and from −0.3 to 51.4 s, so eight blocks leave it just short of established.
- It cut the calls by 44%, a median 15.5 against 27.5, and no attempt with it made a `write` or an `edit` call.
- The agents used it as a batch of edits: 139 of their 184 sections find a text and replace it, and one replaces a definition by its name. So the saving is in the calls and their framing, and the tokens for paths and for text to find did not move.
- Seven of the 28 `put` calls reported a compile error in what they had written, in the same call.

A second model, in a [third run](output-tokens/README.md#third-measured-run-another-model) of four blocks, wrote 20% fewer tokens with the section and the interfaces (87 to 7,305). It writes its files from the shell and never calls `write` or `edit`, so `put` has yet to be tried with it.

**Change:** an arm of the trial asks for the new module in OCaml syntax, with the interface the task gives put through `refmt`, its comments word for word. In the [fourth run](output-tokens/README.md#fourth-measured-run-the-syntax-itself) of six blocks the agents sent 32 tokens fewer of implementation code in OCaml (−2 to 65), which is not established, and the finished module was 70 tokens smaller (21 to 118): application without parentheses, blocks without braces. No saving was seen in a session, of which the module is an eighth.

**Change:** the section asks for a test only where the project has tests. Generating it for a second project, the starter of the invoice task, showed that it asked for one in a project that has none, for a task that allows no change to the project. `less.t` covers it.

**Result:** the planned check was eight blocks on the invoice task with and without the section, reported whatever the outcome. In the [fifth run](output-tokens/README.md#fifth-measured-run-a-second-task) all 16 programs passed all 48 reports.

- The section saved 113 output tokens a session, 15% (70 to 156), and 4.4 s, 23% (1.1 to 7.8). Both are established.
- The programs are 82 tokens smaller (49 to 116). Each opens the module it calls, which no program without the section does. One of the eight dropped one of its two indexes, which the reports do not miss.
- The harness of that run stopped on a session that made no tool call, after its events were saved. Thirteen sessions were graded afterwards from those events with the corrected script, and every program was graded once more from the archive.

**Change:** `./ocai tokens --mine DIR` prints what a shorthand could save in the sources of a project: the module prefixes they write, with what opening each module would save where that pays, and the lines they write most often. Comments and the text of strings are left out. `tokens.t` covers it.

**Result:** no run, since it finds next to nothing to try. In the 16 modules of the second run no qualified name is written more than three times in a module, and opening the three modules they call would save an estimated 27 tokens in a module of 670. In Resync's own packages, outside generated code, opening every module where that pays would save an estimated 5% of 215,649 tokens. The estimates are made for each prefix on its own, by text, and do not check what an open would shadow. Five long forms that a lint for tokens would name are rare in the files the agents created: [`long-forms.sh`](output-tokens/long-forms.sh) finds five matches in the 56 attempts of the first model, and 24 in the eight of the second, 21 of them `Lwt.bind` or `Lwt.map` written out. So no prelude of operators was built, and no such lint.

**Result:** on a third task, a change to existing code with its tests in this repository's own fixture, the planned check was eight blocks of three arms, reported whatever the outcome. In the [sixth run](output-tokens/README.md#sixth-measured-run-a-third-task) all 24 attempts passed every gate.

- The section saved 65 output tokens a session, 9% (22 to 108), which is established.
- `put` on top of it saved calls, a median two where there were five, and a saving of tokens is not established: 21 fewer (−48 to 89). Its agents replaced whole definitions by their names where the others sent only the lines they changed.
- Generating the section for this task showed a second defect. It asked for a test executable of the agent's own where the task names the file its tests go into. Its first sentence was made to give way to such a task before the run, and none of the 16 attempts with the section stepped outside the three files. A review then found that its last sentence, against assertions, still stood, where 15 of the 16 rightly added assertions. The whole rule now gives way.
- That review and the two after it found the grade of that run too loose in several places. It is stricter now, and all 24 attempts pass it.

**Change:** an arm of the trial starts with a test kit in the tree, a client for a Dream handler in a library of its own, with its interface in the request. It is what every agent had written anew in its own test: a request with the right headers, the cookie kept between calls, a line printed for each answer.

**Result:** the planned check was six blocks with and without the kit, reported whatever the outcome. In the [seventh run](output-tokens/README.md#seventh-measured-run-a-test-kit) all 12 attempts passed the hidden suites.

- The agents sent 158 tokens fewer of test code, a fifth (8 to 308), and a session wrote 372 fewer, 8% (47 to 697). Both are established, the first by little.
- Every agent used the kit and none wrote a client beside it. The tests cover the same five behaviours: all 12 check the codecs, both guards, sign-out and the cross-site refusal.
- The kit is the trial's. Whether Resync gets such a module is for its owner.

**Result:** `put` with the second model, which writes its files from the shell. The planned check was four blocks with and without the rule, from the commit of the second run, reported whatever the outcome. In the [eighth run](output-tokens/README.md#eighth-measured-run-one-call-for-the-changes-with-the-second-model) all eight attempts passed the hidden suites.

- All four sessions with the rule used `put`, ten commands, and also changed files from the shell. They wrote no fewer tokens that four blocks can see: 2,023 more, from 4,426 fewer to 8,472 more.
- Five of the ten commands ended in an error, and two of those were `put` used wrongly: a directory named in the shell before the text and not in it, and a here-document without quotes, in which the shell took the backquotes of Reason's variants for commands. The first cost a second sending of the whole batch.

**Change:** the rule about `put` says to keep the quotes of the here-document and to name a directory in the text. `less.t` covers it.

**Change:** a pi extension, [`pi-extension/ocai.ts`](../pi-extension/ocai.ts), offers `put` as a tool of the harness, checks a file after each `write` and `edit` with the new `./ocai put --after`, and refuses changes to files listed in `.ocai-protected`. `./ocai sync --put-tool` writes the rule for the tool, and the trial has an arm for it, `puttool`. `less.t`, `put.t` and `tokens.t` cover the CLI's part. The extension was tried in two short sessions: the tool wrote, built and returned a build error as a failed call, a write with a syntax error came back with the error added, and an edit of a listed file was refused.

**Result:** the planned check was six blocks with the second model, `put` from the shell against `put` as a tool, reported whatever the outcome. In the [ninth run](output-tokens/README.md#ninth-measured-run-put-as-a-tool-of-the-harness) all 12 attempts passed the hidden suites.

- The agents called the tool, 11 calls in six sessions, and wrote no fewer tokens that six blocks can see: 1,260 more, from 1,928 fewer to 4,448 more.
- The two errors of the shell did not come back. The tool went wrong in its own way: a path with a name that no line defined, after which 13 sections were sent again. By what `put` itself said, three of the 11 calls of the tool went wrong and five of the 12 shell commands, two of which did not show in the status of their command.
- Five attempts of twelve left no test. The rule about the test had been reworded to give way to a task that names where its tests go, and had come to begin with that exception.

**Change:** the rule about the test states itself first, says that a test which is run and then removed is not one, and names its one exception last. In a [check](output-tokens/README.md#a-check-on-the-rule-about-the-test) of four attempts each, every attempt at the Resync task with the second model left one test, and every attempt at the maintenance task with the first passed every gate. `less.t` covers the wording.

**Change:** `put` formats the files of a call one by one when the formatter fails on one of them, and names each file that fails with what is wrong in it. The formatter stops at the first file it cannot read, so the files after it had been left without their layout: in the ninth run the new module itself, once. `reason.t` covers it.

**Change:** after a review of the extension. It reads a path as pi's own tools do and follows links, so that a given file is protected under any name, and it runs one formatter and one build at a time in a project. `./ocai put --after` refuses a path that a link leads out of the directory (`put.t`). `sync` reads the form of the rule in its own block only (`less.t`). [`puts.jq`](output-tokens/puts.jq) says how each call of `put` ended by what `put` printed, since the status of a shell command is that of its last part.

**Change:** the check of the extension runs once for a message, after its last call, and no longer after each `write` and `edit`. The first model sends up to eight changes in one message, and a build between two of them can report a module that is only not written yet. `./ocai sync --on-write` wrote the rules for a session with the check, until the extension came to say them itself, and the trial has an arm for it, `onwrite`.

**Change:** the extension has a test, `test/dev/extension.t`. It runs pi itself, with a model that follows a script, and prints what the model was given as the results of its calls: the check, `put` as a tool, a given file refused under five names, and a project without `./ocai`. The workflow installs a pinned pi for it. It fails on the extension as it was before this change.

**Result:** the planned check was six blocks with the first model, with and without the check of the extension, reported whatever the outcome. In the [tenth run](output-tokens/README.md#tenth-measured-run-the-harness-formats-and-builds) all 12 attempts passed the hidden suites.

- The tokens on Dune and on formatters, the measure, fell by 85 of 138 (64 to 105). No agent with the check ran a formatter.
- A session wrote 448 tokens fewer, 9.5% (109 to 786), and took 27 s less, 17% (1.5 to 52.7). Neither was the measure, and without one or another of the six blocks neither interval clears zero. An eleventh run asks again.
- The plan had held that no saving of the whole could be seen, since those commands are 3.5% of a session. It had left out the messages that carry them. A session with the check sends three fewer of these, and that is 71% of the saving.
- No edit failed for the formatter's layout, and the tests cover the same five behaviours.

**Change:** after a review. A check that hangs no longer holds the session: it is stopped after 120 s, with the formatter and the build it started, and so is one whose session ends, which had left the build running. A check that fails without a word, or cannot run, says so in place of saying nothing. `extension.t` covers each case, and the workflow now fails if pi is missing instead of leaving the test out.

**Result:** the planned check was ten blocks of the same two arms, with all output tokens as the measure. In the [eleventh run](output-tokens/README.md#eleventh-measured-run-the-whole-session-as-the-measure) all 20 attempts passed the hidden suites.

- The saving stands: 463 tokens a session, 9.4% (151 to 775), fewer in all ten blocks, and 22 s, 14% (7.2 to 36.7). Over the 16 blocks of both runs it is 457 tokens (252 to 663) and 24 s (12.4 to 35.3).
- 93% of it is in the messages that format, build or test, by a count that was settled before the run, and 91% with one message sorted right that a review found.
- By what is counted, the tests cover as much with the check as without it.
- A check can still report what is only not written yet, where a step takes more than one message: three of 59 did.

**Change:** after a review of that. A stopped check could still hold the session, by a process that had left its group and kept the pipes open, or by a dead one that nobody reaps. A stopped run now ends for the session within 3.2 s, whatever is left of it, and the result says if something may still run. What it had said is kept. Work that waits for its turn is not started once the session ends. `extension.t` has a case for each but the dead process, which was tried by hand, and every session in it has a limit of its own.

**Change:** found on the way into Resync, where the check was to be turned on. None of it showed in a run.

- 312 of Resync's 457 sources are not in the formatter's layout, and the check, `./ocai put` and the rule of the section on layout put every file that was changed into it. A change of one line in `Realtime_schema_codegen.ml` would have come with some 2,700 others. In the runs the sessions with the section removed a median 90 to 99 lines from sources that were there, and those without it 9 or 10. Now a file is formatted if it is new or was in the formatter's layout at the last commit, and one with a layout of its own is left in it and named (`reason.t`). The trial reports the lines removed.
- `AGENTS.md` is read by every harness, and `sync --on-write` had it say that files are formatted and built, which holds only in pi with the extension. The extension now tells the model itself, by the formatters that are there, and the flag is gone.
- Where `dune` is not on the `PATH` of pi every change would have brought the same complaint. The check is off there, the model is told nothing, and whoever started pi is told once.
- An editor that is connected to pi can show a change for review and say that the call worked before the file has changed. The check would have built the old file. It now looks only at files that changed on disk.
- A third of Resync's sources, 150 of 455, are compiled in more than one place, most of them copied from the build for the browser into the native one. The check built the directory of a source, and said that it builds where nothing or half of it had been compiled. It now reads the Dune files and looks at every directory that compiles the source, and names one that nothing compiles (`put.t`).
- Building a directory also links, bundles and runs its other rules: 87 s for the page of a demo, and a failure that had nothing to do with the change. The check now asks for Dune's alias `check`, which goes as far as the types, for the browser and for native code alike. That took 3 s there and 0.2 to 0.3 s for a library. It also says nothing of an interface whose implementation is still to come.
- Nine directories of Resync's demos do not pass that as they are on `main`: six servers copy every source of their client, also those that only the browser can build, and three `routes` directories generate modules that compile only where they are copied. A check of a whole directory would have brought the same error with every change there. The extension now has the errors looked up before a session's first change in a directory, and the check tells what is wrong with the changed files, what the change broke beside them, and leaves out what was so before. Where a directory is broken Dune is asked for the changed file alone, which one that watches the project does not answer: then types that are younger than the change have to do.
- A review found more ways to go wrong. A moved file passed for a new one and was formatted: now its layout right before the change counts too. An editor that saved while the formatter ran would have lost its text: now what was written meanwhile stays. An `ocamlformat` of another version than the project asks for made every file look like one with a layout of its own: now that is said, and the model is not told that OCaml files are formatted.
- The installed skill came along with the check, and every agent began by reading it. The check now stands alone: `bin/after.ml`, 731 lines on the standard library alone, does the work for `./ocai put` and for the extension, and `./ocai bootstrap --pi PROJECT` puts it into `.pi/extensions/ocai/` with the extension and nothing else.
- A project says which features it uses in a file of its own beside the extension. `extension.t`, `reason.t` and `put.t` cover these.

**Change:** after a second review, of the version that was to go into Resync, and what turned up while its findings were fixed.

- A file was compared with what the formatter had read and then opened and written, so that a save in between was lost and a stop could leave half of it. And the formatter took what it found for the change, also if somebody else had written it. Now the extension works out what the calls leave in a file, and only a file that holds just that is formatted; any other is only type-checked. The formatted text is put in its place by a rename, and nobody reads half a file any more. Tried against a program that saved the same file 20,000 times meanwhile: where it writes in place 4 saves were lost, 15 before the change. Where it swaps the file by a rename as well 188 were lost, 11 before, so that case is worse: a swap in the microseconds between the last look at the file and ours goes unseen, and the two meet there more often. Exchanging two names in one step would close it, which OCaml's library does not offer.
- `Dune is content with the directory` was taken for `the file compiles`. A stanza can name its modules, and 1 file that is copied into Resync's native library is not one of them. The check now looks for the types that Dune has put there for the file. A new file that nobody has added to such a stanza is named as compiled nowhere.
- A new error could pass for an old one if it began the same or was the second of its kind in a file. What was wrong before is now kept for each directory with the whole message and the marked source, and counted. A look that failed was taken for a directory without errors: it is now not known, and the check says that an error can be from before.
- The looks of one message add up, 36 s for the first in a fresh checkout. They now go together, ahead of the message's first call, and have 30 s in all. The footer of pi says what is waited for. The time is not lost: a build that is stopped keeps what it has done.
- A Dune that watches the project adds the errors of all that it builds itself to every answer. A file that somebody is in the middle of changing, anywhere in the project, would have been reported as broken by the agent's change. Errors from other directories are now left out then.
- Where another build runs that does not watch, Dune refuses at once. The check now waits for it for up to 15 s, and else says that it does not know.
- A warning beside an error was read as an error, and an error in no file, such as a cycle, was not read at all.
- In a checkout inside another one, as a worktree can be, Dune takes the outer project for its root and finds nothing to build. The check gives it the inner one.
- The check had been tried on each of Resync's sources for false alarms, and never for errors that it misses. Now each of the 350 that Dune compiles got a type error put into it as well, in a fresh clone: 348 were reported, and unchanged none of the 455 raised a false alarm. Of the other two, one has an error on `main` that hides the new one, and one is an interface without an implementation, where the added line is legal. Beside a Dune that watches and has errors of its own, 44 of 44 were reported, without a false alarm.
- A Dune that is killed outright can leave a build directory that it takes for finished and that is not: in 6 of 16 tries with SIGKILL, and in none with SIGTERM, which is what the check sends first. An earlier try of the run above was thrown away for that.

**Change:** the extension is a pi package, and its `put` changes files by calls of `write` and `edit`.

- A project had a copy of 1,335 lines, to be brought up to date by hand. pi now installs the package from git, at the commit that the project names in `.pi/settings.json`, and Dune builds the program in that clone. `./ocai bootstrap --pi` is gone.
- pi clones the whole repository into the project. In Resync a plain `grep -r` for `Mutation_json` then found 26 lines in the records of the experiments, and 10 in the project. So the package is a commit of its own, on the branch `pi`, with no more than its files: `./ocai package` makes it.
- `put` wrote to the disk itself, so an editor that shows changes for review did not show these, and other extensions did not see them. `./ocai put --plan` now only works out what each file is to hold, and the extension makes each change by a call of pi's own `write` or `edit`. A second `put` goes on from the text under review. What the model writes is the same as before.
- That gives something up. Nothing is changed unless every section applies, as before. But from there on each file is on its own: one can fail, or be turned down in review, and the others stay. The result names each.
- `put` no longer formats and type-checks by itself. The check does, for these changes as for any other.
- A review found four faults, each now with a test. pi's `write` reads `~` as the home directory, so `== ~/file` changed a file there. A line that was taken out left an empty one. A text under review that could not be read whole was taken for none, and lost. And `--plan` wrote through a link. 120,000 random changes were then made by pi's own `edit` and `write`, and each file held what was planned.

**Change:** the check works in a pi that an app has started, and beside an editor that shows changes for review.

- Paseo starts pi without `dune` on its `PATH`, and beside Neovim, where each change waits for review. The check was off there. With `dune` it would have been silent: a change was not on disk when the message ended, and nothing looked again. No earlier try had shown it, since each ran in a terminal with the toolchain set up.
- Where `dune` is not on the `PATH` everything now runs through `opam exec --`, and the model is told to do the same.
- A change under review is checked once it is on disk, together with the others of the same prompt, since one can need another. The agent gets what came of it with the result of a call, or with the next prompt. It is not formatted: somebody has read it as it is.
- pi-ide adds to the prompt by replacing the whole of it, and sections that come later are left out of that. So the model was not told of the check while an editor was connected. The check now adds its part to such a prompt.
- A review by CodeRabbit had five findings. Four are fixed: a blank file that waits for review could be written over where no tool reads the text there, `put` did not stop while its program was built, it went by `.ocai-protected` also where `protect` is not loaded, and `./ocai package` took a commit that lacks a part of the package. The fifth stays: a file with Windows line ends is type-checked and not formatted. None of the 845 sources here and in Resync has them. Its second review found that a new file was not checked if the agent changed it once more before it was accepted, which `extension.t` now has as well.
- [dune-ai-context](https://github.com/zenfey/dune-ai-context) writes the interfaces of installed libraries into a project for an agent to read. In Resync it wrote 18 of 52, all of libraries whose own `.mli` files are installed, and without their documentation. So it is not used.

Still open is a second large task in another project.

## Limits of the experiment

The original demo implementations were not a controlled comparison. The interaction-test worker used the skill, `map`, `show`, and Merlin to inspect the app before adding regression cases. The integration run used `check`, `test demo`, `verify` and the platform build commands. No productivity claim follows from these builds. The [first paired pilot](pilot.md) describes a separate task.
