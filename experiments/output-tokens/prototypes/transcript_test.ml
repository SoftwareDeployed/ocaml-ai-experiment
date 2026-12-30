open Auth

type snapshot = { user : user; state : auth_state } [@@deriving json]

let admin = { id = "u1"; role = "admin" }
let show label value = Printf.printf "%s: %s\n" label value
let parse = Melange_json.of_string

let () =
  show "embedded" (Melange_json.to_string (snapshot_to_json { user = admin; state = Authenticated admin }));
  show "extra field" (user_of_json (parse {|{"id":"u1","role":"admin","extra":1}|})).id;
  show "bad payload"
    (match auth_state_of_json (parse {|["Anonymous",null]|}) with
     | _ -> "accepted"
     | exception Melange_json.Of_json_error _ -> "refused")

let sessions store =
  let app =
    Server_builder.(
      make ~doc_root:"." ()
      |> AuthSession.with_sessions ~store ~secret:(String.make 48 's')
      |> with_routes
           (AuthSession.routes ~sign_in:(fun _ -> Lwt.return (Ok admin)) ()
           @ [ Dream.get "/admin" (AuthSession.require_role ~role:"admin" (fun user _ -> Dream.respond user.id)) ])
      |> handler)
  in
  let call ?(headers = []) method_ target =
    let response = Lwt_main.run (app (Dream.request ~headers ~method_ ~target "")) in
    Printf.printf "%s %s -> %d %s\n" (Dream.method_to_string method_) target
      (Dream.status_to_int (Dream.status response))
      (Lwt_main.run (Dream.body response));
    match Dream.header response "Set-Cookie" with
    | Some cookie -> [ "Cookie", List.hd (String.split_on_char ';' cookie) ]
    | None -> []
  in
  let origin = [ "Host", "example.org"; "Origin", "http://example.org" ] in
  show "probe sets a cookie" (string_of_bool (call `GET "/readyz" <> []));
  ignore (call `POST "/auth/sign-in");
  let before = call `GET "/admin" in
  let mine = call ~headers:(before @ origin) `POST "/auth/sign-in" @ origin in
  ignore (call ~headers:mine `GET "/auth/session");
  ignore (call ~headers:mine `GET "/admin");
  ignore (call ~headers:before `GET "/admin");
  let after = call ~headers:mine `POST "/auth/sign-out" in
  ignore (call ~headers:after `GET "/admin")

let () = List.iter sessions [ AuthSession.Memory; Cookie ]
