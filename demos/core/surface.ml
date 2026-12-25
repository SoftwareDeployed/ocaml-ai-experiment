type t = { width : int; height : int; data : bytes }

let pixels s = s.data
let rgba rgb = Int32.logor (Int32.shift_left (Int32.of_int rgb) 8) 0xffl

let fill s x y w h ink =
  (* Cap the origin before adding a positive extent, so it cannot wrap. *)
  if w > 0 && h > 0 then (
    let stop p n limit = min limit (min p (max_int - n) + n) in
    let left = max 0 x and right = stop x w s.width in
    if left < right then
      for row = max 0 y to stop y h s.height - 1 do
        let base = row * s.width in
        for i = base + left to base + right - 1 do
          Bytes.set_int32_be s.data (4 * i) ink
        done
      done)

let rect s x y w h color = fill s x y w h (rgba color)

let create width height background =
  if width < 0 || height < 0 || width > Sys.max_string_length / 4 / max 1 height
  then invalid_arg "Surface.create: invalid dimensions";
  let s = { width; height; data = Bytes.create (4 * width * height) } in
  rect s 0 0 width height background;
  s

(* A disk is a stroke with coincident endpoints. Test pixel centers against
   the closest point on the segment, visiting only its clipped bounds. *)
let stroke s x1 y1 x2 y2 offset radius color =
  let ink = rgba color in
  let coord i = float_of_int i +. offset in
  let x1 = coord x1 and y1 = coord y1 and x2 = coord x2 and y2 = coord y2 in
  let dx = x2 -. x1 and dy = y2 -. y1 in
  let length2 = (dx *. dx) +. (dy *. dy) in
  let inv = if length2 = 0. then 0. else 1. /. length2 in
  let bounds limit a b =
    let clip f = int_of_float (Float.max 0. (Float.min (float_of_int limit) f)) in
    (clip (ceil (Float.min a b -. radius)), clip (Float.max a b +. radius +. 1.))
  in
  let left, right = bounds s.width x1 x2 and top, bottom = bounds s.height y1 y2 in
  let r2 = radius *. radius in
  for y = top to bottom - 1 do
    let py = float_of_int y -. y1 in
    for x = left to right - 1 do
      let px = float_of_int x -. x1 in
      let t = Float.max 0. (Float.min 1. (((px *. dx) +. (py *. dy)) *. inv)) in
      let u = px -. (t *. dx) and v = py -. (t *. dy) in
      if (u *. u) +. (v *. v) <= r2 then
        Bytes.set_int32_be s.data (4 * ((y * s.width) + x)) ink
    done
  done

let circle s x y radius color =
  if radius >= 0 then stroke s x y x y 0. (float_of_int radius) color

let line s x1 y1 x2 y2 width color =
  if width > 0 then
    let offset = if width mod 2 = 0 then 0.5 else 0. in
    stroke s x1 y1 x2 y2 offset (float_of_int width /. 2.) color

(* Seven rows, top to bottom. The five bits in each row run from 16 at
   the left edge to 1 at the right edge. *)
