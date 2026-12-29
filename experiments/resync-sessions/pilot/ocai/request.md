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

Current sources, build files and interfaces from `./ocai brief`. Work from these interfaces and run `./ocai show Module.symbol` for a declaration that is not shown. `./ocai lint` reports 93 findings: where an interface is silent, check the implementation.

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
  packages/reason-realtime/  52 files, 197960 bytes
  packages/reason-streamdown/  6 files, 2501 bytes
  packages/universal-reason-react/  131 files, 2902894 bytes
405 sources, 18 of them interfaces: too many to print. Below are this directory's own Dune files. Run ./ocai brief DIR on a directory above, or ./ocai map DIR for interface symbols.
== dune
; Root dune file for build orchestration

; === ECOMMERCE DEMO ===
(alias
 (name ecommerce-app)
 (deps
  (alias_rec demos/ecommerce/ui/app)))

(alias
 (name ecommerce-server)
 (deps
  (file demos/ecommerce/server/src/server.exe)))

; === TODO DEMO ===
(alias
 (name todo-app)
 (deps
  (alias_rec demos/todo/ui/app)))

(alias
 (name todo-server)
 (deps
  (file demos/todo/server/src/server.exe)))

; === POKER DEMO ===
(alias
 (name poker-app)
 (deps
  (alias_rec demos/poker/ui/app)))

(alias
 (name poker-server)
 (deps
  (file demos/poker/server/src/server.exe)))

; === CONVENIENCE ALIASES ===
(alias
 (name all-apps)
 (deps
  (alias ecommerce-app)
  (alias todo-app)
  (alias poker-app)))

(alias
 (name all-servers)
 (deps
  (alias ecommerce-server)
  (alias todo-server)
  (alias poker-server)))

; Default still points to ecommerce (backward compat)
(alias
 (name default)
 (deps
  (alias ecommerce-app)
  (alias ecommerce-server)))

(dirs packages demos)
== dune-project
(lang dune 3.21)

(name resync)

(generate_opam_files true)

(source
 (github SoftwareDeployed/resync))

(authors "Brian Kaplan <brian@equalslashed.net>")

(maintainers "Brian Kaplan <brian@equalslashed.net>")

(license MIT)

(using melange 1.0)

(pin
 (package
  (name gluten-lwt)
  (version 0.5.2))
 (url
  "git+https://github.com/futurGH/gluten.git#956e753dc0ee81dbe53f0979fe89d57d960e7856"))

(pin
 (url "git+https://github.com/ml-in-barcelona/server-reason-react.git")
 (package
  (name server-reason-react)))

(pin
 (url "git+https://github.com/reasonml/reason-react.git")
 (package
  (name reason-react)))

(pin
 (url "git+https://github.com/reasonml/reason-react.git")
 (package
  (name reason-react-ppx)))

(package
 (name resync)
 (synopsis "Realtime Universal Reason React")
 (description
  "Tools for creating a realtime universal reason react application")
 (depends
  (ocaml
   (= "5.5.2"))
  (caqti-lwt
   (= "3.1.0"))
  (lwt
   (= "6.1.3"))
  caqti-driver-postgresql
  dream
  pg_query
  cohttp-lwt-unix
  melange
  melange-json
  melange-json-native
  ocaml-lsp-server
  ocamlformat
  reason
  melange-webapi
  ppxlib
  ctypes-foreign
  reason-react-ppx
   reason-react
   server-reason-react
   ppx_platform
   uuidm
   (alcotest :with-test)
   (alcobar :with-test)
   (crowbar :with-test))
  (allow_empty)
 (tags
  ("web" "commerce" "lease" "subscription" "cart")))

; See the complete stanza docs at https://dune.readthedocs.io/en/stable/reference/dune-project/index.html
````
<!-- END ocai sync -->


Task:

Add sign-in sessions to Resync's auth package, in this checkout.

The toolchain (OCaml 5.5.2, Dune, refmt, Melange) is on PATH. No Dune watch
server runs here, so build the targets you need with `dune build <target>`
directly. Building everything takes many minutes; build only what you change.

Deliver three things.

1. `Auth` gains a JSON form, in both twins of
   `packages/universal-reason-react/auth` (`js/Auth.re` with `js/Auth.rei`,
   and `native/Auth.ml` with `native/Auth.mli`):

   ```reason
   /** The state as JSON: {"state":"anonymous"} or
       {"state":"authenticated","user":{"id":"u1","role":"admin"}}. */
   let to_json: auth_state => string;

   /** Read what to_json wrote. None for any other text. Never raises. */
   let of_json: string => option(auth_state);
   ```

2. `Server_builder` in `packages/reason-realtime/dream-middleware/src` gains:

   ```ocaml
   val with_dream_middleware : Dream.middleware -> t -> t
   (** Wrap every route, including the realtime endpoint, in a Dream middleware.
       The first middleware added is the outermost. They run inside the SQL pool,
       so a middleware may use [Dream.sql]. *)

   val handler : t -> Dream.handler
   (** Everything [run] serves as one handler: the realtime endpoint, [/readyz],
       the added routes and the Dream middlewares around them. It leaves out the
       SQL pool, the logger and the listening socket. Use it to test a server in
       process. *)
   ```

3. A new native library `universal_reason_react_auth_dream` (public name
   `resync.universal_reason_react_auth_dream`, unwrapped) in
   `packages/universal-reason-react/auth/dream`, with one module `Session`
   written in Reason. Its interface `Session.rei` is exactly:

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
   
       - [GET path/session] answers 200 with [Auth.to_json] of the current state.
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

When you finish, the operator builds `packages/universal-reason-react/auth/js`,
runs the existing tests in `packages/universal-reason-react/auth/test` and
`packages/reason-realtime/dream-middleware/test`, and runs a hidden acceptance
suite against the three interfaces above. There is one submission.

Work in this checkout only. Do not commit, push, use the network, or change
files unrelated to this task. End with a short summary of what you changed.

Use the same ordinary tools plus the local ./ocai CLI (run ./ocai help). The project summary at the end of the instructions was generated by ./ocai sync. No skills.
