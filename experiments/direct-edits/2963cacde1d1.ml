open Js_of_ocaml

let set_text element text =
  Js.Unsafe.set element "textContent" (Js.string text)

let station_select id initial =
  let select = Dom_html.getElementById id in
  List.iter (fun name ->
    let option = Dom_html.createOption Dom_html.document in
    set_text option name;
    Dom.appendChild select option
  ) Network.stops;
  Js.Unsafe.set select "selectedIndex" initial;
  select

let index select : int = Js.Unsafe.get select "selectedIndex"

let listen element event action =
  let handler = Dom_html.handler (fun _ -> action (); Js._true) in
  ignore (Dom_html.addEventListener element event handler Js._false)

let () =
  let from = station_select "from" Trip.initial.origin in
  let dest = station_select "to" Trip.initial.dest in
  let step = Dom_html.getElementById "step" in
  let route = Dom_html.getElementById "route" in
  let delta = Dom_html.getElementById "delta" in
  let render () =
    let trip = Trip.initial
      |> Trip.update (Trip.From (index from))
      |> Trip.update (Trip.To (index dest)) in
    let fastest = Trip.route trip in
    let accessible = Trip.route (Trip.update Trip.Toggle_step_free trip) in
    let legs = if Js.to_bool (Js.Unsafe.get step "checked") then accessible else fastest in
    let names = Trip.name trip.origin :: List.map (fun leg -> Trip.name leg.Network.dst) legs in
    set_text route (Printf.sprintf "%s | %d min" (String.concat " > " names) (Trip.duration legs));
    set_text delta (Printf.sprintf "+%d min" (Trip.duration accessible - Trip.duration fastest))
  in
  List.iter (fun el -> listen el Dom_html.Event.change render) [from; dest; step];
  listen (Dom_html.getElementById "swap") Dom_html.Event.click (fun () ->
    let old_from = index from in
    Js.Unsafe.set from "selectedIndex" (index dest);
    Js.Unsafe.set dest "selectedIndex" old_from;
    render ());
  render ()
