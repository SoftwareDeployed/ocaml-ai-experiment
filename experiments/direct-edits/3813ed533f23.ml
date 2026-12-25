open Js_of_ocaml

let set_text element text =
  Js.Unsafe.set element "textContent" (Js.string text)

let populate select index =
  List.iter (fun name ->
      let option = Dom_html.createOption Dom_html.document in
      set_text option name;
      Dom.appendChild select option)
    Network.stops;
  Js.Unsafe.set select "selectedIndex" index

let on element event action =
  ignore (Dom_html.addEventListener element event
            (Dom_html.handler (fun _ -> action (); Js._true)) Js._false)

let () =
  let get = Dom_html.getElementById in
  let origin = get "from" and dest = get "to" and step = get "step" in
  let route = get "route" and delta = get "delta" in
  populate origin Trip.initial.origin;
  populate dest Trip.initial.dest;
  Js.Unsafe.set step "checked" Js._false;
  let index select : int = Js.Unsafe.get select "selectedIndex" in
  let render () =
    let src = index origin and dst = index dest in
    let path step_free = Option.get (Router.shortest src dst ~step_free) in
    let fastest = path false and accessible = path true in
    let legs =
      if Js.to_bool (Js.Unsafe.get step "checked") then accessible else fastest
    in
    let names = Trip.name src :: List.map (fun leg -> Trip.name leg.Network.dst) legs in
    set_text route (Printf.sprintf "%s | %d min" (String.concat " > " names) (Trip.duration legs));
    set_text delta (Printf.sprintf "+%d min" (Trip.duration accessible - Trip.duration fastest))
  in
  List.iter (fun control -> on control Dom_html.Event.change render) [origin; dest; step];
  on (get "swap") Dom_html.Event.click (fun () ->
      let src = index origin in
      Js.Unsafe.set origin "selectedIndex" (index dest);
      Js.Unsafe.set dest "selectedIndex" src;
      render ());
  render ()
