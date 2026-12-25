open Surface

type endpoint = Origin | Destination
type t = { origin : int; dest : int; step_free : bool; picking : endpoint option }

let width, height = (360, 600)
let initial = { origin = 0; dest = 7; step_free = false; picking = None }
let name = List.nth Network.stops
let route s =
  (* The demo network is connected in both modes; the tests check every pair. *)
  Option.get (Router.shortest s.origin s.dest ~step_free:s.step_free)

let duration legs = List.fold_left (fun n leg -> n + leg.Network.minutes) 0 legs
let summary s =
  let legs = route s in
  let stops = name s.origin :: List.map (fun leg -> name leg.Network.dst) legs in
  Printf.sprintf "%s. %d minutes. %s" (String.concat " to " stops) (duration legs)
    (if s.step_free then "Step-free" else "Fastest")

(* Drawing, pointer hit tests and keyboard controls use the same rectangles. *)
let buttons s =
  match s.picking with
  | None ->
      [ ("From: " ^ name s.origin, 12, 64, 140, 54, {s with picking = Some Origin});
        ("Swap stations", 154, 64, 52, 54, {s with origin = s.dest; dest = s.origin});
        ("To: " ^ name s.dest, 208, 64, 140, 54, {s with picking = Some Destination});
        ("Step-free only", 12, 124, 336, 46, {s with step_free = not s.step_free}) ]
  | Some endpoint ->
      ("Cancel", 12, 532, 336, 52, {s with picking = None}) ::
      List.mapi (fun i label ->
        let state = match endpoint with
          | Origin -> {s with origin = i; picking = None}
          | Destination -> {s with dest = i; picking = None}
        in
        (label, 12, 76 + (i * 56), 336, 52, state)) Network.stops

let controls s = List.map (fun (l,x,y,w,h,_) -> (l,x,y,w,h)) (buttons s)
let tap s px py =
  match List.find_opt (fun (_,x,y,w,h,_) ->
    px >= x && px < x + w && py >= y && py < y + h) (buttons s) with
  | Some (_,_,_,_,_,next) -> next
  | None -> s

let ink, paper, white = (0x103538, 0xf7f5e9, 0xffffff)
let muted, faint, amber = (0x456163, 0xd7dfd7, 0xffcb52)
let color = function "Coral" -> 0xe04331 | "Jade" -> 0x008363 | _ -> 0x5452c4
let centered image x y scale fg label =
  text image (x - text_width scale label / 2) y scale fg label

let draw_map image s legs =
  let points = [| (36,292); (108,220); (108,364); (180,292);
                  (252,220); (180,364); (252,364); (324,292) |] in
  let draw_link w fg leg =
    let x,y = points.(leg.Network.src) and u,v = points.(leg.dst) in
    line image x y u v w fg
  in
  List.iter (fun leg ->
    if leg.Network.src < leg.dst && (not s.step_free || leg.step_free) then
      draw_link 5 faint leg) Network.legs;
  List.iter (fun leg -> draw_link 8 (color leg.Network.line) leg) legs;
  Array.iteri (fun i (x,y) ->
    let terminal = i = s.origin || i = s.dest in
    circle image x y (if terminal then 12 else 8) ink;
    circle image x y (if terminal then 7 else 4) (if terminal then amber else white);
    let tx, ty = match i with
      | 0 -> (43,226) | 7 -> (317,226) | 3 -> (180,244)
      | 2 -> (78,382) | 5 -> (180,382) | 6 -> (282,382)
      | _ -> (x,190)
    in
    let label = name i in
    rect image (tx - text_width 2 label / 2 - 2) (ty - 2) (text_width 2 label + 4) 18 paper;
    centered image tx ty 2 ink label) points

let draw_trip image s =
  let legs = route s in
  List.iter (fun (x,label,station) ->
    rect image x 64 140 54 ink;
    rect image (x+2) 66 136 50 white;
    text image (x+10) 72 2 muted label;
    text image (x+10) 95 2 ink (name station);
    line image (x+112) 87 (x+118) 93 3 ink;
    line image (x+118) 93 (x+124) 87 3 ink)
    [12,"From",s.origin; 208,"To",s.dest];
  List.iter (fun (y,direction) ->
    let x = 180 + (12 * direction) in
    line image 168 y 192 y 3 ink;
    line image x y (x - 6 * direction) (y - 6 * direction) 3 ink)
    [85,1; 97,-1];
  text image 20 140 2 ink "Step-free only";
  rect image 288 132 54 28 (if s.step_free then ink else muted);
  rect image (if s.step_free then 317 else 291) 135 22 22 (if s.step_free then amber else white);
  rect image 12 170 336 2 faint;
  draw_map image s legs;
  rect image 0 418 width 182 ink;
  text image 18 437 3 amber (Printf.sprintf "%d min" (duration legs));
  let count = List.length legs in
  let caption = if count = 0 then "Same station" else
    Printf.sprintf "%d stop%s" count (if count = 1 then "" else "s") in
  text image (342 - text_width 2 caption) 443 2 white caption;
  if count = 0 then text image 18 497 2 white "You're already there."
  else
    List.iteri (fun i leg ->
      let y = 478 + i * min 27 (98 / max 1 (count - 1)) in
      rect image 18 y 8 14 (color leg.Network.line);
      text image 34 y 2 white leg.line;
      text image 132 y 2 white (name leg.dst);
      text image 284 y 2 white (Printf.sprintf "%d min" leg.minutes)) legs

let render s =
  let image = create width height paper in
  rect image 0 0 width 50 ink;
  let title = match s.picking with
    | None -> "Switchyard" | Some Origin -> "Travel from" | Some Destination -> "Travel to" in
  text image 16 14 3 white title;
  List.iteri (fun i line_name -> rect image (282 + i * 23) 16 17 17 (color line_name))
    ["Coral"; "Jade"; "Indigo"];
  (match s.picking with
   | None -> draw_trip image s
   | Some endpoint ->
       let selected = if endpoint = Origin then s.origin else s.dest in
       List.iter (fun (label,x,y,w,h,_) ->
         let active = label = name selected in
         rect image x y w h (if active then amber else if label = "Cancel" then ink else white);
         text image (x+14) (y+16) 3 (if label = "Cancel" then white else ink) label;
         if active then circle image 320 (y+26) 7 ink) (buttons s));
  pixels image
