open Network

(* Independent all-pairs distance oracle: Floyd-Warshall. *)
let oracle step_free =
  let d = Array.make_matrix size size (max_int / 2) in
  for i = 0 to size - 1 do
    d.(i).(i) <- 0
  done;
  List.iter
    (fun leg ->
      if not step_free || leg.step_free then
        d.(leg.src).(leg.dst) <- min d.(leg.src).(leg.dst) leg.minutes)
    legs;
  for k = 0 to size - 1 do
    for i = 0 to size - 1 do
      for j = 0 to size - 1 do
        d.(i).(j) <- min d.(i).(j) (d.(i).(k) + d.(k).(j))
      done
    done
  done;
  d

let check_pairs step_free =
  let distances = oracle step_free in
  let follow (station, elapsed) leg =
    assert (leg.src = station && List.mem leg legs);
    assert (not step_free || leg.step_free);
    (leg.dst, elapsed + leg.minutes)
  in
  for i = 0 to size - 1 do
    for j = 0 to size - 1 do
      let route = Option.get (Router.shortest i j ~step_free) in
      assert (List.fold_left follow (i, 0) route = (j, distances.(i).(j)));
      assert ((i = j) = (route = []))
    done
  done

let () =
  assert (size = 8);
  List.iter
    (fun leg ->
      assert (valid leg.src && valid leg.dst && leg.minutes > 0);
      assert (List.mem { leg with src = leg.dst; dst = leg.src } legs))
    legs;
  List.iter check_pairs [ false; true ];
  let prefix =
    {|{"stops":["Harbor","Market","Museum","Central","Garden","Library","Stadium","Summit"],|}
  in
  assert (Planner.plan 0 7 false = prefix ^
    {|"path":[0,1,3,6,7],"minutes":12,"legs":[{"from":0,"to":1,"line":"Coral","minutes":3},{"from":1,"to":3,"line":"Coral","minutes":3},{"from":3,"to":6,"line":"Coral","minutes":3},{"from":6,"to":7,"line":"Coral","minutes":3}]}|});
  assert (Planner.plan 0 7 true = prefix ^
    {|"path":[0,2,5,6,7],"minutes":14,"legs":[{"from":0,"to":2,"line":"Jade","minutes":4},{"from":2,"to":5,"line":"Indigo","minutes":4},{"from":5,"to":6,"line":"Indigo","minutes":3},{"from":6,"to":7,"line":"Coral","minutes":3}]}|});
  assert (Planner.plan 3 3 true = prefix ^ {|"path":[3],"minutes":0,"legs":[]}|});
  let error = {|{"error":"Invalid station"}|} in
  assert (Planner.plan (-1) 0 false = error);
  assert (Planner.plan 0 size true = error)

(* Native menus dispatch a semantic selection, not a synthetic pixel tap. *)
let () =
  let open Trip in
  let trip = initial |> update Toggle_step_free |> update Swap in
  assert (trip.origin = 7 && trip.dest = 0 && trip.step_free);
  assert (duration (route trip) = 14);
  assert (update (From (-1)) trip = trip && update (To size) trip = trip);
  let distances = oracle true in
  for i = 0 to size - 1 do
    for j = 0 to size - 1 do
      let selected = trip |> update (From i) |> update (To j) in
      assert (selected.origin = i && selected.dest = j && selected.step_free);
      assert (duration (route selected) = distances.(i).(j))
    done
  done

let () =
  let open Apple_screen in
  let first = view ~compact:false Trip.initial in
  assert (first.options = Array.of_list stops && first.duration = "12 min");
  assert (first.controls = [|
    [| Picker (Origin, "From", 0); Button (Reverse, "Swap stations", "arrow.left.arrow.right");
       Picker (Destination, "To", 7) |]; [| Toggle (Accessible, "Step-free only", false) |] |]);
  let accessible = dispatch Accessible 1 Trip.initial in
  assert (dispatch Accessible 1 accessible = accessible);
  let phone = view ~compact:true accessible in
  assert (phone.duration = "14 min" && phone.description = Trip.summary accessible);
  assert (Array.map (fun row -> row.station) phone.rows = [|"Museum"; "Library"; "Stadium"; "Summit"|]);
  let active = Array.to_list phone.links |> List.filter (fun link -> link.rgb >= 0) in
  assert (List.map (fun link -> link.dst) active = [2; 5; 6; 7]);
  let same = accessible |> dispatch Reverse 0 |> dispatch Origin 0 |> view ~compact:false in
  assert (same.rows = [||] && same.duration = "0 min" && same.stations.(0).terminal)

(* Use the same hit targets as the bridge's accessible buttons. *)
let press label screen =
  match List.find_opt (fun (l, _, _, _, _) -> l = label) (Switchyard.controls screen) with
  | None -> failwith ("Missing control: " ^ label)
  | Some (_, x, y, w, h) -> Switchyard.tap screen (x + w / 2) (y + h / 2)

let () =
  let open Switchyard in
  assert (summary initial =
    "Harbor to Market to Central to Stadium to Summit. 12 minutes. Fastest");
  let pixels = render initial in
  assert (Bytes.length pixels = width * height * 4);
  for i = 0 to width * height - 1 do
    assert (Bytes.get_uint8 pixels (4 * i + 3) = 255)
  done;
  assert (Bytes.equal (render (tap initial (-1) 90)) pixels);
  let accessible = press "Step-free only" initial in
  assert (summary accessible =
    "Harbor to Museum to Library to Stadium to Summit. 14 minutes. Step-free");
  assert (summary accessible = Trip.summary (Trip.update Toggle_step_free Trip.initial));
  assert (not (Bytes.equal (render accessible) pixels));
  assert (summary (press "Step-free only" accessible) = summary initial);
  let swapped = press "Swap stations" accessible in
  assert (summary swapped =
    "Summit to Stadium to Library to Museum to Harbor. 14 minutes. Step-free");
  let picker = press "From: Summit" swapped in
  let labels = List.map (fun (l, _, _, _, _) -> l) (controls picker) in
  assert (List.sort compare labels = List.sort compare ("Cancel" :: stops));
  let trip = render swapped in
  assert (not (Bytes.equal (render picker) trip));
  let cancelled = press "Cancel" picker in
  assert (Bytes.equal (render cancelled) trip);
  let changed = cancelled |> press "From: Summit" |> press "Museum" in
  assert (summary changed = "Museum to Harbor. 4 minutes. Step-free");
  let same = changed |> press "To: Harbor" |> press "Museum" in
  assert (summary same = "Museum. 0 minutes. Step-free");
  assert (not (Bytes.equal (render same) (render changed)))
