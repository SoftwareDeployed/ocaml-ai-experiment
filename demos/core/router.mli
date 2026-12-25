(** Minimum-time ordered legs, or [None] for invalid or unreachable stations. *)
val shortest : int -> int -> step_free:bool -> Network.leg list option
