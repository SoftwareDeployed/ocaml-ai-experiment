Project instructions (AGENTS.md, loaded automatically):

# AGENTS.md

Instructions for AI agents working on this codebase.

## Project Overview

Resync is a framework for building realtime universal (SSR + client) Reason React applications with PostgreSQL-backed state. The monorepo contains reusable packages and demo apps.

## Build & Run

**Note:** The Dune development server with a watch process is already running in the background. There is no need to attempt a build or start the server. Edited files are picked up and rebuilt automatically.

```bash
# Use the pnpm version pinned by package.json, never npm or yarn.
pnpm install --frozen-lockfile

# Build everything (continuous watch)
pnpm run dune:watch

# Run ecommerce demo (requires separate terminal for each)
pnpm run ecommerce:watch    # restarts server on UI rebuild

# Run todo demo
pnpm run todo:watch         # restarts server on UI rebuild

# Build a specific target
dune build @app                                    # ecommerce client (from demos/ecommerce)
dune build demos/ecommerce/server/src/server.exe   # ecommerce server (from repo root)
dune build demos/todo/ui/src/.build_stamp          # todo client (from repo root)
dune build demos/todo/server/src/server.exe        # todo server (from repo root)
```

### Running dune commands

**For AI agents:** Due to orchestration tool issues with running `dune` directly (stdout/stderr capture, timeout handling), agents should prefer using the Python wrapper:

```bash
python scripts/run_dune.py build @all-apps
python scripts/run_dune.py build packages/universal-reason-react/store/js
python scripts/run_dune.py exec ./packages/universal-reason-react/store/test/store_runtime_test.exe
python scripts/run_dune.py clean
```

The wrapper runs `dune` from the repo root, captures output cleanly, and has a configurable timeout (default 120s, override with `DUNE_TIMEOUT` env var). End users should run `dune` directly.

### Build verification

After making changes, always rebuild to verify:
1. `dune build @app` from `demos/ecommerce` (or equivalent for the target you changed)
2. `dune build demos/<demo>/server/src/server.exe` from repo root

### Environment variables

Each demo requires specific env vars in `.envrc`:
- **Ecommerce**: `DB_URL`, `API_BASE_URL`, `ECOMMERCE_DOC_ROOT`
- **Todo**: `TODO_DOC_ROOT` (set to `./_build/default/demos/todo/ui/src/`)
- **Todo Multiplayer**: `DB_URL`, `TODO_MP_DOC_ROOT` (set to `./_build/default/demos/todo-multiplayer/ui/src/`)

### Docker

Ecommerce demo uses Docker for PostgreSQL:
```bash
docker compose up -d    # starts postgres with auto-initialized schema + triggers
```

## Testing

Use Playwright MCP for end-to-end browser testing. Do NOT create Node.js test scripts.

Browser test scripts compile with Melange and run with Node.js:

```bash
# Video chat demo browser tests
pnpm run video-chat:test:browser
```

### LSP diagnostics on Reason/OCaml files

The `lsp_diagnostics` tool has limited support for Reason (`.re`) and OCaml (`.ml`) files in this project, especially in test directories. It commonly returns:

- `No supported source files found in directory` when scanning directories containing `.re` or `.ml` files
- `No diagnostics found` for individual files even when build errors exist

**Workaround:** rely on `dune build` (via the Python wrapper) as the source of truth for compile errors and type issues, rather than LSP diagnostics.


## Project Structure

