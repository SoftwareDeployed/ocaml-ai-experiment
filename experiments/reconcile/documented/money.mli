(** Nonnegative amounts in integer cents. No floating point. *)

type t = int

val parse : string -> t
(** [parse "42.30"] is [4230]. The text must be an integer, a dot and exactly
    two digits. Raises [Invalid_argument] if the dot or the two digits are
    missing, and [Failure] if either part is not an integer. *)

val format : t -> string
(** [format 4230] is ["42.30"]: whole units, a dot and exactly two digits.
    Meant for nonnegative amounts. Never raises. *)
