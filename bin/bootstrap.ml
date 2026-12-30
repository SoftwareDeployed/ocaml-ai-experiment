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

(* What goes into a project: the directories, the files with their text, the
   one that is a program, and files that are the project's own once they are
   there. *)
type parts = {
  home : string;
  directories : string list;
  files : (string * string) list;
  launcher : string option;
  own : (string * string) list;
}

let ( / ) = Filename.concat

(* The CLI, with a skill that says how to use it. *)
let cli repo root =
  let agents = root / ".agents" in
  let skills = agents / "skills" in
  let skill = skills / "ocai" in
  let bin = skill / "bin" in
  let launcher = root / "ocai" in
  {
    home = skill;
    directories = [ agents; skills; skill; bin ];
    files =
      [
        (skill / "SKILL.md", read (repo / "consumer/SKILL.md"));
        (skill / "dune-project", "(lang dune 3.12)\n");
        (skill / ".gitignore", "/_build/\n");
        (bin / "dune", read (repo / "bin/consumer.dune"));
        (bin / "after.ml", read (repo / "bin/after.ml"));
        (bin / "ocai.ml", read (repo / "bin/ocai.ml"));
        (bin / "merlin_query.ml", read (repo / "bin/merlin_query.ml"));
        (launcher, read (repo / "consumer/ocai"));
      ];
    launcher = Some launcher;
    own = [];
  }

(* The pi extension with the check, and the program that does its work. It
   stands alone: no skill, no launcher, nothing that another harness reads. *)
let pi repo root =
  let extensions = root / ".pi" / "extensions" in
  let home = extensions / "ocai" in
  {
    home;
    directories = [ root / ".pi"; extensions; home ];
    files =
      [
        (home / "ocai.ts", read (repo / "pi-extension/ocai.ts"));
        (home / "after.ml", read (repo / "bin/after.ml"));
        (home / "main.ml", read (repo / "pi-extension/main.ml"));
        (home / "dune", "(executable\n (name main)\n (libraries unix))\n");
        (home / "dune-project", "(lang dune 3.12)\n");
        (home / ".gitignore", "/_build/\n");
      ];
    launcher = None;
    own = [ (home / "index.ts", read (repo / "pi-extension/index.ts")) ];
  }

let install parts_of repo project =
  let root = project_path project in
  if kind root <> Some Unix.S_DIR then
    fail ("expected a project directory, not a link: " ^ root);
  let { home = skill; directories; files; launcher; own } = parts_of repo root in
  let is_launcher path = Some path = launcher in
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
  (* What an earlier run wrote, as "digest  path" lines. A file that still has
     that digest has not been edited since, so a newer version may replace it.
     Anything else that differs is left alone and stops the installation. *)
  let manifest = skill / ".installed" in
  let relative path =
    let prefix = root ^ "/" in
    if String.starts_with ~prefix path then
      String.sub path (String.length prefix) (String.length path - String.length prefix)
    else path
  in
  let digest data = Digest.to_hex (Digest.string data) in
  let installed =
    match kind manifest with
    | None -> []
    | Some Unix.S_REG ->
        List.filter_map
          (fun line ->
            match String.index_opt line ' ' with
            | Some at when at + 2 <= String.length line ->
                Some
                  ( String.sub line (at + 2) (String.length line - at - 2),
                    String.sub line 0 at )
            | _ -> None)
          (String.split_on_char '\n' (read manifest))
    | Some _ -> fail ("unsafe installation file: " ^ manifest)
  in
  let listing =
    String.concat ""
      (List.map (fun (path, data) -> digest data ^ "  " ^ relative path ^ "\n") files)
  in
  let refuse path =
    fail
      (Printf.sprintf
         "refusing to replace %s: it differs from what ocai installed. To \
          reinstall, remove %s first."
         path
         (String.concat " and " (skill :: Option.to_list launcher)))
  in
  let fresh path = path ^ ".ocai-new" in
  let plan =
    List.filter_map
      (fun (path, data) ->
        match kind path with
        | None -> Some (`Create, path, data)
        | Some Unix.S_REG ->
            let current = read path in
            if current = data && ((not (is_launcher path)) || executable path) then None
            else if
              List.assoc_opt (relative path) installed = Some (digest current)
              && kind (fresh path) = None
            then Some (`Replace, path, data)
            else refuse path
        | Some _ -> refuse path)
      files
  in
  let record =
    plan <> [] || kind manifest = None || read manifest <> listing
  in
  if record && kind (fresh manifest) <> None then
    fail ("unsafe installation file: " ^ fresh manifest);
  let write path data =
    Out_channel.with_open_gen
      [ Open_wronly; Open_creat; Open_excl; Open_binary ]
      0o666 path
      (fun output ->
        output_string output data;
        flush output;
        if is_launcher path || Option.map fresh launcher = Some path then
          Unix.fchmod (Unix.descr_of_out_channel output) 0o755)
  in
  List.iter (fun path -> Unix.mkdir path 0o777) missing_directories;
  List.iter
    (function
      | `Create, path, data -> write path data
      | `Replace, path, data ->
          (* The new copy is complete before it takes the old one's place. *)
          write (fresh path) data;
          Unix.rename (fresh path) path)
    plan;
  List.iter (fun (path, data) -> if kind path = None then write path data) own;
  if record then (
    write (fresh manifest) listing;
    Unix.rename (fresh manifest) manifest)

let () =
  try
    match Sys.argv with
    | [| _; repo; "--pi"; project |] when project <> "" -> install pi repo project
    | [| _; repo; project |] when project <> "" -> install cli repo project
    | _ ->
        prerr_endline "Usage: bootstrap REPO [--pi] PROJECT";
        exit 2
  with
  | Sys_error message -> fail message
  | Unix.Unix_error (error, operation, path) ->
      fail (Printf.sprintf "%s: %s: %s" operation path (Unix.error_message error))
