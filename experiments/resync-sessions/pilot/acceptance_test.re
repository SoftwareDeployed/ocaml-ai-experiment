/* Sessions exercised in process, the way a browser would: each [browser]
   keeps the cookies the server sets and sends them back. */

let host = "app.test";

type browser = {mutable cookies: list((string, string))};

let browser = () => {cookies: []};

let remember = (browser, header) => {
  let parts = List.map(String.trim, String.split_on_char(';', header));
  switch (parts) {
  | [] => ()
  | [pair, ...attributes] =>
    switch (String.index_opt(pair, '=')) {
    | None => ()
    | Some(at) =>
      let name = String.sub(pair, 0, at);
      let value = String.sub(pair, at + 1, String.length(pair) - at - 1);
      let expired =
        value == ""
        || List.exists(a => String.lowercase_ascii(a) == "max-age=0", attributes);
      let others = List.filter(((n, _)) => n != name, browser.cookies);
      browser.cookies = expired ? others : [(name, value), ...others];
    }
  };
};

/* [origin] is the Origin header to send, or [None] to leave it out. */
let send = (~origin=Some("http://" ++ host), ~body="", browser, app, method_, target) => {
  let cookie =
    switch (browser.cookies) {
    | [] => []
    | cookies => [
        ("Cookie", String.concat("; ", List.map(((n, v)) => n ++ "=" ++ v, cookies))),
      ]
    };
  let origin =
    switch (origin) {
    | Some(value) => [("Origin", value)]
    | None => []
    };
  let request =
    Dream.request(~method_, ~target, ~headers=[("Host", host)] @ origin @ cookie, body);
  let response = Lwt_main.run(app(request));
  List.iter(remember(browser), Dream.headers(response, "Set-Cookie"));
  response;
};

let status = response => Dream.status_to_int(Dream.status(response));
let body = response => Lwt_main.run(Dream.body(response));
let json = response => Yojson.Basic.from_string(body(response));
let text = (json, name) =>
  switch (Yojson.Basic.Util.member(name, json)) {
  | `String(value) => Some(value)
  | _ => None
  };

let ada: Auth.user = {id: "ada", role: "admin"};
let bob: Auth.user = {id: "bob", role: "member"};

/* The application decides who a sign-in request is. Here the body names them. */
let identify = request =>
  Lwt.map(
    name =>
      switch (name) {
      | "ada" => Ok(ada)
      | "bob" => Ok(bob)
      | _ => Error("unknown user")
      },
    Dream.body(request),
  );

let pages = [
  Dream.get("/me", Session.require((user, _) => Dream.respond(user.Auth.id))),
  Dream.get(
    "/dashboard",
    Session.require(~redirect_to="/welcome", (user, _) => Dream.respond(user.Auth.id)),
  ),
  Dream.get(
    "/admin",
    Session.require_role(~role="admin", (user, _) => Dream.respond(user.Auth.id)),
  ),
  Dream.get("/whoami", request =>
    Dream.respond(
      switch (Session.user(request)) {
      | Some(user) => user.Auth.id
      | None => "nobody"
      },
    )
  ),
];

let server = (~store=?, ~secret=?, ~path=?, ()) =>
  Server_builder.make(~doc_root=".", ())
  |> Session.with_sessions(~store?, ~secret?)
  |> Server_builder.with_routes(Session.routes(~path?, ~sign_in=identify, ()) @ pages)
  |> Server_builder.handler;

let state = response => text(json(response), "state");
let check_state = (label, expected, response) =>
  Alcotest.(check(option(string)))(label, Some(expected), state(response));
let check_status = (label, expected, response) =>
  Alcotest.(check(int))(label, expected, status(response));

let anonymous_by_default = () => {
  let app = server() and tab = browser();
  let response = send(tab, app, `GET, "/auth/session");
  check_status("session route answers", 200, response);
  check_state("nobody is signed in", "anonymous", response);
  Alcotest.(check(option(string)))(
    "it is JSON",
    Some("application/json"),
    Dream.header(response, "Content-Type"),
  );
  Alcotest.(check(string))("handlers see nobody", "nobody", body(send(tab, app, `GET, "/whoami")));
};

let sign_in_and_out = () => {
  let app = server() and tab = browser();
  ignore(send(tab, app, `GET, "/auth/session"));
  let before = tab.cookies;
  let response = send(~body="ada", tab, app, `POST, "/auth/sign-in");
  check_status("sign-in answers", 200, response);
  check_state("the answer is the new state", "authenticated", response);
  let user = Yojson.Basic.Util.member("user", json(response));
  Alcotest.(check(option(string)))("user id", Some("ada"), text(user, "id"));
  Alcotest.(check(option(string)))("user role", Some("admin"), text(user, "role"));
  Alcotest.(check(bool))("the session cookie changed", true, tab.cookies != before && tab.cookies != []);
  check_state("later requests are signed in", "authenticated", send(tab, app, `GET, "/auth/session"));
  Alcotest.(check(string))("handlers see the user", "ada", body(send(tab, app, `GET, "/whoami")));
  let response = send(tab, app, `POST, "/auth/sign-out");
  check_status("sign-out answers", 200, response);
  check_state("the answer is anonymous", "anonymous", response);
  check_state("later requests are anonymous", "anonymous", send(tab, app, `GET, "/auth/session"));
  Alcotest.(check(string))("handlers see nobody again", "nobody", body(send(tab, app, `GET, "/whoami")));
};

