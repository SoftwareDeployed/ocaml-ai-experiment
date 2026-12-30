(* End-to-end offline regressions. No model calls or network access. *)
open Common

let check ok = if not ok then failwith "check failed"
let contains text part =
  try ignore (Str.search_forward (Str.regexp_string part) text 0); true
  with Not_found -> false
let rejects ?(reason="") f =
  match f () with
  | exception Failure msg when contains msg reason -> ()
  | _ -> fail "expected failure containing %S" reason

let cli ?(status=0) ?input args =
  let result = Process.execute ?input ~cwd:"." ~deadline:(Process.now () +. 120.) ("./ocai" :: args) in
  if result.status <> status then
    fail "ocai %s: exit %d, expected %d: %s" (String.concat " " args)
      result.status status result.err;
  result.out

let get key obj = J.member key obj
let set key x obj = `Assoc ((key, x) :: List.remove_assoc key (J.to_assoc obj))
let record dir = Json.from_file (dir / "results.json")
let pairs r = get "pairs" r |> J.to_list
let first r = List.hd (pairs r)
let change_pair r p = set "pairs" (`List (p :: List.tl (pairs r))) r
let change_plain r key x =
  let p = first r in
  change_pair r (set "plain" (set key x (get "plain" p)) p)

let matching_starts () = with_temp (fun dir ->
    let plain, nothing = Run.prepare ~starter:documented (dir / "a") "plain" in
    let enhanced, instructions = Run.prepare ~starter:documented (dir / "b") "ocai" in
    let names = List.map fst (J.to_assoc plain) in
    check (names = ["dune"; "dune-project"; "feed.ml"; "feed.mli"; "main.ml"; "money.ml"; "money.mli"]);
    let project = J.to_assoc enhanced |> List.filter (fun (key,_) ->
        not (List.mem key ["ocai"; "AGENTS.md"] || String.starts_with ~prefix:".agents/" key)) in
    check (plain = `Assoc project);
    List.iter (fun key -> check (get key enhanced <> `Null))
      ["ocai"; "AGENTS.md"; ".agents/skills/ocai/SKILL.md"; ".agents/skills/ocai/bin/merlin_query.ml"];
    (* Only the enhanced arm gets the generated summary, and its own CLI is still unbuilt. *)
    check (nothing = "" && instructions = read (dir / "b/AGENTS.md"));
    List.iter (fun part -> check (contains instructions part))
      ["BEGIN ocai sync"; "`./ocai lint` is clean"; "== feed.mli"; "val invoices : string -> invoice list";
       "== main.ml"];
    check (not (contains instructions "In_channel.with_open_bin"));
    List.iter (fun key -> check (not (Sys.file_exists (dir / key / "_build"))))
      ["a"; "b"; "b/.agents/skills/ocai"])

(* The documented starter is the same task: only comments and the edge marker differ. *)
let documented_starter () =
  List.iter (fun name -> check (read (starter / name) = read (documented / name)))
    ["dune"; "dune-project"; "main.ml"; "money.ml"];
  let lines path = String.split_on_char '\n' (read path) in
  (match lines (documented / "feed.ml") with
   | _comment :: "[@@@ocai.edge]" :: "" :: rest -> check (rest = lines (starter / "feed.ml"))
   | _ -> failwith "unexpected documented feed.ml");
  check (files documented = files starter);
  check (contains (cli ["lint"; documented]) "2 interfaces, no findings");
  let report = cli ~status:1 ["lint"; starter] in
  List.iter (fun part -> check (contains report part))
    ["Feed.invoices has no documentation"; "Feed.payments has no documentation";
     "Money.parse can raise"; "Feed uses In_channel.with_open_bin directly"]

let answers () =
  check (Run.answer "```ocaml\nlet () = ()\n```" = "let () = ()\n");
  check (Run.answer "let () = ()" = "let () = ()\n");
  List.iter (fun s -> rejects (fun () -> Run.answer s))
    [""; "```ocaml\na\n```\n```ocaml\nb\n```"; "```ocaml\n```"; "prefix ```ocaml\nx\n```"]

