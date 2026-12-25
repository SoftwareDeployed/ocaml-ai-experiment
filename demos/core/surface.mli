(** An opaque, row-major RGBA surface. Drawing uses 0xRRGGBB colors and
    clips to the surface. Coordinates start at the top left. *)
type t

val create : int -> int -> int -> t
(** [create width height background] fills a new surface. *)

val pixels : t -> bytes
(** Live pixel buffer, four bytes per pixel, alpha 255. *)

val rect : t -> int -> int -> int -> int -> int -> unit
(** [rect s x y width height color] fills a rectangle. *)

val circle : t -> int -> int -> int -> int -> unit
(** [circle s cx cy radius color] fills a disk. *)

val line : t -> int -> int -> int -> int -> int -> int -> unit
(** [line s x1 y1 x2 y2 width color] draws a round-ended stroke. *)

val text : t -> int -> int -> int -> int -> string -> unit
(** [text s x y scale color str] draws one line of ASCII at positive integer
    scale. Glyphs are 5 by 7 with an advance of 6, before scaling. *)

val text_width : int -> string -> int
(** [text_width scale str] excludes the final inter-character gap. *)
