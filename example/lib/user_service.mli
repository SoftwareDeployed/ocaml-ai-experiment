type t
type error = Invalid_email | Already_exists

val create : unit -> t
(** Create an independent, empty directory. *)

val register : t -> email:string -> name:string -> (User.t, error) result
(** Register the strings verbatim. Emails consist of a local part, one
    [@], and a domain with at least two dot-separated labels. Local parts
    use ASCII letters, digits, [_], [+], and [-] in nonempty dot-separated
    segments. Domain labels use ASCII letters, digits, and interior hyphens.
    An exact duplicate email is rejected. Errors leave the directory unchanged. *)

val find : t -> email:string -> User.t option
(** Look up the exact email, without trimming or changing case. *)
