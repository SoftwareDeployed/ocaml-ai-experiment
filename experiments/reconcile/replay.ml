open Common

(* Both pre-port runners used the same oracle and order generator. Never
   attribute a session audit to the first version. *)
let legacy = "959a902d11e551c1eccbc31832cb727b961884f66e25dc4967c4c9b342ab9fcb"
let audited = "61b75de8d51b98ef1de3070c06b160971bf164381a8c69d3aac9eee9b69755e2"
let old_grader = "c19da94764ea88cf8ec2b21d5bae61a34cbae862a87ef1c8e0999cd255914de6"

(* The first archived run from this operator: brief-first instructions and the
   OCaml grader. Recognized by fingerprint so it outlives later tooling changes. *)
let brief = "3c2023d05489d62576a09f32d257fa648e9ba0975f71a900babe8986d937b3ff"
let brief_grader = "40c7c904818140865e84fdcb2c381d8bb9a3e2e0daf1ed12e9290e2a559f8d42"

(* The first run with the generated summary in the request, from the documented
   starter. The grader had not changed since the brief-first run. *)
let sheet = "269320945a5a736a2d85791f114d4d0ee0bc43b4839a630e6011ea5fd4a5cdb6"

let verify_historical_oracle () =
  (* Each case is invoice CSV, payment CSV and expected output, separated
     and terminated by NUL. The digest was recorded before the migration. *)
  let bytes = Grade.cases () |> List.map (fun ((a,b) as case) ->
      let x,y = Grade.inputs case in String.concat "\000" [x; y; Grade.report a b; ""]) in
  require (digest (String.concat "" bytes) =
           "d8b32237db64fc379fa71e7b65b936c275899d754e1ff385fdbbdba8f8648195")
    "historical grading corpus changed"

let is_hex len s =
  String.length s = len &&
  String.for_all (function '0'..'9' | 'a'..'f' -> true | _ -> false) s

(* How a run was produced. Archived runs are checked against the order rule,
   grader fingerprint and enhanced-arm instructions they were made with. *)
type protocol = {
  first : int;                     (* index of the arm that ran first *)
  grader : string;
  audit : bool;                    (* fresh-session evidence was recorded *)
  guide : string;                  (* what the enhanced arm was told *)
  followed : string list -> bool;  (* evidence that it did so *)
  starter : string;                (* the project both arms began with *)
  sheet : bool;                    (* the request carried generated instructions *)
}

