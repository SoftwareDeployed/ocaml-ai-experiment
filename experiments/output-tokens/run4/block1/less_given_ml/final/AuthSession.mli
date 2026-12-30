(** Sign-in sessions for a Dream server. A session holds one [Auth.user] and
    travels in a cookie. *)

(** Where sessions live. [Memory] is lost when the server restarts. [Cookie]
    keeps the encrypted session in the browser. [Sql] keeps it in the
    [dream_session] table through [Dream.sql_pool]. *)
type store = Memory | Cookie | Sql

val middleware : ?store:store -> ?lifetime:float -> unit -> Dream.middleware
(** Middleware that loads the session of each request. [store] defaults to
    [Memory]. [lifetime] is in seconds and defaults to two weeks. Every other
    function here needs this middleware around the handler that calls it. *)

val state : Dream.request -> Auth.auth_state
(** Who is signed in on this request, as an [Auth.auth_state]. Use it to seed
    server rendering. Raises [Failure] if [middleware] is not installed. *)

val user : Dream.request -> Auth.user option
(** The signed-in user of this request, or [None]. Raises [Failure] if
    [middleware] is not installed. *)

val sign_in : Dream.request -> Auth.user -> unit Lwt.t
(** Sign in as the given user. The earlier session is invalidated first, so the
    session id changes. [state] and [user] see the new user at once, in the same
    request. Raises [Failure] if [middleware] is not installed. *)

val sign_out : Dream.request -> unit Lwt.t
(** Sign out. The session is invalidated and later requests are anonymous.
    Raises [Failure] if [middleware] is not installed. *)

val require :
  ?redirect_to:string ->
  (Auth.user -> Dream.request -> Dream.response Lwt.t) ->
  Dream.handler
(** [require(handler)] calls [handler(user, request)] for a signed-in user. An
    anonymous request gets 401 with an empty body, or a 303 redirect to
    [redirect_to] when that is given. Raises [Failure] if [middleware] is not
    installed. *)

val require_role :
  role:string ->
  ?redirect_to:string ->
  (Auth.user -> Dream.request -> Dream.response Lwt.t) ->
  Dream.handler
(** Like [require], and a signed-in user whose role is not [role] gets 403 with
    an empty body. Raises [Failure] if [middleware] is not installed. *)

val routes :
  ?path:string ->
  sign_in:(Dream.request -> (Auth.user, string) result Lwt.t) ->
  unit ->
  Dream.route list
(** JSON routes under [path], which defaults to ["/auth"]:

    - [GET path/session] answers 200 with the current state, as the JSON of
      [Auth.auth_state_to_json]: [["Anonymous"]] or
      [["Authenticated",{"id":"u1","role":"admin"}]].
    - [POST path/sign-in] calls [sign_in(request)], which decides who the
      request is. [Ok(user)] signs that user in and answers 200 with the new
      state. [Error(message)] answers 401 with [{"error": message}] and leaves
      the session alone.
    - [POST path/sign-out] signs out and answers 200 with the anonymous state.

    Both POST routes sit behind [Dream.origin_referrer_check], so a request from
    another site, or with neither an Origin nor a Referer header, gets 400. All
    responses are [application/json]. *)

val with_sessions :
  ?store:store ->
  ?lifetime:float ->
  ?secret:string ->
  Server_builder.t ->
  Server_builder.t
(** Add [middleware] to a [Server_builder] server, with the same [store] and
    [lifetime]. Give [secret] to keep cookies readable across restarts and
    across several servers; without it Dream picks a random key at start. *)
