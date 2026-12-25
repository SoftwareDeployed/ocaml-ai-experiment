open User_service

let check_user user ~email ~name =
  assert (User.email user = email);
  assert (User.name user = name)

let test_registration () =
  let directory = create () in
  let email = "Ada.L+tag@Example-site.org" and name = " Ada " in
  let other = "ada.l+tag@example-site.org" in
  let user = Result.get_ok (register directory ~email ~name) in
  check_user user ~email ~name;
  assert (find directory ~email:other = None);
  assert (find directory ~email:(" " ^ email) = None);
  assert (find (create ()) ~email = None);
  let second = Result.get_ok (register directory ~email:other ~name:"Other") in
  check_user second ~email:other ~name:"Other";
  check_user (Option.get (find directory ~email)) ~email ~name

let test_invalid_emails () =
  let directory = create () in
  List.iter
    (fun email ->
      assert (register directory ~email ~name:"Ada" = Error Invalid_email);
      assert (find directory ~email = None))
    [ ""; "a"; "@b.com"; "a@@b.com"; "a@b"; "a@b."; "a..b@c.com";
      "a@b..com"; "a@-b.com"; "a@b-.com"; "a@b_c.com"; "é@b.com";
      " a@b.com"; "a@b.com " ]

let duplicate_preserves_user =
  QCheck.Test.make ~name:"duplicate registration preserves the first name"
    ~count:200 QCheck.(pair (int_bound 9999) string)
    (fun (id, name) ->
      let directory = create () in
      let email = Printf.sprintf "user%d@example.org" id in
      Result.is_ok (register directory ~email ~name)
      && register directory ~email ~name:(name ^ "!") = Error Already_exists
      && match find directory ~email with
         | Some user -> User.email user = email && User.name user = name
         | None -> false)

let () =
  test_registration ();
  test_invalid_emails ();
  QCheck.Test.check_exn ~rand:(Random.State.make [| 42 |]) duplicate_preserves_user
