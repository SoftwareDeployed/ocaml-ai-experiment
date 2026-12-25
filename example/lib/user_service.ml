type t = (string, User.t) Hashtbl.t
type error = Invalid_email | Already_exists

let create () = Hashtbl.create 16
let find t ~email = Hashtbl.find_opt t email

let alphanumeric = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' -> true
  | _ -> false

let valid_segment s =
  s <> ""
  && String.for_all
       (function '_' | '+' | '-' -> true | c -> alphanumeric c)
       s

let valid_label s =
  s <> ""
  && s.[0] <> '-'
  && s.[String.length s - 1] <> '-'
  && String.for_all (fun c -> alphanumeric c || c = '-') s

let valid_email email =
  match String.split_on_char '@' email with
  | [ local; domain ] ->
      List.for_all valid_segment (String.split_on_char '.' local)
      && String.contains domain '.'
      && List.for_all valid_label (String.split_on_char '.' domain)
  | _ -> false

let register t ~email ~name =
  if not (valid_email email) then Error Invalid_email
  else if Hashtbl.mem t email then Error Already_exists
  else
    let user = User.create ~email ~name in
    Hashtbl.add t email user;
    Ok user
