(** Nonnegative amounts in integer cents. No floating point. *)
type t = int

val parse : string -> t
(** Convert a string such as "42.30" to 4230. *)

val format : t -> string
(** Always include two digits after the decimal point. *)
