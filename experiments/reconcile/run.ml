open Common

(* New manifests identify every source involved in timing and grading. The
   usage-only install is included, not the operator's development skill. *)
let fingerprint dir paths = hashes dir paths |> Json.to_string |> digest
let runner_hash () =
  fingerprint "."
    [ "ocai"; "consumer/ocai"; "consumer/SKILL.md"; "bin/bootstrap.ml";
      "bin/dune"; "bin/consumer.dune"; "bin/ocai.ml"; "bin/merlin_query.ml";
      here / "common.ml"; here / "process.ml"; here / "pi_session.ml";
      here / "run.ml"; here / "benchmark.ml"; here / "dune" ]

let grader_hash () = fingerprint here [ "grade.ml"; "cases/batches.json" ]

let answer raw =
  let s = String.trim raw in
  let text =
    if String.starts_with ~prefix:"```ocaml" s && String.ends_with ~suffix:"\n```" s then
      let opening, body = split "\n" s in
      require (String.trim opening = "```ocaml" && String.length body >= 3)
        "malformed submission";
      String.sub body 0 (String.length body - 3) |> String.trim
    else s
  in
  let fenced =
    match Str.search_forward (Str.regexp_string "```") text 0 with
    | exception Not_found -> false
    | _ -> true
  in
  require (text <> "" && not fenced) "missing or malformed submission";
  text ^ "\n"

(* Untimed setup. Only the enhanced project gets the CLI, its skill and the
   generated AGENTS.md. The summary is written by the operator's own build, so
   the installed CLI is still unbuilt when the agent starts. *)
let prepare ~starter project arm =
  copy_starter ~starter project;
  let instructions =
    if arm <> "ocai" then ""
    else (
      let setup ~cwd command =
        let p = Process.execute ~cwd ~deadline:(Process.now () +. 120.) command in
        if p.status <> 0 then fail "setup failed: %s" (String.trim p.err)
      in
      setup ~cwd:"." [ "./ocai"; "bootstrap"; project ];
      setup ~cwd:project
        [ "dune"; "exec"; "--no-print-directory"; "--root"; Unix.realpath ".";
          "./bin/ocai.exe"; "--"; "sync" ];
      read (project / "AGENTS.md"))
  in
  snapshot project, instructions

let compile_source ~starter ~deadline project source =
  copy_starter ~starter project;
  write (project / "main.ml") source;
  let p = Process.execute ~cwd:project ~deadline
      ~env:(Pi_session.child_env (Unix.environment ()))
      [ "dune"; "build"; "--root"; "."; "main.exe" ] in
  require (p.status = 0) "build failed";
  project / "_build/default/main.exe"

let run_program ~deadline ~cwd exe a b =
  let p = Process.execute ~cwd ~deadline ~env:[||] [ exe; a; b ] in
  require (p.status = 0 && p.err = "") "program failed or wrote to stderr";
  p.out

let grade_exe ~deadline exe =
  let exe = Unix.realpath exe in
  Unix.access exe [Unix.X_OK];
  with_temp (fun cwd ->
      let a = cwd / "billing.csv" and b = cwd / "bank.csv" in
      Grade.check ~prompt:(prompt ()) (fun ~invoices ~payments ->
          write a invoices;
          write b payments;
          run_program ~deadline:(min deadline (Process.now () +. 3.)) ~cwd exe a b))

let rebuild ~starter file expected =
  with_temp (fun tmp ->
      let source = read file in
      require (digest source = expected) "submission changed";
      let deadline = Process.now () +. 60. in
      let exe = compile_source ~starter ~deadline (tmp / "check") source in
      grade_exe ~deadline exe)

type trial = {
  command : string list;
  model : string option;
  timeout : int;
  sessions : (string, unit) Hashtbl.t;
  mutable system : string option;
  starter : string;
  mutable instructions : string option;  (* what the enhanced arm was given *)
}

let unpack trial ~arm ~project ~request raw =
  match trial.model with
  | None -> raw, []
  | Some model ->
      let text, metadata = Pi_session.parse ~project ~request ~arm ~model
          ~sessions:trial.sessions raw in
      let hash = string "system_sha256" (`Assoc metadata) in
      (match trial.system with
       | None -> trial.system <- Some hash
       | Some expected -> require (expected = hash) "system context changed");
      text, metadata

(* Setup and bootstrap are untimed. The candidate never receives the operator's
   build workspace, the other submission, or any feedback from the grader. *)
let attempt trial ~prompt ~arm ~folder =
  with_temp (fun scratch ->
      let project = scratch / "project" in
      let original, instructions = prepare ~starter:trial.starter project arm in
      if arm = "ocai" then (
        match trial.instructions with
        | None ->
            trial.instructions <- Some instructions;
            write (folder / "instructions.md") instructions
        | Some first -> require (first = instructions) "project instructions changed");
      let request = request_for ~instructions prompt arm in
      let invoices, payments, expected = sample prompt in
      let id = In_channel.with_open_bin "/dev/urandom" (fun ic ->
          match In_channel.really_input_string ic 16 with
          | Some bytes -> String.sub (digest bytes) 0 12 ^ ".ml"
          | None -> failwith "cannot allocate submission ID") in
      let details = ref [ "id", `String id ] in
      let add key data = details := (key, data) :: !details in
      let env = Pi_session.child_env (Unix.environment ()) in
      let start = Process.now () in
      let deadline = start +. float trial.timeout in
      let stamp () = `Float (round 3 (Process.now () -. start)) in
      let status =
        try
          let child = Process.execute ~input:request ~env ~cwd:project ~deadline trial.command in
          add "handoff_s" (stamp ());
          if child.status <> 0 then fail "agent exit %d" child.status;
          let text, metadata = unpack trial ~arm ~project ~request child.out in
          details := metadata @ !details;
          let source = answer text in
          add "source_sha256" (`String (digest source));
          Out_channel.with_open_gen [ Open_wronly; Open_creat; Open_binary; Open_excl ]
            0o600 (folder / id) (fun oc -> output_string oc source);
          require (snapshot project = original) "starter changed";
          let build = scratch / "sample" in
          let exe = compile_source ~starter:trial.starter ~deadline build source in
          write (build / "invoices.csv") invoices;
          write (build / "payments.csv") payments;
          let output = run_program ~deadline ~cwd:build exe "invoices.csv" "payments.csv" in
          require (output = expected) "example failed";
          "built"
        with
        | Process.Timeout -> "timeout"
        | Failure msg -> msg
        | Unix.Unix_error _ | Sys_error _ -> "agent or build I/O error"
      in
      add "elapsed_s" (stamp ());
      status, `Assoc !details)

let evaluate trial folder (status, row) =
  let ok, status =
    if status <> "built" then false, status
    else
      try
        let report =
          rebuild ~starter:trial.starter (folder / string "id" row) (string "source_sha256" row)
        in
        true, report
      with
      | Failure _ -> false, "acceptance failed"
      | Sys_error _ | Unix.Unix_error _ | Process.Timeout -> false, "grading error"
  in
  `Assoc (("pass", `Bool ok) :: ("status", `String status) :: J.to_assoc row)