let child_isolation () =
  let cmd = Pi_session.command "demo/model" in
  List.iter (fun flag -> check (List.mem flag cmd))
    ["--no-session"; "--no-context-files"; "--no-skills"; "--no-extensions";
     "--no-mcp"; "--offline"; "read,bash,ls"; "--thinking"; "medium"];
  let env = [|"PI_SESSION_ID=parent"; "PI_SESSION_FILE=file"; "PI_IDE_LOCK_DIR=lock";
              "PI_NVIM_PLUGIN=1"; "NVIM=socket"; "PWD=here"; "OLDPWD=there"; "VIM=vi";
              "DUNE_BUILD_DIR=shared"; "PI_TERMINAL_MUX=tty"; "PATH=/bin"|] in
  check (Pi_session.child_env env = [|"PATH=/bin"|])

let event kind fields = `Assoc (("type", `String kind) :: fields)
let message role fields = event "message_end" ["message", `Assoc (("role", `String role) :: fields)]
let text s = `List [`Assoc ["type", `String "text"; "text", `String s]]
let header id = event "session" ["id", `String id; "cwd", `String (Unix.realpath ".")]
let system =
  let sections = ["model"; "cwd"; "docs"; "rules"; "tools"; "preamble"] in
  let tool name = `Assoc ["name", `String name] in
  message "system" ["sections", `Assoc (List.map (fun k -> k, `String "test") sections);
                    "toolsAdded", `List (List.map tool ["bash"; "ls"; "read"])]
let user = message "user" ["content", text "task"]
let assistant = message "assistant" ["provider", `String "demo"; "model", `String "model";
    "usage", `Assoc ["output", `Int 2]; "stopReason", `String "stop"; "content", text "abc"]
let settled = event "agent_settled" ["aborted", `Bool false]
let stream events = List.map Json.to_string events |> String.concat "\n"
let parse ?(arm="plain") ?(sessions=Hashtbl.create 2) events =
  Pi_session.parse ~project:"." ~request:"task\n" ~model:"demo/model" ~arm ~sessions (stream events)
let change_message msg key x = set "message" (set key x (get "message" msg)) msg

let clean_pi_sessions () =
  let h = header "abc" and sessions = Hashtbl.create 2 in
  let normal = [h; system; user; assistant; settled] in
  let answer, fields = parse ~sessions normal in
  let record = `Assoc fields in
  check (answer = "abc" && string "session_sha256" record = digest "abc");
  check (string "request_sha256" record = digest "task");
  check (get "output" (get "tokens" record) = `Int 2);
  rejects ~reason:"reused" (fun () -> parse ~sessions normal);
  let sections = get "sections" (get "message" system) in
  let with_sections sections = change_message system "sections" sections in
  let corrupt old updated = List.map (fun e -> if e = old then updated else e) normal in
  List.iter (fun events -> rejects (fun () -> parse events))
    [List.tl normal; h :: normal; corrupt h (set "parentSession" (`String "parent") h);
     corrupt h (set "cwd" (`String "/") h); [h;system;assistant;user;settled];
     [h;system;user;assistant;user;settled]; corrupt user (message "user" ["content", text "task + hint"]);
     corrupt system (change_message system "toolsAdded" (`List []));
     corrupt system (with_sections (set "skills" (`String "injected") sections));
     corrupt assistant (change_message assistant "model" (`String "other"));
     corrupt settled (set "aborted" (`Bool true) settled); [h;system;user;assistant]];
  let trial : Run.trial = {command=[]; model=Some "demo/model"; timeout=1;
                           sessions=Hashtbl.create 2; system=None;
                           starter=documented; instructions=None} in
  let unpack events = Run.unpack trial ~project:"." ~request:"task" ~arm:"plain" (stream events) in
  ignore (unpack normal);
  let next key = [header key; with_sections (set key (`String "changed") sections); user; assistant; settled] in
  ignore (unpack (next "cwd"));
  rejects ~reason:"system context changed" (fun () -> unpack (next "rules"))

