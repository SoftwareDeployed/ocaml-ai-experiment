(* Native hosts send pixel coordinates and receive the next opaque RGBA frame.
   A negative coordinate requests a redraw without changing the model. *)
let state = ref Switchyard.initial

let frame x y =
  state := Switchyard.tap !state x y;
  Switchyard.render !state

let () = Callback.register "switchyard_frame" frame
