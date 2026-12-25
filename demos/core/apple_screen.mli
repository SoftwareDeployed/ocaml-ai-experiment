(** A declarative screen consumed by the AppKit and UIKit adapters. The native
    bridge reads these variants and records in declaration order. *)
type id = Origin | Reverse | Destination | Accessible
type widget =
  | Picker of id * string * int
  | Button of id * string * string
  | Toggle of id * string * bool

type station = { label : string; x : int; y : int; terminal : bool }
type link = { src : int; dst : int; rgb : int }
type row = { color : int; station : string; line : string; time : string }
type t = {
  title : string;
  options : string array;
  controls : widget array array;
  stations : station array;
  links : link array;
  description : string;
  duration : string;
  caption : string;
  rows : row array;
}

val view : compact:bool -> Trip.t -> t
val dispatch : id -> int -> Trip.t -> Trip.t
