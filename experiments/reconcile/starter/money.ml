type t = int

let parse s =
  match String.split_on_char '.' s with
  | [whole; frac] when String.length frac = 2 ->
      100 * int_of_string whole + int_of_string frac
  | _ -> invalid_arg "expected an amount with two decimal places"

let format cents = Printf.sprintf "%d.%02d" (cents / 100) (cents mod 100)
