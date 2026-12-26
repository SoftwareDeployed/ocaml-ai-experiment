(* Pi's JSON stream is private. Keep only the submission and audit counters;
   diagnostics must never include JSON fragments, prompts or project paths. *)
let tools = [ "read"; "bash"; "ls" ]

let command model =
  [ "pi"; "--print"; "--mode"; "json"; "--no-session"; "--no-context-files";
    "--no-skills"; "--no-mcp"; "--no-extensions"; "--offline"; "--tools";
    String.concat "," tools; "--model"; model; "--thinking"; "medium" ]

let child_env env =
  let keep entry =
    match String.index_opt entry '=' with
    | None -> false
    | Some i ->
        let key = String.sub entry 0 i in
        not (List.mem key [ "PWD"; "OLDPWD"; "PI_TERMINAL_MUX"; "VIM"; "VIMRUNTIME" ]
             || List.exists (fun prefix -> String.starts_with ~prefix key)
                  [ "PI_SESSION_"; "PI_IDE_"; "PI_NVIM_"; "NVIM" ]
             || key = "DUNE_BUILD_DIR" || key = "DUNE_SOURCEROOT")
  in
  Array.to_list env |> List.filter keep |> Array.of_list

let require condition reason = if not condition then failwith reason
let invalid () = failwith "invalid Pi event"

let fields : Yojson.Basic.t -> _ = function
  | `Assoc pairs ->
      let keys = List.map fst pairs in
      require (List.length (List.sort_uniq String.compare keys) = List.length keys)
        "duplicate Pi field";
      pairs
  | _ -> invalid ()

let get key obj = match List.assoc_opt key obj with Some x -> x | None -> invalid ()
let string key obj = match get key obj with `String s -> s | _ -> invalid ()
let items key obj = match get key obj with `List xs -> xs | _ -> invalid ()

let header ~project ~sessions event =
  let id = string "id" event in
  let cwd =
    try Unix.realpath project
    with Unix.Unix_error _ -> failwith "invalid session directory"
  in
  require (String.trim id <> "" && string "cwd" event = cwd
           && List.mem (List.assoc_opt "parentSession" event) [ None; Some `Null ])
    "invalid or parented session";
  let key = Common.digest id in
  require (not (Hashtbl.mem sessions key)) "reused session";
  Hashtbl.add sessions key ();
  key

let check_tool name = require (List.mem name tools) "unexpected session tools"

let system_hash msg =
  let sections = fields (get "sections" msg) |> List.sort compare in
  require (List.mem (List.assoc_opt "content" msg)
             [ None; Some (`String ""); Some (`List []) ]
           && List.map fst sections = [ "cwd"; "docs"; "model"; "preamble"; "rules"; "tools" ]
           && List.for_all (function _, `String _ -> true | _ -> false) sections)
    "unexpected system context";
  let names = items "toolsAdded" msg |> List.map (fun t -> string "name" (fields t)) in
  require (List.sort String.compare names = List.sort String.compare tools
           && List.mem (List.assoc_opt "toolsRemoved" msg) [ None; Some (`List []) ])
    "unexpected session tools";
  `Assoc (List.remove_assoc "cwd" sections) |> Yojson.Basic.to_string |> Common.digest

let prompt msg =
  match get "content" msg with
  | `String s -> s
  | `List [ block ] ->
      let block = fields block in
      require (string "type" block = "text") "unexpected user prompt";
      string "text" block
  | _ -> failwith "unexpected user prompt"

(* As in the original runner, successful shell commands are usage evidence,
   not a sandbox. A single command can account for several lookups. *)
let lookup = Str.regexp "\\./ocai[ \t\r\n]+\\(brief\\|map\\|show\\)\\b"

let workflow tool args =
  let rec lookups command pos acc =
    match Str.search_forward lookup command pos with
    | exception Not_found -> acc
    | _ -> lookups command (Str.match_end ()) (Str.matched_group 1 command :: acc)
  in
  match tool with
  | "bash" -> lookups (string "command" args) 0 []
  | "read" when String.ends_with ~suffix:".agents/skills/ocai/SKILL.md" (string "path" args) ->
      [ "skill" ]
  | _ -> []

let call_id event =
  match get "toolCallId" event with
  | `String s when s <> "" -> `String s
  | `Int n -> `Int n
  | _ -> invalid ()

let tool_name event default =
  match List.assoc_opt "toolName" event with
  | None -> default
  | Some (`String name) -> check_tool name; name
  | _ -> invalid ()

