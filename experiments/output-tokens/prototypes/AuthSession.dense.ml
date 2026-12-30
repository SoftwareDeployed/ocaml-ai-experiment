open Dream
open Auth
open Lwt.Infix

type store = Memory | Cookie | Sql

let field = "resync.auth"
let encode state = Melange_json.to_string (auth_state_to_json state)

let decode text =
  try auth_state_of_json (Melange_json.of_string text)
  with Melange_json.(Of_json_error _ | Of_string_error _) -> Anonymous

let middleware ?(store = Memory) ?(lifetime = 1209600.) () =
  match store with
  | Memory -> memory_sessions ~lifetime ()
  | Cookie -> cookie_sessions ~lifetime
  | Sql -> sql_sessions ~lifetime

let state request =
  match session_field request field with Some text -> decode text | None -> Anonymous

let user request = match state request with Authenticated user -> Some user | Anonymous -> None

let sign_in request user =
  invalidate_session request >>= fun () ->
  set_session_field request field (encode (Authenticated user))

let sign_out = invalidate_session

let require ?redirect_to handler request =
  match user request, redirect_to with
  | Some user, _ -> handler user request
  | _, Some location -> redirect request location
  | _ -> empty `Unauthorized

let require_role ~role ?redirect_to handler =
  require ?redirect_to (fun user request ->
      if user.role = role then handler user request else empty `Forbidden)

let reply state = json (encode state)

let routes ?(path = "/auth") ~sign_in:identify () =
  [ get (path ^ "/session") (fun request -> reply (state request));
    scope path [ origin_referrer_check ]
      [ post "/sign-in" (fun request ->
            identify request >>= function
            | Ok user -> sign_in request user >>= fun () -> reply (Authenticated user)
            | Error message ->
              json ~status:`Unauthorized
                (Melange_json.to_string (`Assoc [ "error", `String message ])));
        post "/sign-out" (fun request -> sign_out request >>= fun () -> reply Anonymous) ] ]

let with_sessions ?store ?lifetime ?secret builder =
  let add = Server_builder.with_dream_middleware in
  (match secret with Some secret -> add (set_secret secret) builder | None -> builder)
  |> add (middleware ?store ?lifetime ())
