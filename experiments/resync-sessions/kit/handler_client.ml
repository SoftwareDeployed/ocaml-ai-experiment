(* A kit for tests prints what it sees: that is its work. *)
[@@@ocai.edge]

type t = { handler : Dream.handler; host : string; mutable cookie : string }

let make ?(host = "example.org") handler = { handler; host; cookie = "" }
let cookie client = client.cookie
let set_cookie client cookie = client.cookie <- cookie

let call ?(method_ = `GET) ?(headers = []) client target =
  let headers =
    ("Host", client.host)
    :: (if client.cookie = "" then headers else ("Cookie", client.cookie) :: headers)
  in
  let response = Dream.test client.handler (Dream.request ~method_ ~target ~headers "") in
  Option.iter
    (fun value -> client.cookie <- List.hd (String.split_on_char ';' value))
    (Dream.header response "Set-Cookie");
  let header name = Option.value ~default:"-" (Dream.header response name) in
  Printf.printf "%s %s %d %s %s %S\n" (Dream.method_to_string method_) target
    (Dream.status_to_int (Dream.status response))
    (header "Content-Type") (header "Location")
    (Lwt_main.run (Dream.body response))
