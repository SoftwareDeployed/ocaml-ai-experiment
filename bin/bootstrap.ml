let fail message =
  prerr_endline ("ocai: " ^ message);
  exit 1

let read path = In_channel.with_open_bin path In_channel.input_all

let kind path =
  try Some (Unix.lstat path).st_kind
  with Unix.Unix_error (Unix.ENOENT, _, _) -> None

let executable path =
  try
    Unix.access path [ Unix.X_OK ];
    true
  with Unix.Unix_error (Unix.EACCES, _, _) -> false

(* lstat follows a final symlink when given a trailing slash or "/.". *)
let rec project_path path =
  let n = String.length path in
  if n > 1 && path.[n - 1] = '/' then
    project_path (String.sub path 0 (n - 1))
  else if n > 1 && Filename.basename path = "." then
    project_path (Filename.dirname path)
  else path

let install repo project =
  let root = project_path project in
  if kind root <> Some Unix.S_DIR then
    fail ("expected a project directory, not a link: " ^ root);
  let ( / ) = Filename.concat in
  let agents = root / ".agents" in
  let skills = agents / "skills" in
  let skill = skills / "ocai" in
  let bin = skill / "bin" in
  let launcher = root / "ocai" in
  let directories = [ agents; skills; skill; bin ] in
  let files =
    [
      (skill / "SKILL.md", read (repo / "consumer/SKILL.md"));
      (skill / "dune-project", "(lang dune 3.12)\n");
      (skill / ".gitignore", "/_build/\n");
      (bin / "dune", read (repo / "bin/consumer.dune"));
      (bin / "ocai.ml", read (repo / "bin/ocai.ml"));
      (bin / "merlin_query.ml", read (repo / "bin/merlin_query.ml"));
      (launcher, read (repo / "consumer/ocai"));
    ]
  in
  (* Complete preflight before creating any directory or file. *)
  let missing_directories =
    List.filter
      (fun path ->
        match kind path with
        | None -> true
        | Some Unix.S_DIR -> false
        | Some _ -> fail ("unsafe installation directory: " ^ path))
      directories
  in
  let missing_files =
    List.filter
      (fun (path, data) ->
        match kind path with
        | None -> true
        | Some Unix.S_REG
          when read path = data && (path <> launcher || executable path) ->
            false
        | Some _ -> fail ("refusing to replace " ^ path))
      files
  in
  List.iter (fun path -> Unix.mkdir path 0o777) missing_directories;
  List.iter
    (fun (path, data) ->
      Out_channel.with_open_gen
        [ Open_wronly; Open_creat; Open_excl; Open_binary ]
        0o666 path
        (fun output ->
          output_string output data;
          flush output;
          if path = launcher then
            Unix.fchmod (Unix.descr_of_out_channel output) 0o755))
    missing_files

let () =
  try
    match Sys.argv with
    | [| _; repo; project |] when project <> "" -> install repo project
    | _ ->
        prerr_endline "Usage: bootstrap REPO PROJECT";
        exit 2
  with
  | Sys_error message -> fail message
  | Unix.Unix_error (error, operation, path) ->
      fail (Printf.sprintf "%s: %s: %s" operation path (Unix.error_message error))