```
packages/
  realtime-schema/          # SQL annotation parser, codegen, PPX, CLI
    src/
      Realtime_schema_types.ml
      Realtime_schema_parser.ml
      Realtime_schema_codegen.ml
      Realtime_schema_ppx.ml
      Realtime_schema_caqti.ml
  universal-reason-react/
    router/                 # Universal router (shared route tree for server + client)
    store/                  # Tilia-backed offline-first store with SSR, persistence, realtime sync
      js/                   # JS/Melange implementations
        StoreBuilder.re     # Public runtime store builders
        StoreCrud.re        # Generic CRUD helpers for realtime patches
        StoreIndexedDB.re   # IndexedDB confirmed-state and action-ledger storage
        StoreOffline.re     # Local and synced runtime implementations
        StorePatch.re       # Patch decoding infrastructure
        StoreSource.re      # Tilia source wrappers
      native/               # Server-side copies
  reason-realtime/
    pgnotify-adapter/       # PostgreSQL LISTEN/NOTIFY adapter
    dream-middleware/       # Dream websocket middleware
  universal-reason-react/   # Also: components, lucide-icons, intl

demos/
  ecommerce/                # Full demo: DB, realtime, SSR
    server/sql/             # Annotated SQL files (source of truth)
      generated/            # Auto-generated realtime triggers (realtime.sql)
    server/src/             # Dream server
    ui/src/                 # Client UI (Reason React)
    shared/js/              # Shared types (Model.re, RealtimeSchema.ml)
    shared/native/          # Server-side shared types
  todo/                     # Minimal demo: SSR, hydration, no DB/realtime
```

## Universal Rendering with server-reason-react

This project uses **server-reason-react** to render the same ReasonReact code on both the server (native OCaml) and the client (JavaScript via Melange). This is not an isomorphic Node.js setup — the server is a compiled native binary.

### How it works

- **Melange** compiles `.re` files to `.js` in a `(melange.emit ...)` target directory (e.g., `app/`)
- **esbuild** bundles the Melange JS output into `Index.re.js` and `Index.re.css` for the browser
- The **server** compiles the same `.re` files as native OCaml via `server-reason-react`'s PPX transforms
- The server's dune file copies `.re` sources from `ui/src/` into the server build context using `(copy_files)`
- Shared types live in `shared/js/` (Melange) and `shared/native/` (native), each with their own dune library

### Dual compilation constraints

Code that runs on both server and client must compile under both targets. This means:

- **Use `Js.Array.*` for array operations** — these are polyfilled by server-reason-react for native. Do NOT use `Array.append` (OCaml stdlib) or `List.*` for store collections.
- **Use `->` chaining for `Js.Array.*` methods** — they use `[@mel.this]` binding: `items->Js.Array.filter(~f=...)`
- **Use `switch%platform`** for platform-specific behavior (DOM access, localStorage, etc.)
- **Use `[@platform js]` / `[@platform native]`** for platform-specific module implementations (provided by server-reason-react PPX)
- **Do not use browser-only APIs** outside of `[@platform js]` blocks (e.g., `document`, `window`, `fetch`)
- **Do not use Node.js APIs or npm packages** — the server is native OCaml, not Node

### Dune library structure

Each package that needs to work on both targets has two dune libraries:
```
shared/
  js/dune       # (library ...) with melange PPX preprocessors
  native/dune   # (library ...) with native PPX preprocessors
```

The server depends on `*_native` libraries; the client depends on `*_js` libraries. Both compile the same `.re` source files.

## Code Conventions

### Language

- **Write Resync code in ReasonML, not JavaScript.** Follow the [core principles](docs/DRAFT-PRINCIPALS.md). Use `.re` and `.rei` for application and library code, demos, realtime transports and tests. A `js/` directory identifies a Melange target, not a source language.
- Use typed ReasonML bindings for browser, test and platform APIs. Do not put implementation logic in handwritten `.js`, `.mjs`, raw blocks or strings passed to `evaluate` / `addInitScript`. Pass compiled ReasonML callbacks or bundles. Document any unavoidable interop exception and regenerate Melange output rather than editing it.
- Keep existing native OCaml infrastructure (PPX, code generation, CLI, native adapters) native. Use annotated SQL (`.sql`) for schema definitions.

### Store pattern

All stores use the terminal value-level builders (`StoreBuilder.buildLocal`, `StoreBuilder.buildSynced`, or `StoreBuilder.buildCrud`) with the pipeline API. Do NOT define top-level bindings and then pass them through as `let x = x`:

