type id = Origin | Reverse | Destination | Accessible
type widget =
  | Picker of id * string * int
  | Button of id * string * string
  | Toggle of id * string * bool

type station = { label : string; x : int; y : int; terminal : bool }
type link = { src : int; dst : int; rgb : int }
type row = { color : int; station : string; line : string; time : string }
type t = {
  title : string;
  options : string array;
  controls : widget array array;
  stations : station array;
  links : link array;
  description : string;
  duration : string;
  caption : string;
  rows : row array;
}

let dispatch id selection (s : Trip.t) =
  match id with
  | Origin -> Trip.update (From selection) s
  | Reverse -> Trip.update Swap s
  | Destination -> Trip.update (To selection) s
  | Accessible ->
      if s.step_free = (selection <> 0) then s else Trip.update Toggle_step_free s

let points = [| 0,50; 25,0; 25,100; 50,50; 75,0; 50,100; 75,100; 100,50 |]
let minutes n = Printf.sprintf "%d min" n

let view ~compact (s : Trip.t) =
  let options = Array.of_list Network.stops in
  let controls =
    [| [| Picker (Origin, "From", s.origin);
          Button (Reverse, "Swap stations", "arrow.left.arrow.right");
          Picker (Destination, "To", s.dest) |];
       [| Toggle (Accessible, "Step-free only", s.step_free) |] |]
  in
  let stations = Array.mapi (fun i label ->
      let x, y = points.(i) in
      { label; x; y; terminal = i = s.origin || i = s.dest }) options in
  let route = Trip.route s in
  let connection rgb (leg : Network.leg) = { src = leg.src; dst = leg.dst; rgb } in
  let background = Network.legs
    |> List.filter (fun (leg : Network.leg) -> leg.src < leg.dst && (not s.step_free || leg.step_free))
    |> List.map (connection (-1)) in
  let path = List.map (fun (leg : Network.leg) -> connection (Trip.color leg.line) leg) route in
  let rows = route |> List.map (fun (leg : Network.leg) ->
    { color = Trip.color leg.line; station = Trip.name leg.dst;
      line = if compact then leg.line else leg.line ^ " Line";
      time = minutes leg.minutes }) |> Array.of_list in
  let caption = match Array.length rows with
    | 0 -> "Already at destination"
    | 1 -> "1 stop"
    | n -> Printf.sprintf "%d stops" n in
  { title = "Switchyard"; options; controls; stations;
    links = Array.of_list (background @ path); description = Trip.summary s;
    duration = minutes (Trip.duration route); caption; rows }
