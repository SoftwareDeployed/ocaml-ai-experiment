open Js_of_ocaml

(* The browser is a frame sink, just like the two native hosts. Transparent
   buttons reuse OCaml's hit boxes and add focus, labels and keyboard input. *)
let () =
  let open Js.Unsafe in
  let element id = Dom_html.getElementById_exn id in
  let canvas = element "screen" and controls = element "controls" in
  let context = meth_call canvas "getContext" [| inject (Js.string "2d") |] in
  let frame = meth_call context "createImageData"
      [| inject Switchyard.width; inject Switchyard.height |] in
  let render state =
    let pixels = Typed_array.Bytes.to_uint8Array (Switchyard.render state) in
    ignore (meth_call (get frame "data") "set" [| inject pixels |]);
    ignore (meth_call context "putImageData" [| inject frame; inject 0; inject 0 |]);
    set (element "summary") "textContent" (Js.string (Switchyard.summary state))
  in
  let rec display state focus =
    render state;
    set controls "textContent" (Js.string "");
    let buttons = Switchyard.controls state in
    List.iteri (fun i (label,x,y,w,h) ->
      let button = Dom_html.createButton Dom_html.document in
      let style = Printf.sprintf "left:%g%%;top:%g%%;width:%g%%;height:%g%%"
          (float x /. 3.6) (float y /. 6.) (float w /. 3.6) (float h /. 6.) in
      set button "style" (Js.string style);
      set button "textContent" (Js.string label);
      set button "onclick" (Js.wrap_callback (fun _ ->
          let next = Switchyard.tap state (x + w/2) (y + h/2) in
          let same_view = List.length buttons = List.length (Switchyard.controls next) in
          display next (Some (if same_view then i else 0))));
      Dom.appendChild controls button;
      if focus = Some i then ignore (meth_call button "focus" [||])) buttons
  in
  display Switchyard.initial None;
  set (element "status") "hidden" Js._true