```reason
// CORRECT: terminal builder with inline pipeline
module StoreDef =
  (val StoreBuilder.buildLocal(
    StoreBuilder.make()
    |> StoreBuilder.withSchema({
         storeName: "todo.simple",
         emptyState: { /* ... */ },
         reduce: (~state, ~action) => state,
         makeStore: (~state, ~derive=?, ()) => { /* ... */ },
       })
    |> StoreBuilder.withJson(~state_of_json, ~state_to_json, ~action_of_json, ~action_to_json)
    |> StoreBuilder.withLocalPersistence(
         ~storeName="todo.simple",
         ~scopeKeyOfState=_state => "default",
         ~timestampOfState=state => state.updated_at,
         ~stateElementId=None,
         (),
       )
  ));

include (
  StoreDef:
    StoreBuilder.Runtime.Exports
      with type state := state
      and type action := action
      and type t := store
);

type t = store;
module Context = StoreDef.Context;

// WRONG: top-level bindings passed to functor
let emptyState = { /* ... */ };
let reduce = (~state, ~action) => state;
module Runtime = StoreBuilder.Runtime.Make({
  let emptyState = emptyState;
  let reduce = reduce;
});
```

Runtime behavior:
- `StoreBuilder.buildLocal` is local-only and persists confirmed snapshots to IndexedDB, then propagates newer confirmed state across tabs with `BroadcastChannel`
- `StoreBuilder.buildSynced` and `StoreBuilder.buildCrud` persist confirmed snapshots plus an IndexedDB action ledger, send typed JSON actions over websocket, and propagate optimistic actions plus confirmed snapshots across tabs
- For synced stores, cross-tab updates should not depend solely on websocket delivery; optimistic replay comes from the shared IndexedDB ledger

### Collections use `array`, not `list`

Store state uses `array` throughout. Use `Js.Array.*` functions (which work in both Melange JS and native via server-reason-react):
- `Js.Array.filter(~f=..., items)` — not `List.filter`
- `Js.Array.map(~f=..., items)` — not `List.map`
- `Js.Array.concat(~other=..., items)` — not `Array.append` or `List.append`
- Use `->` chaining for `Js.Array.*` methods (they use `[@mel.this]`): `items->Js.Array.filter(~f=...)`
- `Array.length` is fine for getting length

### Patch handling with StoreCrud

Use `StoreCrud` for standard CRUD tables. Do NOT write custom patch types, upsert/delete functions, or manual `StorePatch.Pg.decodeAs` wiring:

```reason
type patch = StoreCrud.patch(MyItem.t);

// Inside functor body:
let decodePatch =
  StorePatch.compose([
    StoreCrud.decodePatch(
      ~table=RealtimeSchema.table_name("items"),
      ~decodeRow=MyItem.of_json,
      (),
    ),
  ]);

let updateOfPatch = StoreCrud.updateOfPatch(
  ~getId=(item: MyItem.t) => item.id,
  ~getItems=(config: config) => config.items,
  ~setItems=(config: config, items) => {...config, items},
);
```

For multi-table stores, compose decoders and use a wrapped variant:
```reason
type patch =
  | ItemsPatch(StoreCrud.patch(Item.t))
  | UsersPatch(StoreCrud.patch(User.t));
```

### SQL-first schema

Annotated SQL files in `server/sql/` are the source of truth. The PPX reads them at compile time.

Key annotations:
- `-- @table <name>` — marks a table for realtime
- `-- @id_column <col>` — primary key column
- `-- @broadcast_channel column=<col>` — which column determines the NOTIFY channel
- `-- @broadcast_parent table=<parent> query=<named_query>` — child table triggers parent re-broadcast
- `-- @composite_key <col1>, <col2>` — composite primary key
- `-- @query <name>` — named query in block comments (`/* ... */`)
- `-- @json_column <col>` — column returned as `::text` that needs JSON normalization in triggers

### NEVER revert or checkout files automatically

Agents must NEVER run `git checkout`, `git revert`, or any command that discards user work without **explicit user approval**. This includes:
- `git checkout -- <file>` to revert changes
- `git reset --hard` to discard work
- Any automatic "cleanup" that removes user-modified files

If you believe changes should be reverted, present the case to the user and wait for their explicit approval before proceeding.

