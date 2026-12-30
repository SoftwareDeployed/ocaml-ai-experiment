(** A client for a Dream handler in a test. It keeps the cookie between calls
    and prints one line for each answer. It is not a browser: it holds one
    cookie, the first pair of the latest [Set-Cookie] header, and knows nothing
    of expiry, deletion, paths or a second cookie. That is enough for a server
    with one session cookie. *)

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
