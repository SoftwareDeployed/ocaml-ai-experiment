type t

val create : email:string -> name:string -> t
(** Store both strings verbatim, without validation. *)

val email : t -> string
val name : t -> string