### Don't modify files the user didn't ask about

Especially `package.json`, watch scripts, or unrelated config files.

## Key Documentation

- `REALTIME_QUERY_REFACTOR.md` — full architecture plan for the realtime schema system
- `docs/universal-reason-react.store.md` — store API reference and patterns
- `docs/dream-router-store-setup.md` — step-by-step guide for Dream + Router + Store setup
- `docs/API_REFERENCE.md` — complete API reference for all packages
- `docs/reason-realtime.pgnotify-adapter.md` — PostgreSQL adapter docs
- `docs/reason-realtime.dream-middleware.md` — Dream websocket middleware docs

<!-- BEGIN ocai sync: generated by ./ocai sync, do not edit -->
## Project summary

Directory totals, the libraries in use and interface symbols from `./ocai brief`. The tree is too large to print in full. Before changing code, run `./ocai brief DIR` on the directory you will work in. For a module you call but will not change, run `./ocai show Module DIR`: it prints the interface, or the signature the compiler inferred at the last build when there is no interface file. The same works for an installed library with `./ocai show Module "$(ocamlfind query LIBRARY)"`. Where an interface does not say how a value behaves, `./ocai source name,other DIR` prints the definitions themselves, also from an installed library's directory. `./ocai lint` reports 94 findings: where an interface is silent, check the implementation.

````text
Sources in bytes (hidden and build directories skipped):
  ./  2 files, 2455 bytes
  demos/bundler/  2 files, 1893 bytes
  demos/ecommerce/  43 files, 112562 bytes
  demos/llm-chat/  24 files, 171209 bytes
  demos/poker/  51 files, 412331 bytes
  demos/todo/  12 files, 17241 bytes
  demos/todo-multiplayer/  26 files, 38970 bytes
  demos/video-chat/  24 files, 112079 bytes
  packages/ocaml-icu4c/  16 files, 40311 bytes
  packages/playwright/  5 files, 11943 bytes
  packages/realtime-schema/  11 files, 153038 bytes
  packages/reason-realtime/  55 files, 200857 bytes
  packages/reason-streamdown/  6 files, 2501 bytes
  packages/universal-reason-react/  131 files, 2902894 bytes