let pair trial ~prompt ~folder order =
  let submissions = List.map (fun arm -> arm, attempt trial ~prompt ~arm ~folder) order in
  let id (_, (_, row)) = string "id" row in
  let graded =
    List.sort (fun a b -> String.compare (id a) (id b)) submissions
    |> List.map (fun (arm, entry) -> arm, evaluate trial folder entry)
  in
  let fields = ("order", strings order) :: graded in
  `Assoc (fields @ pair_stats (`Assoc fields))

let version command =
  let p = Process.execute ~cwd:"." ~deadline:(Process.now () +. 10.) command in
  require (p.status = 0) "toolchain version unavailable";
  String.trim p.out

let create_output path =
  require (path <> "" && not (Sys.file_exists path)) "expected a new results directory";
  let rec create path =
    if Sys.file_exists path then (
      let dir = Unix.realpath path in
      List.iter (fun base ->
          let base = Unix.realpath base in
          require (dir <> base && not (String.starts_with ~prefix:(base ^ "/") dir))
            "results cannot be stored in the starter")
        [ starter; documented ])
    else (
      let name = Filename.basename path in
      require (name <> ".." && name <> ".") "invalid results directory";
      create (Filename.dirname path);
      Unix.mkdir path 0o700)
  in
  create path;
  Unix.realpath path

let run ~out ~count ~seed ~timeout ~model ~command =
  let folder = create_output out in
  let prompt = prompt () in
  let trial = { command; model; timeout; sessions = Hashtbl.create 8; system = None;
                starter = documented; instructions = None } in
  let metadata =
    [ "prompt_sha256", `String (digest prompt); "starter", snapshot trial.starter;
      "runner_sha256", `String (runner_hash ()); "grader_sha256", `String (grader_hash ());
      "pi", (match model with None -> `Null | Some m -> `String m);
      "ocaml", `String (version ["ocamlc"; "-version"]);
      "dune", `String (version ["dune"; "--version"]);
      "seed", `Int seed; "timeout_s", `Int timeout ]
  in
  let first = first_arm seed in
  let rec loop i rev_pairs =
    let record = pair trial ~prompt ~folder (order first i) in
    let rev_pairs = record :: rev_pairs in
    let pairs = List.rev rev_pairs in
    let stats = summary pairs in
    let audit =
      (match trial.system with None -> [] | Some h -> ["system_sha256", `String h])
      @ (match trial.instructions with
         | None -> [] | Some text -> ["instructions_sha256", `String (digest text)])
    in
    let manifest = `Assoc (metadata @ audit @ ["pairs", `List pairs; "summary", stats]) in
    let tmp = folder / "results.tmp" in
    write tmp (Json.pretty_to_string manifest ^ "\n");
    Unix.rename tmp (folder / "results.json");
    Printf.printf "%s\n%!" (Json.to_string record);
    if i + 1 < count then loop (i + 1) rev_pairs
    else (
      Printf.printf "%s\n%!" (Json.to_string stats);
      J.member "comparable_pairs" stats = `Int count)
  in
  loop 0 []
