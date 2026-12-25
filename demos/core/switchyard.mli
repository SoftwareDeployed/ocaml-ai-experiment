(** Platform-independent screen, input handling and rendering. *)
type t

val width : int
val height : int
val initial : t
val tap : t -> int -> int -> t
val render : t -> bytes
(** Opaque RGBA pixels in row-major order, starting at the top left. *)

val summary : t -> string
val controls : t -> (string * int * int * int * int) list
(** Visible controls: accessible label and hit rectangle (x, y, width, height). *)