let protocol hash seed =
  let skill_first_run ~audit =
    verify_historical_oracle ();
    (* Preserve both the old default and the published seed without
       embedding a second language's random number generator. *)
    let first = match seed with
      | 42 -> 0 | 0 -> 1
      | _ -> failwith "use the original checkout for other historical seeds"
    in
    { first; grader = old_grader; audit; guide = skill_first;
      followed = (fun used -> used = [ "map"; "show"; "skill" ]);
      starter; sheet = false }
  in
  let brief_first_run grader =
    { first = first_arm seed; grader; audit = true; guide = brief_first;
      followed = List.mem "brief"; starter; sheet = false }
  in
  (* Runs from this checkout: documented starter, summary in the request. *)
  let sheet_first_run grader =
    { first = first_arm seed; grader; audit = true; guide = sheet_first;
      followed = (fun _ -> true); starter = documented; sheet = true }
  in
  if hash = legacy then skill_first_run ~audit:false
  else if hash = audited then skill_first_run ~audit:true
  else if hash = brief then (
    verify_historical_oracle ();
    brief_first_run brief_grader)
  else if hash = sheet then (
    verify_historical_oracle ();
    sheet_first_run brief_grader)
  else (
    require (hash = Run.runner_hash ()) "runner hash mismatch; use the original checkout";
    sheet_first_run (Run.grader_hash ()))

let verify_inputs record =
  let p = protocol (string "runner_sha256" record) (J.member "seed" record |> J.to_int) in
  require (string "grader_sha256" record = p.grader) "grader hash mismatch";
  require (digest (prompt ()) = string "prompt_sha256" record) "prompt hash mismatch";
  require (Json.equal (snapshot p.starter) (J.member "starter" record)) "starter files changed";
  p

let verify_source folder seen row =
  let id = string "id" row in
  if not (Filename.check_suffix id ".ml" && is_hex 12 (Filename.chop_suffix id ".ml"))
     || Hashtbl.mem seen id then fail "invalid submission ID: %s" id;
  Hashtbl.add seen id ();
  let path = folder / id in
  (match Unix.lstat path with
   | {st_kind = Unix.S_REG; _} -> ()
   | _ | exception Unix.Unix_error _ -> fail "missing submission or symlink: %s" id);
  if digest (read path) <> string "source_sha256" row then fail "source hash mismatch: %s" id

(* Validate every row, fingerprint, statistic and source before running code. *)
let validate folder record =
  let p = verify_inputs record in
  (* The exact instructions are archived with the run; later tool versions may print others. *)
  let instructions =
    if not p.sheet then (
      require (J.member "instructions_sha256" record = `Null) "unexpected project instructions";
      "")
    else (
      let file = folder / "instructions.md" in
      (match Unix.lstat file with
       | { st_kind = Unix.S_REG; _ } -> ()
       | _ | exception Unix.Unix_error _ -> failwith "missing project instructions");
      let text = read file in
      require (J.member "instructions_sha256" record = `String (digest text))
        "project instructions mismatch";
      text)
  in
  let pairs = J.member "pairs" record |> J.to_list in
  require (pairs <> []) "no recorded pairs";
  let model = J.member "pi" record |> J.to_string_option in
  let sessions = Hashtbl.create 8 and ids = Hashtbl.create 8 in
  let check_row i pair arm =
    let row = J.member arm pair in
    let reject fmt = Printf.ksprintf (fun msg -> fail "pair %d %s: %s" (i+1) arm msg) fmt in
    if not (passed row) then reject "incomplete run (%s)" (string "status" row);
    let t = elapsed row and handoff = number "handoff_s" row in
    if not (0. <= handoff && handoff <= t && t > 0. && Float.is_finite t
            && t <= number "timeout_s" record) then reject "invalid elapsed time";
    let evidence = J.member "session_sha256" row in
    let no_evidence = evidence = `Null && J.member "system_sha256" record = `Null
        && J.member "system_sha256" row = `Null && J.member "request_sha256" row = `Null in
    match model with
    | None ->
        if not no_evidence || J.member "model" row <> `Null then reject "missing Pi model"
    | Some name ->
        let used = match J.member "workflow" row with
          | `List names -> List.filter_map J.to_string_option names
          | _ -> reject "model or workflow mismatch"
        in
        if string "model" row <> name || J.member "workflow" row <> strings used
           || not (if arm = "plain" then used = [] else p.followed used) then
          reject "model or workflow mismatch";
        if not p.audit then require no_evidence "unexpected context audit for legacy runner"
        else (
          let key = J.to_string evidence in
          if not (is_hex 64 key) || Hashtbl.mem sessions key then reject "missing or reused session";
          Hashtbl.add sessions key ();
          let system = string "system_sha256" record in
          let request =
            request_for ~ocai:p.guide ~instructions (prompt ()) arm |> String.trim |> digest
          in
          if not (is_hex 64 system) || string "system_sha256" row <> system
             || string "request_sha256" row <> request then reject "context mismatch")
  in
  List.iteri (fun i pair ->
      if J.member "order" pair <> strings (order p.first i) then fail "pair %d: invalid run order" (i+1);
      List.iter (check_row i pair) arms;
      List.iter (fun (key, expected) ->
          if J.member key pair <> expected then fail "pair %d: pair statistics mismatch" (i+1))
        (pair_stats pair)) pairs;
  let stats = summary pairs in
  require (Json.equal stats (J.member "summary" record)) "summary mismatch";
  List.iter (fun pair -> List.iter (fun arm -> verify_source folder ids (J.member arm pair)) arms) pairs;
  pairs, stats, Hashtbl.length sessions, p.starter

let replay folder =
  let record = Json.from_file (folder / "results.json") in
  let pairs, stats, sessions, starter = validate folder record in
  if sessions > 0 then
    Printf.printf "Verified %d distinct session fingerprints and matching prompts.\n" sessions;
  print_endline "Rebuilding submissions. Times below are from the original agent runs.";
  List.iteri (fun i p ->
      List.iter (fun arm ->
          let row = J.member arm p in
          let id = string "id" row in
          let result = Run.rebuild ~starter (folder / id) (string "source_sha256" row) in
          if string "status" row <> result then fail "pair %d %s: replay failed" (i+1) arm;
          Printf.printf "%d  %-5s  %s  %.3f s  %s\n%!" (i+1) arm id (elapsed row) result)
        arms) pairs;
  let n = List.length pairs in
  Printf.printf "%d/%d comparable pairs; median speedup (plain / ocai): %.4fx\n"
    n n (number "median_speedup" stats);
  let saved = median (List.map (number "saved_s") pairs) in
  let delta =
    if saved = 0. then "no change"
    else Printf.sprintf "%.2f s %s" (abs_float saved) (if saved < 0. then "longer" else "shorter")
  in
  Printf.printf "Median paired difference with ocai: %s\n" delta