408 sources, 19 of them interfaces: too many to print. Run ./ocai brief DIR on the directory you will change.
Libraries, with the number of Dune stanzas using each: melange.js 33, server-reason-react.js 23, yojson 18, lwt.unix 15, reason-react 15, melange-json-native 14, server-reason-react.webapi 14, dream 13, server-reason-react.react 13, universal_reason_react_store_native 12, alcotest 11, melange-json 11, playwright_js 11, str 11, universal_reason_react_store_js 11, melange.dom 10, server-reason-react.belt 10, server-reason-react.reactDom 9, caqti.classic 8, server-reason-react.html 8, unix 8, caqti 7, melange.belt 7, poker_native 7, 74 more
Preprocessors: ppx_platform 64, server-reason-react.ppx 47, melange.ppx 40, server-reason-react.melange_ppx 29, melange-json-native.ppx 16, reason-react-ppx 15, melange-json.ppx 12, lwt_ppx 7, realtime_schema_ppx 6
Derivers in use: json in 10 files, 9 of which open Melange_json.Primitives; jsConverter in 1 file. A file that derives usually needs the same open. To see how a deriver encodes a type, build and run ./ocai expand FILE TYPE: it prints the generated code.
Interfaces (./ocai show MODULE DIR prints one in full):
  Action_store (packages/reason-realtime/dream-middleware/src/action_store.mli)  module type S
  Adapter (packages/reason-realtime/dream-middleware/src/adapter.mli)  module type S  type packed  val pack  val start  val stop  val subscribe  val unsubscribe
  Auth (packages/universal-reason-react/auth/js/Auth.rei, packages/universal-reason-react/auth/native/Auth.mli)  type user  type auth_state  type t  val make  val state  val set_state  val update  val user  val is_authenticated  val has_role  val signal
  Handler_client (packages/reason-realtime/dream-middleware/kit/handler_client.mli)  type t  val make  val call  val cookie  val set_cookie
  Icu4c_bindings (packages/ocaml-icu4c/src/Icu4c_bindings.mli)  val version_suffix  val with_suffix  val unumf_openForSkeletonAndLocale  val unumf_openResult  val unumf_formatDouble  val unumf_formatInt  val unumf_resultToString  val unumf_close  val unumf_closeResult  val udat_open  val udat_close  val udat_format  val udat_formatForFields  val udatpg_open  val udatpg_close  val udatpg_getBestPatternWithOptions  val udatpg_getDefaultHourCycle  val ufieldpositer_open  val ufieldpositer_next  val ufieldpositer_close  val u_strFromUTF8  val u_strToUTF8  val uloc_forLanguageTag  val ucal_getCanonicalTimeZoneID  val u_errorName
  Icu4c_config (packages/ocaml-icu4c/src/Icu4c_config.mli)  val version_suffix  val library_dirs
  Icu4c_datetime (packages/ocaml-icu4c/src/Icu4c_datetime.mli)  module Style  module Text  module Numeric  module Month  module Hour_cycle  module Time_zone_name  type options  val make_options  type t  val make  val format  val format_with_options  val close
  Icu4c_locale (packages/ocaml-icu4c/src/Icu4c_locale.mli)  val normalize_locale  val normalize_time_zone
  Icu4c_number (packages/ocaml-icu4c/src/Icu4c_number.mli)  module Style  type options  val make_options  type t  val make  val format  val format_with_options  val close
  Icu4c_strings (packages/ocaml-icu4c/src/Icu4c_strings.mli)  val null_uchar  val null_char  val buffer_overflow_error  val check_error  val check_preflight_error  val string_of_char_ptr  val utf8_to_utf16  val utf16_to_utf8  val utf16_slice_to_utf8
  Intl (packages/universal-reason-react/intl/Intl.rei, packages/universal-reason-react/intl/js/Intl.rei, packages/universal-reason-react/intl/native/Intl.mli)  module NumberFormatter  module DateTimeFormatter
  Mutation_json (packages/reason-realtime/dream-middleware/src/mutation_json.mli)  val assoc  val required_string  val required_bool  type mutation_error  val client_message_of_mutation_error  val log_mutation_error  val mutation_result  val finish_mutation_result
  Mutation_result (packages/reason-realtime/dream-middleware/src/mutation_result.mli)  type t
  RealtimeHub (packages/reason-realtime/cloudflare/RealtimeHub.rei)  type t  type app  val make  val cloudflareEnabled  val edgeToken  val upgradeSocket  val webSocketMessage  val webSocketClose  val webSocketError  val refresh  val committed
  Server_builder (packages/reason-realtime/dream-middleware/src/server_builder.mli)  type t  val make  val doc_root  val db_uri  val with_packed_adapter  val with_middleware  val with_routes  val ui_routes  val with_pre_start  val with_dream_middleware  val handler  val run
  UniversalRouterDream (packages/universal-reason-react/router/native/UniversalRouterDream.rei)  type serverContext  type serverStateResult  type resolvedServerState  type loadedServerState  type app  val app  val resolvedState  val handler
Build files here:  dune 963  dune-project 1492
````

## Writing less

Output tokens are the cost of a task: every token you write, in files and in commands, takes time.

1. **Dense code.** Open the modules you call instead of qualifying each name. Prefer `>>=`, `function` (in Reason `fun | A => … | B => …`), or-patterns, punning and pipelines to nested calls. Use plain one-word names such as `request` and `user`; abbreviations save nothing. In implementations and tests, write a comment only for a reason the code cannot show. Keep the documentation comments of an interface the task gives, word for word.
2. **No layout.** Write each source file with as few line breaks and as little indentation as the syntax allows. Format once at the end: `refmt --in-place FILES` for Reason, `ocamlformat --inplace FILES` for OCaml. In Reason keep the space in `{ |`, since `{|` begins a string.
3. **Few calls.** Create a file with one `write` call. Put all changes to an existing file in one `edit` call, and make each text to find the shortest line that is unique. Look at several files in one shell call, not one `read` call each.
4. **Short paths.** Begin a shell command by naming each long directory once, as in `a=packages/universal-reason-react/lucide-icons/test-browser`, and write `$a` after that.
5. **One test.** Where the task does not say where its tests go, write one test executable of your own, no more and no fewer, with one observation for each behaviour the task lists. Let it print what it observes, one line each, and declare it with `(test (name NAME) ...)` beside an empty `NAME.expected` file. Run `dune test DIR` once, then `dune promote` records the output; read it and check each line against the task. Do not write assertions.
<!-- END ocai sync -->