let rejected_sign_in = () => {
  let app = server() and tab = browser();
  let response = send(~body="mallory", tab, app, `POST, "/auth/sign-in");
  check_status("unknown users get 401", 401, response);
  Alcotest.(check(option(string)))("with the reason", Some("unknown user"), text(json(response), "error"));
  check_state("and stay anonymous", "anonymous", send(tab, app, `GET, "/auth/session"));
  ignore(send(~body="bob", tab, app, `POST, "/auth/sign-in"));
  ignore(send(~body="mallory", tab, app, `POST, "/auth/sign-in"));
  Alcotest.(check(string))("a failed attempt keeps the session", "bob", body(send(tab, app, `GET, "/whoami")));
};

let sessions_are_separate = () => {
  let app = server() and first = browser() and second = browser();
  ignore(send(~body="ada", first, app, `POST, "/auth/sign-in"));
  ignore(send(~body="bob", second, app, `POST, "/auth/sign-in"));
  Alcotest.(check(string))("first browser", "ada", body(send(first, app, `GET, "/whoami")));
  Alcotest.(check(string))("second browser", "bob", body(send(second, app, `GET, "/whoami")));
  Alcotest.(check(string))("a third has no session", "nobody", body(send(browser(), app, `GET, "/whoami")));
};

let cross_site_posts = () => {
  let app = server() and tab = browser();
  check_status(
    "no Origin or Referer",
    400,
    send(~origin=None, ~body="ada", tab, app, `POST, "/auth/sign-in"),
  );
  check_status(
    "another site",
    400,
    send(~origin=Some("http://evil.test"), ~body="ada", tab, app, `POST, "/auth/sign-in"),
  );
  check_state("nobody was signed in", "anonymous", send(tab, app, `GET, "/auth/session"));
  ignore(send(~body="ada", tab, app, `POST, "/auth/sign-in"));
  check_status(
    "sign-out from another site",
    400,
    send(~origin=Some("http://evil.test"), tab, app, `POST, "/auth/sign-out"),
  );
  Alcotest.(check(string))("is ignored", "ada", body(send(tab, app, `GET, "/whoami")));
};

let guards = () => {
  let app = server() and tab = browser();
  let response = send(tab, app, `GET, "/me");
  check_status("anonymous gets 401", 401, response);
  Alcotest.(check(string))("with an empty body", "", body(response));
  let response = send(tab, app, `GET, "/dashboard");
  check_status("or a redirect", 303, response);
  Alcotest.(check(option(string)))("to the given page", Some("/welcome"), Dream.header(response, "Location"));
  check_status("roles need a user first", 401, send(tab, app, `GET, "/admin"));
  ignore(send(~body="bob", tab, app, `POST, "/auth/sign-in"));
  Alcotest.(check(string))("a user passes", "bob", body(send(tab, app, `GET, "/me")));
  Alcotest.(check(string))("the redirecting guard too", "bob", body(send(tab, app, `GET, "/dashboard")));
  let response = send(tab, app, `GET, "/admin");
  check_status("the wrong role gets 403", 403, response);
  Alcotest.(check(string))("with an empty body", "", body(response));
  ignore(send(~body="ada", tab, app, `POST, "/auth/sign-in"));
  Alcotest.(check(string))("the right role passes", "ada", body(send(tab, app, `GET, "/admin")));
};

let other_stores_and_paths = () => {
  let app = server(~store=Session.Cookie, ~secret="0123456789abcdef0123456789abcdef", ~path="/api/auth", ());
  let tab = browser();
  check_status("the default path is gone", 404, send(tab, app, `GET, "/auth/session"));
  check_state("custom path", "anonymous", send(tab, app, `GET, "/api/auth/session"));
  check_state("cookie store signs in", "authenticated", send(~body="ada", tab, app, `POST, "/api/auth/sign-in"));
  Alcotest.(check(string))("and remembers", "ada", body(send(tab, app, `GET, "/whoami")));
  /* A second server with the same secret reads the same cookie. */
  let twin = server(~store=Session.Cookie, ~secret="0123456789abcdef0123456789abcdef", ());
  Alcotest.(check(string))("a server with the same secret agrees", "ada", body(send(tab, twin, `GET, "/whoami")));
};

