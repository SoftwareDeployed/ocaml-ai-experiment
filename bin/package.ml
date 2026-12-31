(* Makes a commit that has the files of the pi package and no others, on the
   local branch pi, and prints what a project names to install it. pi clones
   this repository into a project, where an agent that searches would find the
   records under experiments/ too, with copies of other projects.
   Usage: ./ocai package [COMMIT], then git push origin pi *)

let files = [ ".gitignore"; "package.json"; "dune-project"; "bin"; "pi-extension" ]

(* What git says, or None if it fails. It has said why by then. *)
let git ?(input = "") arguments =
  let out, into = Unix.open_process (Filename.quote_command "git" arguments) in
  output_string into input;
  close_out into;
  let said = String.trim (In_channel.input_all out) in
  match Unix.close_process (out, into) with Unix.WEXITED 0 -> Some said | _ -> None

let ( let* ) = Option.bind

let package commit =
  let* commit = git [ "rev-parse"; "--verify"; commit ^ "^{commit}" ] in
  let* entries = git ("ls-tree" :: commit :: "--" :: files) in
  let names = String.split_on_char '\n' entries |> List.concat_map (fun entry -> List.filteri (fun i _ -> i = 1) (String.split_on_char '\t' entry)) in
  let* () =
    match List.filter (fun file -> not (List.mem file names)) files with
    | [] -> Some ()
    | missing -> prerr_endline (Printf.sprintf "package: %s has no %s" commit (String.concat ", " missing)); None
  in
  let* tree = git ~input:(entries ^ "\n") [ "mktree" ] in
  let parent = match git [ "rev-parse"; "-q"; "--verify"; "refs/remotes/origin/pi" ] with Some parent -> [ "-p"; parent ] | None -> [] in
  let* package = git ([ "commit-tree"; tree; "-m"; "The pi package of " ^ commit ] @ parent) in
  let* _ = git [ "branch"; "-f"; "pi"; package ] in
  Some package

let () =
  match Sys.argv with
  | [| _ |] | [| _; _ |] -> (
      match package (if Array.length Sys.argv = 2 then Sys.argv.(1) else "HEAD") with
      | Some package -> print_endline ("git:github.com/SoftwareDeployed/ocaml-ai-experiment@" ^ package)
      | None -> exit 1)
  | _ ->
      prerr_endline "Usage: package [COMMIT]";
      exit 2
