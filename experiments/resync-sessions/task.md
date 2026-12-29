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