let access_check () =
  let call id name arg value =
    event "tool_execution_start" ["toolCallId", `Int id; "toolName", `String name;
                                  "args", `Assoc [arg, `String value]] in
  let finish id error = event "tool_execution_end" ["toolCallId", `Int id; "isError", `Bool error] in
  let events calls = [header "one";system;user] @ calls @ [assistant;settled] in
  let used events = get "workflow" (`Assoc (snd (parse ~arm:"ocai" events))) in
  let brief = [call 1 "bash" "command" "./ocai brief"] in
  let valid = events (brief @ [finish 1 false]) in
  let _, metadata = parse ~arm:"ocai" valid in
  check (get "calls" (`Assoc metadata) = `Int 1 && used valid = strings ["brief"]);
  (* The plain arm has no CLI, so any successful use of it is a mix-up. *)
  rejects ~reason:"workflow not followed" (fun () -> parse valid);
  (* The enhanced arm gets the summary in its request: no lookup is required,
     and whatever it does look up is recorded. *)
  check (used (events []) = strings [] && used (events (brief @ [finish 1 true])) = strings []);
  let more = [finish 1 false; call 2 "bash" "command" "./ocai show Feed.invoices,Money"; finish 2 false] in
  check (used (events (brief @ more)) = strings ["brief"; "show"]);
  let old = [call 1 "read" "path" ".agents/skills/ocai/SKILL.md"; finish 1 false;
             call 2 "bash" "command" "./ocai map && ./ocai show Feed,Money"; finish 2 false] in
  check (used (events old) = strings ["map"; "show"; "skill"]);
  rejects ~reason:"unfinished tool call" (fun () -> parse ~arm:"ocai" (events brief))

(* Archived runs are checked against the wording their agents received. *)
let instructions () =
  let hash ?ocai arm = request_for ?ocai (prompt ()) arm |> String.trim |> digest in
  check (hash "plain" = "4abfce3ba28bdb210207ff1b91b3fb1e6c4b727069c0131719e683006f275b30");
  check (hash ~ocai:skill_first "ocai" = "6670c6878fbdf919952d41ccd54c47fd42b37ff7db1633d9865e4796a58b624a");
  check (hash ~ocai:brief_first "ocai" = "ffaa3be24b6c2c2b176925cee1e6cba90a8f36b845c768856b2d9323f16e3ecd");
  check (hash "ocai" = hash ~ocai:sheet_first "ocai");
  (* Both arms get the same task and protocol; only the final access line differs. *)
  let shared arm =
    let lines = String.split_on_char '\n' (request_for (prompt ()) arm) in
    List.filteri (fun i _ -> i < List.length lines - 2) lines in
  check (shared "plain" = shared "ocai" && List.length (shared "ocai") > 5);
  (* Generated project instructions go to the enhanced arm only, between the
     task and the shared protocol. *)
  let sheet = "<summary>\n" in
  let request = request_for ~instructions:sheet (prompt ()) in
  check (request "plain" = request_for (prompt ()) "plain");
  let before = prompt () ^ "\nProject instructions (AGENTS.md, loaded automatically):\n" ^ sheet in
  check (String.starts_with ~prefix:(before ^ "\nReturn only the complete main.ml") (request "ocai"));
  check (String.ends_with ~suffix:(sheet_first ^ "\n") (request "ocai"));
  check (not (contains sheet_first "brief" || contains sheet_first "SKILL.md"))

let deadline () =
  let start = Process.now () in
  (match Process.execute ~cwd:"." ~deadline:(start +. 0.1) ["sh"; "-c"; "while :; do :; done"] with
   | exception Process.Timeout -> ()
   | _ -> failwith "accepted overdue child");
  check (Process.now () -. start < 3.);
  let large = String.make 200000 'a' in
  let p = Process.execute ~input:large ~cwd:"." ~deadline:(Process.now () +. 5.) ["cat"] in
  check (p.status = 0 && p.err = "" && p.out = large)

let statistics () =
  let row ok t = `Assoc ["pass", `Bool ok; "elapsed_s", `Float t] in
  let pair a b ok = `Assoc ["plain", row true a; "ocai", row ok b] in
  let p = pair 9. 1. false and slower = pair 4. 8. true in
  let stats = summary [pair 10. 5. true; p; slower] in
  check (number "median_speedup" stats = 1.25 && number "comparable_pairs" stats = 2.);
  check (get "passes" stats = `Assoc ["plain",`Int 3; "ocai",`Int 2]);
  check (pair_stats p = [] && List.assoc "saved_s" (pair_stats slower) = `Float (-4.));
  check (get "median_speedup" (summary [p]) = `Null)

