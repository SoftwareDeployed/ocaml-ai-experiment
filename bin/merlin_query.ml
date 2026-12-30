module Json = Yojson.Basic
module J = Json.Util

let fail ?(status = 1) message =
  prerr_endline ("ocai: " ^ message);
  exit status

let check_position path source position =
  let decimal s =
    String.length s > 0
    && String.for_all (function '0' .. '9' -> true | _ -> false) s
  in
  let outside () =
    fail ~status:2 (path ^ ":" ^ position ^ ": position outside file")
  in
  match String.split_on_char ':' position with
  | [ line; column ] when decimal line && decimal column ->
      let number s =
        match int_of_string_opt s with Some n -> n | None -> outside ()
      in
      let line = number line and column = number column in
      if line < 1 then outside ();
      (match List.nth_opt (String.split_on_char '\n' source) (line - 1) with
      | None -> outside ()
      | Some text ->
          let rec length n =
            if n > 0 && text.[n - 1] = '\r' then length (n - 1) else n
          in
          if column > length (String.length text) then outside ())
  | _ -> fail ~status:2 "expected LINE:COL (1-based line, 0-based byte column)"

let check_status = function
  | Unix.WEXITED 0 -> ()
  | Unix.WEXITED status -> exit status
  | Unix.WSIGNALED _ | Unix.WSTOPPED _ -> fail "subprocess interrupted"

let build_index () =
  let pid =
    Unix.create_process "dune" [| "dune"; "build"; "@ocaml-index" |]
      Unix.stdin Unix.stdout Unix.stderr
  in
  check_status (snd (Unix.waitpid [] pid))

let absolute path =
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
  else path

(* Normalize path components without following symlinks. *)
let relative path =
  let components path =
    let step acc = function
      | "" | "." -> acc
      | ".." -> (match acc with [] -> [] | _ :: rest -> rest)
      | name -> name :: acc
    in
    List.rev (List.fold_left step [] (String.split_on_char '/' path))
  in
  let rec drop_common from dest =
    match (from, dest) with
    | a :: xs, b :: ys when a = b -> drop_common xs ys
    | _ -> List.map (fun _ -> "..") from @ dest
  in
  match drop_common (components (Sys.getcwd ())) (components (absolute path)) with
  | [] -> "."
  | parts -> String.concat "/" parts

let query command path position =
  let arguments =
    match command with
    | "type" -> [ "type-enclosing"; "-position"; position ]
    | "definition" -> [ "locate"; "-look-for"; "ml"; "-position"; position ]
    | "refs" ->
        [ "occurrences"; "-identifier-at"; position; "-scope"; "project" ]
    | "holes" -> [ "holes" ]
    | _ -> fail ~status:2 "unknown Merlin command"
  in
  let argv =
    Array.of_list
      ([ "ocamlmerlin"; "single" ] @ arguments @ [ "-filename"; absolute path ])
  in
  let output =
    In_channel.with_open_bin path (fun input ->
        if command <> "holes" then (
          check_position path (In_channel.input_all input) position;
          (* Channel seeking may stay inside its read buffer. Merlin inherits
             the descriptor itself, so reset the kernel offset. *)
          ignore (Unix.lseek (Unix.descr_of_in_channel input) 0 Unix.SEEK_SET));
        if command = "refs" then build_index ();
        (* This one-shot adapter has no other use for stdin. Redirect the
           opened source rather than interpolating a filename into a shell. *)
        Unix.dup2 (Unix.descr_of_in_channel input) Unix.stdin;
        let result = Unix.open_process_args_in "ocamlmerlin" argv in
        let data =
          try In_channel.input_all result
          with exn ->
            ignore (Unix.close_process_in result);
            raise exn
        in
        check_status (Unix.close_process_in result);
        data)
  in
  let reply = Json.from_string output in
  let value = J.member "value" reply in
  if J.to_string (J.member "class" reply) <> "return" then
    fail (match value with `String s -> s | _ -> Json.to_string value);
  value

let display command path value =
  let location item =
    let file =
      match J.member "file" item with
      | `Null -> path
      | file -> J.to_string file
    in
    let position =
      J.member (if command = "definition" then "pos" else "start") item
    in
    let line = J.to_int (J.member "line" position) in
    let col = J.to_int (J.member "col" position) in
    let suffix =
      if command = "holes" then ": " ^ J.to_string (J.member "type" item)
      else if J.member "stale" item = `Bool true then " (stale)"
      else ""
    in
    Printf.printf "%s:%d:%d%s\n" (relative file) line col suffix
  in
  match command with
  | "type" ->
      (match J.to_list value with
      | [] -> fail "no enclosing type"
      | item :: _ -> print_endline (J.to_string (J.member "type" item)))
  | "definition" ->
      (match value with `String message -> fail message | _ -> location value)
  | _ ->
      let items = J.to_list value in
      if command = "refs" && items = [] then fail "no occurrences found";
      List.iter location items

let () =
  try
    let command, path, position =
      match Sys.argv with
      | [| _; "holes"; path |] -> ("holes", path, "")
      | [| _; (("type" | "definition" | "refs") as command); path; position |] ->
          (command, path, position)
      | _ -> fail ~status:2 "usage: merlin_query COMMAND FILE [LINE:COL]"
    in
    display command path (query command path position)
  with
  | Sys_error message -> fail message
  | Unix.Unix_error (error, operation, path) ->
      fail (Printf.sprintf "%s: %s: %s" operation path (Unix.error_message error))
  | Yojson.Json_error message | J.Type_error (message, _) ->
      fail ("invalid Merlin response: " ^ message)
