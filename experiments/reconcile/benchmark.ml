open Common

let usage =
  "Usage: ./ocai benchmark run --out DIR [--pairs N] [--timeout SEC] [--seed N]\n\
   \       (--pi PROVIDER/MODEL | -- AGENT [ARG ...])"

let executable name =
  let valid path =
    try Unix.access path [Unix.X_OK]; (Unix.stat path).st_kind = Unix.S_REG
    with Unix.Unix_error _ -> false
  in
  if String.contains name '/' then valid name
  else String.split_on_char ':' (Sys.getenv "PATH")
       |> List.exists (fun dir -> valid (dir / name))

let run args =
  let out = ref "" and model = ref "" and agent = ref [] in
  let count = ref 1 and timeout = ref 240 and seed = ref 0 in
  let options =
    [ "--out", Arg.Set_string out, "DIR New results directory (required)";
      "--pairs", Arg.Set_int count, "N Number of matched pairs (default 1)";
      "--timeout", Arg.Set_int timeout, "SEC Budget per submission (default 240)";
      "--seed", Arg.Set_int seed, "N Seed for first arm (default 0)";
      "--pi", Arg.Set_string model, "PROVIDER/MODEL Fresh audited Pi sessions";
      "--", Arg.Rest_all (fun xs -> agent := xs), "AGENT ... External agent reading stdin" ]
  in
  let bad arg = raise (Arg.Bad ("unexpected argument: " ^ arg ^ "\n" ^ usage)) in
  Arg.parse_argv ~current:(ref 0) (Array.of_list ("ocai benchmark run" :: args)) options bad usage;
  if !out = "" || !count <= 0 || !timeout <= 0 then
    raise (Arg.Bad ("provide --out and positive limits\n" ^ usage));
  let model, command = match !model, !agent with
    | "", (_ :: _ as argv) -> None, argv
    | "", [] | _, _ :: _ -> raise (Arg.Bad ("provide exactly one agent\n" ^ usage))
    | name, [] -> Some name, Pi_session.command name
  in
  if not (executable (List.hd command)) then raise (Arg.Bad "agent executable not found");
  if not (Run.run ~out:!out ~count:!count ~timeout:!timeout ~seed:!seed ~model ~command)
  then exit 1

let main () =
  Sys.catch_break true;
  Unix.putenv "DUNE_CACHE" "disabled";
  Unix.putenv "DUNE_PROFILE" "dev";
  match List.tl (Array.to_list Sys.argv) with
  | "run" :: args -> run args
  | [ "replay"; ("-h" | "--help") ] ->
      print_endline "Usage: ./ocai benchmark replay [DIR]  (default: original pilot)"
  | [ "replay" ] -> Replay.replay (here / "pilot")
  | [ "replay"; folder ] -> Replay.replay folder
  | [ "grade"; ("-h" | "--help") ] -> print_endline "Usage: ./ocai benchmark grade EXE"
  | [ "grade"; exe ] -> print_endline (Run.grade_exe ~deadline:(Process.now () +. 60.) exe)
  (* For a harness that runs its own sessions on this task: the request the
     runner sends to an arm, and the program in what an agent answered. *)
  | "request" :: arm :: rest when List.mem arm arms && List.length rest <= 1 ->
      let instructions = match rest with [ file ] -> read file | _ -> "" in
      print_string (request_for ~instructions (prompt ()) arm)
  | [ "answer" ] -> print_string (Run.answer (In_channel.input_all stdin))
  | _ ->
      raise (Arg.Bad "expected run ARGS, replay [DIR], grade EXE, \
                      request plain|ocai [INSTRUCTIONS] or answer")

let () =
  let error code message = prerr_endline ("ocai: " ^ message); exit code in
  try main () with
  | Arg.Help message -> print_string message
  | Arg.Bad message -> error 2 message
  | Sys.Break -> error 130 "interrupted"
  | Process.Timeout -> error 1 "deadline exceeded"
  | Failure message | Sys_error message | Yojson.Json_error message
  | J.Type_error (message, _) -> error 1 message
  | Unix.Unix_error (err, op, path) ->
      error 1 (Printf.sprintf "%s: %s: %s" op path (Unix.error_message err))
