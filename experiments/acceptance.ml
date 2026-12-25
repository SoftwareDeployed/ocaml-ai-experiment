(* Operator-only assertions for the case-insensitive keys task. Run against
   a frozen submission, never as part of the fixture's visible test suite. *)
let require condition message = if not condition then failwith message

let () =
  let open User_service in
  let directory = create () in
  let email = "Ed.D+Jobs@West-1.Example" and name = "  Ed D  " in
  let register_first () =
    match register directory ~email ~name with
    | Ok user -> user
    | Error _ -> failwith "rejected valid original"
  in
  let check_original user =
    require (User.email user = email) "original email spelling lost";
    require (User.name user = name) "original name lost"
  in
  let lookup key =
    match find directory ~email:key with
    | Some user -> check_original user
    | None -> failwith ("missing lookup: " ^ key)
  in
  check_original (register_first ());
  List.iter
    (fun key ->
      lookup key;
      require
        (register directory ~email:key ~name:"Replacement" = Error Already_exists)
        "duplicate not rejected";
      lookup email;
      lookup key)
    [ "ed.d+jobs@West-1.Example"; "Ed.D+Jobs@WEST-1.EXAMPLE";
      String.lowercase_ascii email; String.uppercase_ascii email; email ];
  let spaced = " " ^ email in
  require (find directory ~email:spaced = None) "lookup trimmed input";
  require (register directory ~email:spaced ~name = Error Invalid_email)
    "validation changed";
  require (find (create ()) ~email = None) "directories are not independent";
  let other = "ed.d+job@west-1.example" in
  require (Result.is_ok (register directory ~email:other ~name:"Other"))
    "distinct key rejected";
  lookup email;
  print_endline "Acceptance passed"