let frozen_corpus () =
  let cases = Grade.cases () in
  check (List.length cases = 48);
  let counts = List.fold_left (fun (a,b) (x,y) ->
      a + List.length x, b + List.length y) (0,0) cases in
  check (counts = (763,1615));
  Replay.verify_historical_oracle ()

let sample_only () = with_temp (fun dir ->
    let _, _, expected = sample (prompt ()) in
    let out = dir / "results" in
    let code = "let () = print_string {|" ^ expected ^ "|}" in
    ignore (cli ~status:1 ["benchmark";"run";"--out";out;"--";"printf";"%s";code]);
    let r = record out in
    List.iter (fun arm ->
        let row = get arm (first r) in
        check (string "status" row = "acceptance failed" && elapsed row > number "handoff_s" row)) arms;
    check (number "comparable_pairs" (get "summary" r) = 0.))

let new_run () = with_temp (fun dir ->
    let out = dir / "with spaces" in
    let saved = Unix.realpath (here / "pilot/9ef0a13bd3bc.ml") in
    let args = ["benchmark"; "run"; "--out"; out; "--seed"; "42"; "--"; "cat"; saved] in
    ignore (cli args);
    let r = record out in
    check (string "runner_sha256" r = Run.runner_hash () && string "grader_sha256" r = Run.grader_hash ());
    check (get "order" (first r) = strings arms && get "pi" r = `Null);
    ignore (cli ~status:1 args);
    check (contains (cli ["benchmark";"replay";out]) "1/1 comparable pairs");
    List.iter (fun dir -> rejects (fun () -> Run.create_output (dir / "do-not-create")))
      [starter; documented];
    ignore (cli ~status:2 ["benchmark";"run";"--out";dir / "invalid";"--timeout";"0";"--";"cat"]))

let rejected_edits () = with_temp (fun dir ->
    let out = dir / "changed" in
    ignore (cli ~status:1 ["benchmark"; "run"; "--out"; out; "--"; "sh"; "-c";
                           "echo edit > main.ml; echo 'let () = ()'"]);
    let r = record out in
    List.iter (fun arm ->
        check (string "status" (get arm (first r)) = "starter changed")) arms;
    check (get "median_speedup" (get "summary" r) = `Null))

let archived name = record (here / name)
let conditions () =
  let pinned ?(drop=[]) r =
    let fields = List.fold_left (fun xs key -> List.remove_assoc key xs) (J.to_assoc r)
        (["pairs"; "summary"; "runner_sha256"; "system_sha256"] @ drop) in
    `Assoc (("order", `List (List.map (get "order") (pairs r))) :: fields) in
  let original = archived "pilot" in
  List.iter (fun name -> check (Json.equal (pinned original) (pinned (archived name))))
    ["batched"; "no-ide"; "audited"];
  check (string "runner_sha256" (archived "audited") = Replay.audited);
  check (string "runner_sha256" original = Replay.legacy);
  (* The OCaml operator fingerprints its own grader. Everything else matches. *)
  let latest = archived "brief" and drop = ["grader_sha256"] in
  check (Json.equal (pinned ~drop original) (pinned ~drop latest));
  check (string "runner_sha256" latest = Replay.brief);
  check (string "grader_sha256" latest = Replay.brief_grader);
  (* The sheet-first run starts both arms from the documented copy and records
     the instructions its enhanced agents were given. *)
  let sheet = archived "sheet" and drop = ["grader_sha256"; "starter"; "instructions_sha256"] in
  check (Json.equal (pinned ~drop original) (pinned ~drop sheet));
  check (string "runner_sha256" sheet = Replay.sheet);
  check (string "grader_sha256" sheet = Replay.brief_grader);
  check (Json.equal (get "starter" sheet) (snapshot documented));
  check (string "instructions_sha256" sheet = digest (read (here / "sheet/instructions.md")))