let glyph = function
  | 'A' -> [|14; 17; 17; 31; 17; 17; 17|]
  | 'B' -> [|30; 17; 17; 30; 17; 17; 30|]
  | 'C' -> [|14; 17; 16; 16; 16; 17; 14|]
  | 'D' -> [|28; 18; 17; 17; 17; 18; 28|]
  | 'E' -> [|31; 16; 16; 30; 16; 16; 31|]
  | 'F' -> [|31; 16; 16; 30; 16; 16; 16|]
  | 'G' -> [|14; 17; 16; 23; 17; 17; 14|]
  | 'H' -> [|17; 17; 17; 31; 17; 17; 17|]
  | 'I' -> [|14; 4; 4; 4; 4; 4; 14|]
  | 'J' -> [|7; 2; 2; 2; 2; 18; 12|]
  | 'K' -> [|17; 18; 20; 24; 20; 18; 17|]
  | 'L' -> [|16; 16; 16; 16; 16; 16; 31|]
  | 'M' -> [|17; 27; 21; 21; 17; 17; 17|]
  | 'N' -> [|17; 25; 25; 21; 19; 19; 17|]
  | 'O' -> [|14; 17; 17; 17; 17; 17; 14|]
  | 'P' -> [|30; 17; 17; 30; 16; 16; 16|]
  | 'Q' -> [|14; 17; 17; 17; 21; 18; 13|]
  | 'R' -> [|30; 17; 17; 30; 20; 18; 17|]
  | 'S' -> [|15; 16; 16; 14; 1; 1; 30|]
  | 'T' -> [|31; 4; 4; 4; 4; 4; 4|]
  | 'U' -> [|17; 17; 17; 17; 17; 17; 14|]
  | 'V' -> [|17; 17; 17; 17; 10; 10; 4|]
  | 'W' -> [|17; 17; 17; 21; 21; 27; 17|]
  | 'X' -> [|17; 17; 10; 4; 10; 17; 17|]
  | 'Y' -> [|17; 17; 10; 4; 4; 4; 4|]
  | 'Z' -> [|31; 1; 2; 4; 8; 16; 31|]
  | 'a' -> [|0; 0; 14; 1; 15; 17; 15|]
  | 'b' -> [|16; 16; 22; 25; 17; 17; 30|]
  | 'c' -> [|0; 0; 15; 16; 16; 16; 15|]
  | 'd' -> [|1; 1; 13; 19; 17; 17; 15|]
  | 'e' -> [|0; 0; 14; 17; 31; 16; 14|]
  | 'f' -> [|6; 9; 8; 30; 8; 8; 8|]
  | 'g' -> [|0; 0; 15; 17; 15; 1; 14|]
  | 'h' -> [|16; 16; 22; 25; 17; 17; 17|]
  | 'i' -> [|4; 0; 12; 4; 4; 4; 14|]
  | 'j' -> [|2; 0; 6; 2; 2; 18; 12|]
  | 'k' -> [|16; 16; 18; 20; 24; 20; 18|]
  | 'l' -> [|12; 4; 4; 4; 4; 4; 14|]
  | 'm' -> [|0; 0; 26; 21; 21; 21; 21|]
  | 'n' -> [|0; 0; 22; 25; 17; 17; 17|]
  | 'o' -> [|0; 0; 14; 17; 17; 17; 14|]
  | 'p' -> [|0; 0; 30; 17; 30; 16; 16|]
  | 'q' -> [|0; 0; 15; 17; 15; 1; 1|]
  | 'r' -> [|0; 0; 22; 25; 16; 16; 16|]
  | 's' -> [|0; 0; 15; 16; 14; 1; 30|]
  | 't' -> [|0; 8; 30; 8; 8; 9; 6|]
  | 'u' -> [|0; 0; 17; 17; 17; 19; 13|]
  | 'v' -> [|0; 0; 17; 17; 17; 10; 4|]
  | 'w' -> [|0; 0; 17; 17; 21; 21; 10|]
  | 'x' -> [|0; 0; 17; 10; 4; 10; 17|]
  | 'y' -> [|0; 0; 17; 17; 15; 1; 14|]
  | 'z' -> [|0; 0; 31; 2; 4; 8; 31|]
  | '0' -> [|14; 17; 19; 21; 25; 17; 14|]
  | '1' -> [|4; 12; 4; 4; 4; 4; 14|]
  | '2' -> [|14; 17; 1; 2; 4; 8; 31|]
  | '3' -> [|30; 1; 1; 14; 1; 1; 30|]
  | '4' -> [|2; 6; 10; 18; 31; 2; 2|]
  | '5' -> [|31; 16; 16; 30; 1; 1; 30|]
  | '6' -> [|6; 8; 16; 30; 17; 17; 14|]
  | '7' -> [|31; 1; 2; 4; 8; 8; 8|]
  | '8' -> [|14; 17; 17; 14; 17; 17; 14|]
  | '9' -> [|14; 17; 17; 15; 1; 2; 12|]
  | ' ' -> [|0; 0; 0; 0; 0; 0; 0|]
  | '.' -> [|0; 0; 0; 0; 0; 0; 4|]
  | ',' -> [|0; 0; 0; 0; 0; 4; 8|]
  | '!' -> [|4; 4; 4; 4; 4; 0; 4|]
  | ':' -> [|0; 0; 4; 0; 0; 4; 0|]
  | ';' -> [|0; 0; 4; 0; 0; 4; 8|]
  | '-' -> [|0; 0; 0; 31; 0; 0; 0|]
  | '+' -> [|0; 4; 4; 31; 4; 4; 0|]
  | '/' -> [|1; 2; 2; 4; 8; 8; 16|]
  | '\\' -> [|16; 8; 8; 4; 2; 2; 1|]
  | '(' -> [|2; 4; 8; 8; 8; 4; 2|]
  | ')' -> [|8; 4; 2; 2; 2; 4; 8|]
  | '<' -> [|0; 2; 4; 8; 4; 2; 0|]
  | '>' -> [|0; 8; 4; 2; 4; 8; 0|]
  | '[' -> [|14; 8; 8; 8; 8; 8; 14|]
  | ']' -> [|14; 2; 2; 2; 2; 2; 14|]
  | '=' -> [|0; 0; 31; 0; 31; 0; 0|]
  | '_' -> [|0; 0; 0; 0; 0; 0; 31|]
  | '\'' -> [|4; 4; 0; 0; 0; 0; 0|]
  | '"' -> [|10; 10; 0; 0; 0; 0; 0|]
  | '#' -> [|10; 10; 31; 10; 31; 10; 10|]
  | '%' -> [|25; 26; 2; 4; 8; 11; 19|]
  | '&' -> [|12; 18; 20; 8; 21; 18; 13|]
  | '*' -> [|0; 21; 14; 31; 14; 21; 0|]
  | '|' -> [|4; 4; 4; 4; 4; 4; 4|]
  | _ -> [|14; 17; 1; 2; 4; 0; 4|] (* ? *)

let text_width scale str = max 0 ((6 * String.length str) - 1) * scale

let text s x y scale color str =
  let ink = rgba color in
  if scale > 0 then
    String.iteri
      (fun i c ->
        let left = x + (i * 6 * scale) in
        if left < s.width && left + (5 * scale) > 0 then
          let rows = glyph c in
          for row = 0 to 6 do
            for col = 0 to 4 do
              if rows.(row) land (16 lsr col) <> 0 then
                fill s (left + (col * scale)) (y + (row * scale)) scale scale ink
            done
          done)
      str