let middleware_alone = () => {
  let app = Session.middleware((), Dream.router(Session.routes(~sign_in=identify, ()) @ pages));
  let tab = browser();
  ignore(send(~body="bob", tab, app, `POST, "/auth/sign-in"));
  Alcotest.(check(string))("works without Server_builder", "bob", body(send(tab, app, `GET, "/whoami")));
  let direct = Session.middleware((), request =>
    Lwt.bind(Session.sign_in(request, ada), () =>
      Dream.respond(
        switch (Session.state(request)) {
        | Auth.Authenticated(user) => user.id
        | Auth.Anonymous => "nobody"
        },
      )
    )
  );
  Alcotest.(check(string))("sign_in is visible in the same request", "ada", body(send(browser(), direct, `GET, "/")));
};

let middleware_order = () => {
  let tag = (name, inner, request) =>
    Lwt.map(
      response => {
        Dream.add_header(response, "X-Order", name);
        response;
      },
      inner(request),
    );
  let app =
    Server_builder.make(~doc_root=".", ())
    |> Server_builder.with_dream_middleware(tag("first"))
    |> Server_builder.with_dream_middleware(tag("second"))
    |> Server_builder.with_routes([Dream.get("/", _ => Dream.respond("ok"))])
    |> Server_builder.handler;
  let response = send(browser(), app, `GET, "/");
  /* The innermost middleware adds its header first. */
  Alcotest.(check(list(string)))("first added is outermost", ["second", "first"], Dream.headers(response, "X-Order"));
  check_status("readiness is still served", 200, send(browser(), app, `GET, "/readyz"));
};

let json_codec = () => {
  let same = (label, state) =>
    Alcotest.(check(bool))(label, true, Auth.of_json(Auth.to_json(state)) == Some(state));
  same("anonymous", Auth.Anonymous);
  same("a user", Auth.Authenticated(ada));
  same("awkward text", Auth.Authenticated({id: "a\"b\\c\n\t</script>", role: "r\195\169le \240\159\153\130"}));
  let parsed = Yojson.Basic.from_string(Auth.to_json(Auth.Authenticated(ada)));
  Alcotest.(check(option(string)))("state field", Some("authenticated"), text(parsed, "state"));
  Alcotest.(check(option(string)))("user id field", Some("ada"), text(Yojson.Basic.Util.member("user", parsed), "id"));
  Alcotest.(check(option(string)))("anonymous field", Some("anonymous"), text(Yojson.Basic.from_string(Auth.to_json(Auth.Anonymous)), "state"));
  List.iter(
    bad => Alcotest.(check(bool))("rejects " ++ bad, true, Auth.of_json(bad) == None),
    [
      "",
      "not json",
      "[]",
      "{}",
      "{\"state\":\"admin\"}",
      "{\"state\":\"authenticated\"}",
      "{\"state\":\"authenticated\",\"user\":{\"id\":\"u\"}}",
      "{\"state\":\"authenticated\",\"user\":{\"id\":1,\"role\":\"r\"}}",
    ],
  );
};

let () =
  Alcotest.run(
    "sessions",
    [
      (
        "session",
        [
          Alcotest.test_case("anonymous by default", `Quick, anonymous_by_default),
          Alcotest.test_case("sign in and out", `Quick, sign_in_and_out),
          Alcotest.test_case("rejected sign-in", `Quick, rejected_sign_in),
          Alcotest.test_case("separate browsers", `Quick, sessions_are_separate),
          Alcotest.test_case("cross-site posts", `Quick, cross_site_posts),
          Alcotest.test_case("guards", `Quick, guards),
          Alcotest.test_case("cookie store and custom path", `Quick, other_stores_and_paths),
          Alcotest.test_case("middleware alone", `Quick, middleware_alone),
        ],
      ),
      (
        "server builder",
        [Alcotest.test_case("middleware order", `Quick, middleware_order)],
      ),
      ("auth", [Alcotest.test_case("json codec", `Quick, json_codec)]),
    ],
  );