(* A harness outside the runner asks for the request and for the program in
   an answer. Both are what the runner itself uses: with the instructions of
   an archived run the request is the one that run recorded. *)
let request_and_answer () =
  let sent = string "request_sha256" (get "ocai" (first (archived "sheet"))) in
  let printed = cli ["benchmark"; "request"; "ocai"; here / "sheet/instructions.md"] in
  check (digest (String.trim printed) = sent);
  check (cli ["benchmark"; "request"; "plain"] = request_for (prompt ()) "plain");
  ignore (cli ~status:2 ["benchmark"; "request"; "other"]);
  check (cli ~input:"```ocaml\nlet () = ()\n```\n" ["benchmark"; "answer"] = "let () = ()\n");
  ignore (cli ~status:1 ~input:"no program, only ``` a fence" ["benchmark"; "answer"])

let bad_evidence () = with_temp (fun dir ->
    let audited = archived "audited" in
    let ocai = get "ocai" (first audited) in
    let reject reason r = rejects ~reason (fun () -> Replay.validate dir r) in
    reject "reused session" (change_plain audited "session_sha256" (get "session_sha256" ocai));
    List.iter (fun field -> reject "context mismatch" (change_plain audited field (`String (digest "wrong"))))
      ["system_sha256";"request_sha256"];
    reject "unexpected context audit" (set "runner_sha256" (`String Replay.legacy) audited);
    (* Each run is held to the instructions its enhanced agents received. *)
    let enhanced workflow r =
      let p = first r in
      change_pair r (set "ocai" (set "workflow" (strings workflow) (get "ocai" p)) p) in
    reject "model or workflow mismatch" (enhanced ["map"; "show"; "skill"] (archived "brief"));
    reject "model or workflow mismatch" (enhanced ["brief"] audited);
    (* A run with generated instructions needs their exact text and its own starter. *)
    let sheet = archived "sheet" in
    reject "missing project instructions" sheet;
    write (dir / "instructions.md") (read (here / "sheet/instructions.md") ^ "edited");
    reject "project instructions mismatch" sheet;
    Unix.unlink (dir / "instructions.md");
    reject "starter files changed" (set "runner_sha256" (`String Replay.brief) sheet);
    reject "unexpected project instructions"
      (set "instructions_sha256" (`String (digest "x")) (archived "brief"));
    let r = archived "pilot" in
    let p = first r in
    let row = get "plain" p in
    let name = string "id" row in
    let file = dir / name and source = here / "pilot" / name in
    reject "invalid run order" (change_pair r (set "order" (strings (List.rev arms)) p));
    reject "incomplete run" (change_plain r "pass" (`Bool false));
    reject "invalid elapsed" (change_plain r "elapsed_s" (`Float 0.));
    reject "missing submission" r;
    Unix.symlink (Unix.realpath source) file;
    reject "symlink" r;
    Unix.unlink file;
    write file (read source ^ "(* edit *)");
    reject "source hash mismatch" r;
    write file (read source);
    reject "invalid submission ID" (change_plain r "id" (`String "../outside.ml"));
    reject "pair statistics mismatch" (change_pair r (set "speedup" (`Float 8.) p));
    reject "summary mismatch" (set "summary" `Null r);
    List.iter (fun field -> reject (field ^ " hash mismatch")
        (set (field ^ "_sha256") (`String (digest "wrong")) r)) ["prompt";"runner";"grader"])

