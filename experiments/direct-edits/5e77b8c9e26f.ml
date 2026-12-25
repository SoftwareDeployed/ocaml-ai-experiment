open Js_of_ocaml

let set_text element text =
  Js.Unsafe.set element "textContent" (Js.string text)

let populate select index =
  List.iter (fun name ->
    let option = Dom_html.createOption Dom_html.document in
    set_text option name;
    Dom.appendChild select option
  ) Network.stops;
  Js.Unsafe.set select "selectedIndex" index

let selected select : int = Js.Unsafe.get select "selectedIndex"

let listen element event action =
  let handler = Dom_html.handler (fun _ -> action (); Js._true) in
  ignore (Dom_html.addEventListener element event handler Js._false)

let () =
  let get = Dom_html.getElementById in
  let origin = get "from" and dest = get "to" in
  let step = get "step" and swap = get "swap" in
  let route = get "route" and delta = get "delta" in
  populate origin Trip.initial.origin;
  populate dest Trip.initial.dest;
  Js.Unsafe.set step "checked" Js._false;
  let render () =
    let start = selected origin and finish = selected dest in
    let path step_free = Option.get (Router.shortest start finish ~step_free) in
    let fastest = path false and accessible = path true in
    let legs = if Js.to_bool (Js.Unsafe.get step "checked") then accessible else fastest in
    let names = Trip.name start :: List.map (fun leg -> Trip.name leg.Network.dst) legs in
    set_text route (Printf.sprintf "%s | %d min" (String.concat " > " names) (Trip.duration legs));
    set_text delta (Printf.sprintf "+%d min" (Trip.duration accessible - Trip.duration fastest))
  in
  List.iter (fun element -> listen element Dom_html.Event.change render) [origin; dest; step];
  listen swap Dom_html.Event.click (fun () ->
    let start = selected origin in
    Js.Unsafe.set origin "selectedIndex" (selected dest);
    Js.Unsafe.set dest "selectedIndex" start;
    render ());
  render ()
