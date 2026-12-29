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
