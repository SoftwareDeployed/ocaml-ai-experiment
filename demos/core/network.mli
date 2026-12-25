val stops : string list
val size : int
val valid : int -> bool

type leg = {
  src : int;
  dst : int;
  line : string;
  minutes : int;
  step_free : bool;
}

(** Both directions of each connection. *)
val legs : leg list
