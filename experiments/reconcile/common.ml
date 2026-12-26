(* The operator runs from the checkout, never from a candidate's directory. *)
module Json = Yojson.Basic
module J = Json.Util

let ( / ) = Filename.concat
let here = "experiments/reconcile"
let starter = here / "starter"
let read path = In_channel.with_open_bin path In_channel.input_all
let write path data = Out_channel.with_open_bin path (fun oc -> output_string oc data)
let digest data = Digestif.SHA256.(to_hex (digest_string data))
let fail fmt = Printf.ksprintf failwith fmt
let require ok reason = if not ok then failwith reason

let rec remove_tree path =
  match (Unix.lstat path).st_kind with
  | Unix.S_DIR ->
      Array.iter (fun entry -> remove_tree (path / entry)) (Sys.readdir path);
      Unix.rmdir path
  | _ -> Unix.unlink path

let with_temp f =
  let tmp = Unix.realpath (Filename.temp_dir "ocai-" "") in
  Fun.protect ~finally:(fun () -> remove_tree tmp) (fun () -> f tmp)

(* Neither compare nor copy build output. Never follow an agent-created link. *)
let rec files root =
  Sys.readdir root |> Array.to_list |> List.sort String.compare
  |> List.concat_map (function
       | "_build" -> []
       | entry ->
           match (Unix.lstat (root / entry)).st_kind with
           | Unix.S_DIR -> List.map (Filename.concat entry) (files (root / entry))
           | Unix.S_REG -> [ entry ]
           | _ -> failwith "unexpected link or special file")

let hashes dir paths =
  `Assoc (List.map (fun name -> name, `String (digest (read (dir / name)))) paths)

let snapshot dir = hashes dir (files dir)

let rec mkdir path =
  if not (Sys.file_exists path) then (
    mkdir (Filename.dirname path);
    Unix.mkdir path 0o700)

let copy_starter project =
  Unix.mkdir project 0o700;
  files starter |> List.iter (fun name ->
      mkdir (Filename.dirname (project / name));
      write (project / name) (read (starter / name)))

let prompt () = read (here / "prompt.md")

(* What the enhanced arm is told. Archived runs keep the wording they received. *)
let skill_first =
  "Use the same ordinary tools plus the local ./ocai CLI. First read \
   .agents/skills/ocai/SKILL.md and use ./ocai map and ./ocai show \
   to inspect the supplied APIs. No other skills."

let brief_first =
  "Use the same ordinary tools plus the local ./ocai CLI. Start with \
   ./ocai brief, which prints the sources, Dune files and interfaces in one \
   call. Work from those interfaces and use ./ocai show Module.symbol only \
   if you need another declaration. No skills."

let request_for ?(ocai = brief_first) prompt arm =
  let protocol = {|
Return only the complete main.ml in one fenced ocaml block. Work in the current
project only. No network, outside files, project edits or additional packages.
Read-only inspection and Dune builds are allowed. The operator compiles your
answer and checks the example immediately; there is no second submission.
|} in
  let access = match arm with
    | "plain" -> "Use only ordinary file, shell, OCaml and Dune tools. No skills."
    | "ocai" -> ocai
    | _ -> invalid_arg "unknown arm"
  in
  prompt ^ protocol ^ access ^ "\n"

let split marker text =
  let at = try Str.search_forward (Str.regexp_string marker) text 0
    with Not_found -> failwith "example missing in prompt" in
  let next = at + String.length marker in
  String.sub text 0 at, String.sub text next (String.length text - next)

let sample prompt =
  let _, rest = split "\ninvoices.csv\n" prompt in
  let invoices, rest = split "\npayments.csv\n" rest in
  let payments, expected = split "\nstdout\n" rest in
  invoices, payments, expected

let string key obj = J.member key obj |> J.to_string
let number key obj = J.member key obj |> J.to_number
let strings xs = `List (List.map (fun s -> `String s) xs)
let round n x = float_of_string (Printf.sprintf "%.*f" n x)
let arms = [ "plain"; "ocai" ]
let order first i = if (first + i) mod 2 = 0 then arms else List.rev arms
let first_arm seed = Random.State.int (Random.State.make [|seed|]) 2

let median xs =
  let sorted = Array.of_list (List.sort Float.compare xs) in
  let n = Array.length sorted in
  if n = 0 then invalid_arg "empty median";
  let middle = Stdlib.(n / 2) in
  if n mod 2 = 1 then sorted.(middle)
  else (sorted.(middle - 1) +. sorted.(middle)) /. 2.

let passed row = J.member "pass" row = `Bool true
let elapsed row = number "elapsed_s" row
let ratio pair = elapsed (J.member "plain" pair) /. elapsed (J.member "ocai" pair)

let pair_stats pair =
  let a = J.member "plain" pair and b = J.member "ocai" pair in
  if passed a && passed b then
    [ "saved_s", `Float (round 3 (elapsed a -. elapsed b));
      "speedup", `Float (round 4 (ratio pair)) ]
  else []

let summary pairs =
  let successes arm = List.filter (fun p -> passed (J.member arm p)) pairs in
  let count arm = arm, `Int (List.length (successes arm)) in
  let ratios = List.filter_map (fun p ->
      if pair_stats p = [] then None else Some (ratio p)) pairs in
  `Assoc [ "passes", `Assoc (List.map count arms);
           "comparable_pairs", `Int (List.length ratios);
           "median_speedup", (if ratios = [] then `Null else `Float (round 4 (median ratios))) ]