let invoice_demo () = with_temp (fun dir ->
    let demo ?status args = cli ?status ("demo" :: "reconcile" :: args) in
    let bills, deposits, expected = sample (prompt ()) in
    check (read (here / "sample/invoices.csv") = bills && read (here / "sample/payments.csv") = deposits);
    check (demo [] = expected);
    let pair = List.nth (pairs (archived "pilot")) 1 in
    let build_dir = Option.value ~default:"_build" (Sys.getenv_opt "DUNE_BUILD_DIR") in
    List.iter (fun (arm,target) ->
        let id = string "id" (get arm pair) in
        check (read (build_dir / "default" / here / target) = read (here / "pilot" / id)))
      ["plain", "plain.ml"; "ocai", "with_ocai.ml"];
    let a = dir / "unpaid bills.csv" and b = dir / "bank transactions.csv" in
    write a "number,customer,currency,due,amount\nA,C,EUR,2026-06-01,7.50\n";
    write b "tx,payer,currency,reference,amount\nP,C,EUR,,2.20\nP,C,EUR,,2.20\n";
    let report = "kind,transaction,invoice,currency,amount\nAPPLY,P,A,EUR,2.20\nDUPLICATE,P,,EUR,2.20\nOPEN,,A,EUR,5.30\n" in
    let before = snapshot dir in
    List.iter (fun mode -> check (demo [mode;a;b] = report)) ["plain";"ocai";"both"];
    check (before = snapshot dir);
    List.iter (fun args -> check (demo ~status:2 args = "")) [["unknown"];["both";a]];
    check (demo ~status:1 ["ocai";a;"missing.csv"] = ""))

let replays () =
  List.iter (fun (name,ratio,delta) ->
      let folder = here / name in
      let before = snapshot folder in
      let args = if name = "pilot" then [] else [folder] in
      let result = cli ("benchmark" :: "replay" :: args) in
      let lines = String.split_on_char '\n' result in
      check (List.length (List.filter (fun s -> contains s "48/48 reports passed") lines) = 8);
      check (contains result "4/4 comparable pairs" && contains result ratio);
      check (contains result delta);
      check (contains result "8 distinct session fingerprints"
             = List.mem name ["audited"; "brief"; "sheet"]);
      check (before = snapshot folder))
    ["pilot","0.8755x","3.35 s longer"; "batched","0.8830x","3.34 s longer";
     "no-ide","0.9469x","1.32 s longer"; "audited","0.8802x","3.24 s longer";
     "brief","1.1282x","2.76 s shorter"; "sheet","1.2947x","5.95 s shorter"]

let () =
  let tests = ["matching starts", matching_starts; "documented starter", documented_starter;
               "answers", answers;
               "child isolation", child_isolation; "clean Pi sessions", clean_pi_sessions;
               "workflow checks", access_check; "archived instructions", instructions;
               "deadline and streams", deadline;
               "paired statistics", statistics; "original corpus and oracle", frozen_corpus;
               "sample is not acceptance", sample_only; "new run and replay", new_run;
               "changed starters", rejected_edits; "identical conditions", conditions;
               "bad evidence", bad_evidence; "request and answer", request_and_answer;
               "invoice demo", invoice_demo; "six archived comparisons", replays] in
  Printexc.record_backtrace true;
  with_temp (fun dir ->
      (* Exercise the installed and operator commands with both interpreters blocked. *)
      let blocker = List.find Sys.file_exists ["/usr/bin/false"; "/bin/false"] in
      List.iter (fun cmd -> Unix.symlink blocker (dir / cmd)) ["python";"python3"];
      Unix.putenv "PATH" (dir ^ ":" ^ Sys.getenv "PATH");
      List.iter (fun (name, test) ->
          Printf.printf "%s ... %!" name;
          test ();
          print_endline "ok") tests);
  Printf.printf "All %d offline tests passed.\n" (List.length tests)
