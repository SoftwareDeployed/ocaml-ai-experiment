(** State and actions shared by native widgets and the pixel-based screen. *)
type t = private { origin : int; dest : int; step_free : bool }
type action = From of int | To of int | Swap | Toggle_step_free

val initial : t

(** Selecting an unknown station leaves the trip unchanged. *)
val update : action -> t -> t

val name : int -> string
val route : t -> Network.leg list
val duration : Network.leg list -> int
val summary : t -> string
val color : string -> int
(** Line colour as 0xRRGGBB. *)
