(* Called on the main thread. Each window has a separate OCaml state. *)
let start compact =
  let trip = ref Trip.initial in
  fun id selection ->
    (match id with
     | -1 -> () (* initial presentation *)
     | 0 -> trip := Apple_screen.dispatch Origin selection !trip
     | 1 -> trip := Apple_screen.dispatch Reverse selection !trip
     | 2 -> trip := Apple_screen.dispatch Destination selection !trip
     | 3 -> trip := Apple_screen.dispatch Accessible selection !trip
     | _ -> invalid_arg "unknown native control");
    Apple_screen.view ~compact !trip

let () = Callback.register "switchyard_window" start