Task:

Add sign-in sessions to Resync's auth package (`packages/universal-reason-react/auth`), in this checkout.

The toolchain (OCaml 5.5.2, Dune, refmt, Melange) is on PATH. No Dune watch
server runs here, so build the targets you need with `dune build <target>`
directly. Building everything takes many minutes; build only what you change.
There is no `node_modules` directory, so nothing can be run in Node here.

Deliver three things.

1. `Auth` gains JSON codecs in both builds of the module, the browser one that
   Melange compiles and the native one. They follow the project's
   `[@deriving json]` conventions:

   ```reason
   let user_to_json: user => Melange_json.t;
   let user_of_json: Melange_json.t => user;
   let auth_state_to_json: auth_state => Melange_json.t;
   let auth_state_of_json: Melange_json.t => auth_state;
   ```

   Both builds write the same JSON. A user is `{"id":"u1","role":"admin"}`. A
   state is `["Anonymous"]` or `["Authenticated",{"id":"u1","role":"admin"}]`.
   Both decoders ignore other fields in a user and raise
   `Melange_json.Of_json_error` for JSON of any other shape. On both targets a
   record with a `user` or an `auth_state` field can derive its own codec with
   `[@deriving json]`.

2. `Server_builder`, the Dream server builder in `packages/reason-realtime`,
   gains:

   ```ocaml
   val with_dream_middleware : Dream.middleware -> t -> t
   (** Wrap the realtime endpoint and every route added with [with_routes] in a
       Dream middleware. The first middleware added is the outermost. The
       readiness probe [/readyz] is not wrapped, so a middleware that refuses
       requests cannot fail a health check. Middlewares run inside the SQL pool,
       so one may use [Dream.sql]. *)

   val handler : t -> Dream.handler
   (** Everything [run] serves as one handler: the realtime endpoint, [/readyz],
       the added routes and the Dream middlewares around them. It leaves out the
       SQL pool, the logger and the listening socket. Use it to test a server in
       process. *)
   ```

