open Network

let json_array render items =
  "[" ^ String.concat "," (List.map render items) ^ "]"

(* Station and line names are fixed ASCII words. *)
let stations = json_array (Printf.sprintf "%S") stops

let json_leg leg =
  Printf.sprintf {|{"from":%d,"to":%d,"line":%S,"minutes":%d}|}
    leg.src leg.dst leg.line leg.minutes

let plan origin destination step_free =
  match Router.shortest origin destination ~step_free with
  | None -> {|{"error":"Invalid station"}|}
  | Some route ->
      let path = origin :: List.map (fun leg -> leg.dst) route in
      let minutes = List.fold_left (fun n leg -> n + leg.minutes) 0 route in
      Printf.sprintf {|{"stops":%s,"path":%s,"minutes":%d,"legs":%s}|}
        stations (json_array string_of_int path) minutes (json_array json_leg route)