let count usage (key, total) =
  match List.assoc_opt key usage with
  | None -> ()
  | Some (`Int n) when n >= 0 && n <= max_int - !total -> total := !total + n
  | _ -> invalid ()

let assistant ~model tokens msg =
  require (string "provider" msg ^ "/" ^ string "model" msg = model) "model mismatch";
  let usage = match List.assoc_opt "usage" msg with None -> [] | Some u -> fields u in
  List.iter (count usage) tokens;
  let text block =
    let block = fields block in
    match string "type" block with
    | "text" -> Some (string "text" block)
    | "thinking" -> None
    | "toolCall" -> check_tool (string "name" block); None
    | _ -> invalid ()
  in
  let parts = items "content" msg |> List.filter_map text in
  match string "stopReason" msg with
  | "stop" -> Some (String.concat "" parts)
  | "toolUse" -> None
  | _ -> failwith "no final agent answer"

let parse ~project ~request ~model ~arm ~sessions raw : string * (string * Yojson.Basic.t) list =
  let expected = String.trim request in
  let calls = Hashtbl.create 8 and used = ref [] in
  let tokens = [ "input", ref 0; "output", ref 0; "cacheRead", ref 0 ] in
  let session = ref None and system = ref None and user = ref false in
  let answered = ref false and final = ref None and settled = ref false in
  let message msg =
    require (!final = None) "unexpected session history or follow-up";
    match string "role" msg with
    | "system" when !system = None -> system := Some (system_hash msg)
    | "user" when !system <> None && not !user ->
        require (prompt msg = expected) "unexpected user prompt";
        user := true
    | "assistant" when !user ->
        answered := true;
        final := assistant ~model tokens msg
    | "toolResult" when !answered -> ignore (tool_name msg "")
    | _ -> failwith "unexpected session history or follow-up"
  in
  let event line =
    let e =
      try fields (Yojson.Basic.from_string line)
      with Yojson.Json_error _ -> invalid ()
    in
    let kind = string "type" e in
    if !settled && List.mem kind ["message_end"; "tool_execution_start";
                                  "tool_execution_end"; "agent_settled"] then
      failwith "unexpected event after settlement";
    require ((!session = None) = (kind = "session")) "expected one initial session header";
    match kind with
    | "session" -> session := Some (header ~project ~sessions e)
    | "message_end" -> message (fields (get "message" e))
    | "tool_execution_start" ->
        let id = call_id e and args = fields (get "args" e) in
        require (!user && !final = None && not (Hashtbl.mem calls id)) "unexpected tool call";
        let default = if List.mem_assoc "command" args then "bash" else "read" in
        Hashtbl.add calls id (Some (tool_name e default, args))
    | "tool_execution_end" ->
        let id = call_id e in
        (match Hashtbl.find_opt calls id with
         | Some (Some (name, args)) when tool_name e name = name && !final = None ->
             Hashtbl.replace calls id None;
             (match get "isError" e with
              | `Bool false -> used := workflow name args @ !used
              | `Bool true -> ()
              | _ -> invalid ())
         | _ -> failwith "unexpected tool result")
    | "agent_settled" ->
        settled := get "aborted" e = `Bool false;
        require !settled "no final agent answer"
    | _ -> () (* Progress events do not contribute to completed messages. *)
  in
  String.split_on_char '\n' raw |> List.iter (fun s -> if String.trim s <> "" then event s);
  match !session, !system, !final with
  | Some id, Some context, Some answer when !settled && String.trim answer <> "" ->
      require (Hashtbl.to_seq_values calls |> Seq.for_all Option.is_none) "unfinished tool call";
      let used = List.sort_uniq String.compare !used in
      (* The enhanced arm must have started from the one-call summary. Reading
         the skill or further lookups are optional and recorded. *)
      require ((arm = "plain" && used = []) || (arm = "ocai" && List.mem "brief" used))
        "workflow not followed";
      answer,
      [ "session_sha256", `String id; "request_sha256", `String (Common.digest expected);
        "system_sha256", `String context; "model", `String model;
        "calls", `Int (Hashtbl.length calls);
        "tokens", `Assoc (List.map (fun (k, v) -> k, `Int !v) tokens);
        "workflow", `List (List.map (fun name -> `String name) used) ]
  | _ -> failwith "no final agent answer"
