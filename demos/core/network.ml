let stops =
  [ "Harbor"; "Market"; "Museum"; "Central"; "Garden"; "Library"; "Stadium"; "Summit" ]

let size = List.length stops
let valid i = 0 <= i && i < size

type leg = {
  src : int;
  dst : int;
  line : string;
  minutes : int;
  step_free : bool;
}

let legs =
  let link line src dst minutes step_free =
    { src; dst; line; minutes; step_free }
  in
  [
    link "Coral" 0 1 3 true;
    link "Coral" 1 3 3 false;
    link "Coral" 3 6 3 false;
    link "Coral" 6 7 3 true;
    link "Jade" 0 2 4 true;
    link "Jade" 2 3 4 true;
    link "Jade" 3 4 2 true;
    link "Jade" 4 7 6 true;
    link "Indigo" 1 2 2 true;
    link "Indigo" 2 5 4 true;
    link "Indigo" 5 6 3 true;
    link "Indigo" 6 4 2 true;
  ]
  |> List.concat_map (fun leg ->
         [ leg; { leg with src = leg.dst; dst = leg.src } ])
