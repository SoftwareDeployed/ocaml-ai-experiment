open Dream;
open Auth;
open Lwt.Infix;

type store =
  | Memory
  | Cookie
  | Sql;

let field = "resync.auth";
let encode = state => Melange_json.to_string(auth_state_to_json(state));

let decode = text =>
  try(auth_state_of_json(Melange_json.of_string(text))) {
  | Melange_json.Of_json_error(_)
  | Melange_json.Of_string_error(_) => Anonymous
  };

let middleware = (~store=Memory, ~lifetime=1209600., ()) =>
  switch (store) {
  | Memory => memory_sessions(~lifetime, ())
  | Cookie => cookie_sessions(~lifetime)
  | Sql => sql_sessions(~lifetime)
  };

let state = request =>
  switch (session_field(request, field)) {
  | Some(text) => decode(text)
  | None => Anonymous
  };

let user = request =>
  switch (state(request)) {
  | Authenticated(user) => Some(user)
  | Anonymous => None
  };

let sign_in = (request, user) =>
  invalidate_session(request)
  >>= (() => set_session_field(request, field, encode(Authenticated(user))));

let sign_out = invalidate_session;

let require = (~redirect_to=?, handler, request) =>
  switch (user(request), redirect_to) {
  | (Some(user), _) => handler(user, request)
  | (_, Some(location)) => redirect(request, location)
  | _ => empty(`Unauthorized)
  };

let require_role = (~role, ~redirect_to=?, handler) =>
  require(~redirect_to?, (user, request) =>
    user.role == role ? handler(user, request) : empty(`Forbidden)
  );

let reply = state => json(encode(state));

let routes = (~path="/auth", ~sign_in as identify, ()) => [
  get(path ++ "/session", request => reply(state(request))),
  scope(
    path,
    [origin_referrer_check],
    [
      post("/sign-in", request =>
        identify(request)
        >>= (
          fun
          | Ok(user) => sign_in(request, user) >>= (() => reply(Authenticated(user)))
          | Error(message) =>
            json(
              ~status=`Unauthorized,
              Melange_json.to_string(`Assoc([("error", `String(message))])),
            )
        )
      ),
      post("/sign-out", request => sign_out(request) >>= (() => reply(Anonymous))),
    ],
  ),
];

let with_sessions = (~store=?, ~lifetime=?, ~secret=?, builder) => {
  let add = Server_builder.with_dream_middleware;
  (
    switch (secret) {
    | Some(secret) => add(set_secret(secret), builder)
    | None => builder
    }
  )
  |> add(middleware(~store?, ~lifetime?, ()));
};
