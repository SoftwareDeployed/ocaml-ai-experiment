type t = { origin : int; dest : int; step_free : bool }
type action = From of int | To of int | Swap | Toggle_step_free

let initial = { origin = 0; dest = 7; step_free = false }
let update action s =
  match action with
  | From i when Network.valid i -> { s with origin = i }
  | To i when Network.valid i -> { s with dest = i }
  | From _ | To _ -> s
  | Swap -> { s with origin = s.dest; dest = s.origin }
  | Toggle_step_free -> { s with step_free = not s.step_free }

let name = List.nth Network.stops
let route s =
  (* The demo network is connected in both modes; tests check every pair. *)
  Option.get (Router.shortest s.origin s.dest ~step_free:s.step_free)

let duration legs = List.fold_left (fun n leg -> n + leg.Network.minutes) 0 legs
let summary s =
  let legs = route s in
  let stops = name s.origin :: List.map (fun leg -> name leg.Network.dst) legs in
  Printf.sprintf "%s. %d minutes. %s" (String.concat " to " stops) (duration legs)
    (if s.step_free then "Step-free" else "Fastest")

let color = function "Coral" -> 0xe04331 | "Jade" -> 0x008363 | _ -> 0x5452c4