3. A new native library `universal_reason_react_auth_dream` (public name
   `resync.universal_reason_react_auth_dream`, unwrapped) in the auth package,
   with one module `AuthSession` written in Reason. Its interface is exactly:

   ```reason
   /** Sign-in sessions for a Dream server. A session holds one [Auth.user] and
       travels in a cookie. */;

   /** Where sessions live. [Memory] is lost when the server restarts. [Cookie]
       keeps the encrypted session in the browser. [Sql] keeps it in the
       [dream_session] table through [Dream.sql_pool]. */
   type store =
     | Memory
     | Cookie
     | Sql;

   /** Middleware that loads the session of each request. [store] defaults to
       [Memory]. [lifetime] is in seconds and defaults to two weeks. Every other
       function here needs this middleware around the handler that calls it. */
   let middleware: (~store: store=?, ~lifetime: float=?, unit) => Dream.middleware;

   /** Who is signed in on this request, as an [Auth.auth_state]. Use it to seed
       server rendering. Raises [Failure] if [middleware] is not installed. */
   let state: Dream.request => Auth.auth_state;

   /** The signed-in user of this request, or [None]. Raises [Failure] if
       [middleware] is not installed. */
   let user: Dream.request => option(Auth.user);

   /** Sign in as the given user. The earlier session is invalidated first, so
       the session id changes. [state] and [user] see the new user at once, in
       the same request. Raises [Failure] if [middleware] is not installed. */
   let sign_in: (Dream.request, Auth.user) => Lwt.t(unit);

   /** Sign out. The session is invalidated and later requests are anonymous.
       Raises [Failure] if [middleware] is not installed. */
   let sign_out: Dream.request => Lwt.t(unit);

   /** [require(handler)] calls [handler(user, request)] for a signed-in user.
       An anonymous request gets 401 with an empty body, or a 303 redirect to
       [redirect_to] when that is given. Raises [Failure] if [middleware] is not
       installed. */
   let require:
     (~redirect_to: string=?, (Auth.user, Dream.request) => Lwt.t(Dream.response)) =>
     Dream.handler;

   /** Like [require], and a signed-in user whose role is not [role] gets 403
       with an empty body. Raises [Failure] if [middleware] is not installed. */
   let require_role:
     (
       ~role: string,
       ~redirect_to: string=?,
       (Auth.user, Dream.request) => Lwt.t(Dream.response)
     ) =>
     Dream.handler;

   /** JSON routes under [path], which defaults to ["/auth"]:

       - [GET path/session] answers 200 with the current state, as the JSON of
         [Auth.auth_state_to_json]: [["Anonymous"]] or
         [["Authenticated",{"id":"u1","role":"admin"}]].
       - [POST path/sign-in] calls [sign_in(request)], which decides who the
         request is. [Ok(user)] signs that user in and answers 200 with the new
         state. [Error(message)] answers 401 with [{"error": message}] and leaves
         the session alone.
       - [POST path/sign-out] signs out and answers 200 with the anonymous state.

       Both POST routes sit behind [Dream.origin_referrer_check], so a request
       from another site, or with neither an Origin nor a Referer header, gets
       400. All responses are [application/json]. */
   let routes:
     (
       ~path: string=?,
       ~sign_in: Dream.request => Lwt.t(result(Auth.user, string)),
       unit
     ) =>
     list(Dream.route);

   /** Add [middleware] to a [Server_builder] server, with the same [store] and
       [lifetime]. Give [secret] to keep cookies readable across restarts and
       across several servers; without it Dream picks a random key at start. */
   let with_sessions:
     (~store: store=?, ~lifetime: float=?, ~secret: string=?, Server_builder.t) =>
     Server_builder.t;
   ```

When you finish, the operator builds the browser library, runs the existing
tests of the auth package and of the Dream middleware, and runs a hidden
acceptance suite against the interfaces above, natively and in Node. There is
one submission.

Work in this checkout only. Do not commit, push, use the network, or change
files unrelated to this task. End with a short summary of what you changed.

Use the same ordinary tools plus the local ./ocai CLI (run ./ocai help). The project summary at the end of the project instructions was generated by ./ocai sync. No skills. The interface of `AuthSession` is already in the tree as `packages/universal-reason-react/auth/dream/AuthSession.rei`, and the two new declarations of `Server_builder` are already in `server_builder.mli`. Leave both files as they are. A client for testing a Dream handler is in the tree as the library `reason_realtime_dream_kit`. Its interface, `packages/reason-realtime/dream-middleware/kit/handler_client.mli`:

```ocaml
(** A client for a Dream handler in a test. It keeps the cookie between calls,
    as a browser does, and prints one line for each answer. *)

type t
(** A handler and the cookie the client holds for it. *)

val make : ?host:string -> Dream.handler -> t
(** A client for [handler] that holds no cookie. Its requests carry
    [Host: host], which defaults to ["example.org"]. *)

val call :
  ?method_:Dream.method_ -> ?headers:(string * string) list -> t -> string -> unit
(** [call client target] sends a GET, or [method_], to [target] with the
    client's cookie and [headers]. It keeps the cookie the answer sets and
    prints one line: the method, the target, the status, the content type,
    the location and the body, with [-] for a header the answer does not have.
    Raises what the handler raises. *)

val cookie : t -> string
(** The cookie the client holds, [""] when it holds none. *)

val set_cookie : t -> string -> unit
(** Hold this cookie from now on: one read earlier with [cookie], or [""] for
    none. *)
```
