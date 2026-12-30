(* What follows a change of source files, by ./ocai put or by the tools of an
   agent's harness: their layout, then a build, and what came of both in a few
   lines. It runs in the project's directory and names files relative to it.
   It needs nothing but the standard library, so that a project can have it
   beside the pi extension without the rest of ocai. *)

let read path = In_channel.with_open_bin path In_channel.input_all
let write path text = Out_channel.with_open_bin path (fun out -> output_string out text)
let ends path suffixes = List.exists (fun suffix -> String.ends_with ~suffix path) suffixes
let is_reason path = ends path [ ".re"; ".rei" ]
let is_source path = is_reason path || ends path [ ".ml"; ".mli" ]
let is_dune path = List.mem (Filename.basename path) [ "dune"; "dune-project"; "dune-workspace" ]

let first_lines n text =
  String.split_on_char '\n' text |> List.filter (( <> ) "") |> List.filteri (fun i _ -> i < n) |> String.concat "\n"

let with_temporary suffix f =
  let path = Filename.temp_file "ocai" suffix in
  Fun.protect ~finally:(fun () -> try Sys.remove path with Sys_error _ -> ()) (fun () -> f path)

(* Runs a program without a word on the terminal: its exit code, 127 if there
   is no such program, and what it wrote to standard output and to error. *)
let run ?input command arguments =
  with_temporary ".out" (fun stdout ->
      with_temporary ".err" (fun stderr ->
          with_temporary ".in" (fun stdin ->
              write stdin (Option.value ~default:"" input);
              let code = Sys.command (Filename.quote_command command ~stdin ~stdout ~stderr arguments) in
              (code, read stdout, read stderr))))

(* ---- Layout *)

let formatter path = if is_reason path then "refmt" else "ocamlformat"

(* A text as the formatter writes it, or what the formatter says against it. *)
let printed path text =
  let code, out, err =
    if is_reason path then
      with_temporary (Filename.extension path) (fun copy ->
          write copy text;
          let code, out, err = run "refmt" [ copy ] in
          (* The error is about the file, not about its copy. *)
          let quoted = Printf.sprintf "%S" copy and own = Printf.sprintf "%S" path in
          let n = String.length quoted in
          let rec name i =
            if i + n > String.length err then err
            else if String.sub err i n = quoted then
              String.sub err 0 i ^ own ^ String.sub err (i + n) (String.length err - i - n)
            else name (i + 1)
          in
          (code, out, name 0))
    else run ~input:text "ocamlformat" [ "--name"; path; "-" ]
  in
  if code = 0 then Ok out else Error err

let same a b = String.trim a = String.trim b

(* Whether a formatter can be relied on here. ocamlformat works by the settings
   of the project, which can ask for one version of it, and not at all without
   them. *)
let works = function
  | "refmt" -> (
      match run "refmt" [ "--version" ] with
      | 0, _, _ -> Ok ()
      | 127, _, _ -> Error (Some "refmt is not on PATH")
      | _, _, err -> Error (Some ("refmt does not work here: " ^ first_lines 1 err)))
  | _ when not (Sys.file_exists ".ocamlformat") -> Error None
  | _ -> (
      match run ~input:"let x = 1\n" "ocamlformat" [ "--name"; "x.ml"; "-" ] with
      | 0, _, _ -> Ok ()
      | 127, _, _ -> Error (Some "ocamlformat is not on PATH")
      | _, _, err -> Error (Some ("ocamlformat does not work here: " ^ first_lines 1 err)))

(* Whether a source is to be formatted. One that is new is. Any other keeps the
   layout it has: formatted, a file with a layout of its own would bury the
   change among lines that nobody meant to touch. So it has to have been in the
   formatter's layout at the last commit, and right before the change too. A
   file that is not committed yet can be unreadable after a first try, and has
   no layout to keep then. *)
let to_format ~before path =
  let laid_out text =
    match printed path text with Ok out when same out text -> `Yes | Ok _ -> `No | Error _ -> `Unreadable
  in
  let committed = match run "git" [ "show"; "HEAD:./" ^ path ] with 0, text, _ -> Some text | _ -> None in
  match (committed, before path) with
  | None, None -> true
  | None, Some text -> laid_out text <> `No
  | Some text, Some now when now <> text -> laid_out text = `Yes && laid_out now <> `No
  | Some text, _ -> laid_out text = `Yes

(* An editor or another agent may write the file while the formatter works on
   what was in it. Then theirs stays. *)
let format path =
  let text = read path in
  match printed path text with
  | Error why -> `Unreadable why
  | Ok out when same out text -> `Formatted
  | Ok out ->
      if read path = text then (
        write path out;
        `Formatted)
      else `Written_meanwhile

(* In Reason a brace and a bar after a closing parenthesis or a name open a
   block and its first case, where a string cannot stand. Written without a
   space they begin one. *)
let bar_trap text =
  let n = String.length text in
  let rec back k = if k >= 0 && (text.[k] = ' ' || text.[k] = '\n' || text.[k] = '\t') then back (k - 1) else k in
  let rec from i =
    if i + 1 >= n then false
    else if text.[i] = '{' && text.[i + 1] = '|' then
      let k = back (i - 1) in
      (k >= 0 && match text.[k] with ')' | '_' | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' -> true | _ -> false)
      || from (i + 2)
    else from (i + 1)
  in
  from 0

let lay_out ~before paths =
  let left = ref [] and meanwhile = ref [] in
  let by_formatter name =
    match List.filter (fun path -> is_source path && formatter path = name) paths with
    | [] -> ()
    | paths -> (
        match works name with
        | Error None -> ()
        | Error (Some why) -> Printf.printf "%s: %d not formatted\n" why (List.length paths)
        | Ok () ->
            let mine, own = List.partition (to_format ~before) paths in
            left := !left @ own;
            let outcome = List.map (fun path -> (path, format path)) mine in
            let formatted = List.length (List.filter (fun (_, what) -> what = `Formatted) outcome) in
            if formatted > 0 then Printf.printf "formatted with %s: %d\n" name formatted;
            List.iter
              (function
                | _, `Unreadable why -> Printf.printf "%s could not format:\n%s\n" name (first_lines 6 why)
                | path, `Written_meanwhile -> meanwhile := path :: !meanwhile
                | _, `Formatted -> ())
              outcome;
            if name = "refmt" && List.exists (function path, `Unreadable _ -> bar_trap (read path) | _ -> false) outcome
            then print_endline "In Reason {| begins a string: write { | with a space.")
  in
  List.iter by_formatter [ "refmt"; "ocamlformat" ];
  if !left <> [] then Printf.printf "left in their own layout: %s\n" (String.concat " " !left);
  if !meanwhile <> [] then
    Printf.printf "not formatted, since something else wrote them meanwhile: %s\n" (String.concat " " (List.rev !meanwhile))

(* ---- Where a source is compiled *)

type sexp = Atom of string | List of sexp list

(* A Dune file as Dune reads it, up to what matters here. None for one that is
   not a list of stanzas, such as one written in OCaml. *)
let stanzas text =
  let n = String.length text in
  let exception Not_stanzas in
  let rec skip i =
    if i >= n then i
    else
      match text.[i] with
      | ' ' | '\n' | '\t' | '\r' -> skip (i + 1)
      | ';' -> ( match String.index_from_opt text i '\n' with Some j -> skip j | None -> n)
      | _ -> i
  in
  let rec items i found =
    let i = skip i in
    if i >= n || text.[i] = ')' then (List.rev found, i)
    else if text.[i] = '(' then
      let inside, j = items (i + 1) [] in
      if j >= n then raise Not_stanzas else items (j + 1) (List inside :: found)
    else if text.[i] = '"' then
      let rec close j = if j >= n then raise Not_stanzas else if text.[j] = '\\' then close (j + 2) else if text.[j] = '"' then j else close (j + 1) in
      let j = close (i + 1) in
      items (j + 1) (Atom (String.sub text (i + 1) (j - i - 1)) :: found)
    else
      let rec stop j = if j < n && not (String.contains " \n\t\r();\"" text.[j]) then stop (j + 1) else j in
      let j = stop i in
      items j (Atom (String.sub text i (j - i)) :: found)
  in
  match items 0 [] with
  | found, i when i >= n && List.for_all (function List _ -> true | Atom _ -> false) found -> Some found
  | _ -> None
  | exception Not_stanzas -> None

(* The Dune files of the project. Dune leaves out directories that begin with a
   dot or an underscore. *)
let dune_files () =
  let rec below dir found =
    Array.fold_left (fun found name ->
        if name = "" || name.[0] = '.' || name.[0] = '_' || name = "node_modules" then found
        else
          let path = if dir = "." then name else Filename.concat dir name in
          match (Unix.lstat path).st_kind with
          | Unix.S_DIR -> below path found
          | Unix.S_REG when name = "dune" -> path :: found
          | _ -> found
          | exception Unix.Unix_error _ -> found)
      found
      (try Sys.readdir dir with Sys_error _ -> [||])
  in
  below "." []

(* A path in one spelling: no "." and no ".." in it. *)
let plain path =
  let rec fold kept = function
    | [] -> List.rev kept
    | ("" | ".") :: rest -> fold kept rest
    | ".." :: rest -> fold (match kept with [] -> [] | _ :: kept -> kept) rest
    | part :: rest -> fold (part :: kept) rest
  in
  match fold [] (String.split_on_char '/' path) with [] -> "." | parts -> String.concat "/" parts

(* Whether a name fits a glob: *, ? and {a,b}. *)
let fits glob name =
  let rec choices glob =
    match String.index_opt glob '{' with
    | None -> [ glob ]
    | Some i -> (
        match String.index_from_opt glob i '}' with
        | None -> [ glob ]
        | Some j ->
            let first = String.sub glob 0 i and last = String.sub glob (j + 1) (String.length glob - j - 1) in
            String.split_on_char ',' (String.sub glob (i + 1) (j - i - 1))
            |> List.concat_map (fun choice -> choices (first ^ choice ^ last)))
  in
  let fits_one glob =
    let g = String.length glob and n = String.length name in
    let rec go i j =
      if i = g then j = n
      else
        match glob.[i] with
        | '*' -> go (i + 1) j || (j < n && go i (j + 1))
        | '?' -> j < n && go (i + 1) (j + 1)
        | c -> j < n && name.[j] = c && go (i + 1) (j + 1)
    in
    go 0 0
  in
  List.exists fits_one (choices glob)

(* What a directory with a Dune file does with sources: it has modules that Dune
   knows by name, those of a library, a program or a test, or others, those of
   a melange.emit or of a file that cannot be read here. *)
type directory = { modules : bool; others : bool; takes_subdirectories : bool; copies : (string * string) list }

let directories () =
  let known = Hashtbl.create 64 in
  let add dir change =
    let none = { modules = false; others = false; takes_subdirectories = false; copies = [] } in
    let now = Option.value ~default:none (Hashtbl.find_opt known dir) in
    Hashtbl.replace known dir (change now)
  in
  let rec stanza dir = function
    | List (Atom ("copy_files" | "copy_files#") :: arguments) ->
        let globs =
          List.concat_map (function Atom glob -> [ glob ] | List [ Atom "files"; Atom glob ] -> [ glob ] | List _ -> []) arguments
        in
        add dir (fun d ->
            { d with copies = List.map (fun glob -> (plain (Filename.concat dir (Filename.dirname glob)), Filename.basename glob)) globs @ d.copies })
    | List [ Atom "include_subdirs"; Atom ("unqualified" | "qualified") ] -> add dir (fun d -> { d with takes_subdirectories = true })
    | List (Atom "subdir" :: Atom name :: inside) -> List.iter (stanza (plain (Filename.concat dir name))) inside
    | List (Atom ("library" | "executable" | "executables" | "test" | "tests") :: _) -> add dir (fun d -> { d with modules = true })
    | List (Atom ("melange.emit" | "toplevel" | "include" | "dynamic_include") :: _) -> add dir (fun d -> { d with others = true })
    | _ -> ()
  in
  List.iter (fun file ->
      let dir = Filename.dirname file in
      add dir Fun.id;
      match stanzas (try read file with Sys_error _ -> "") with
      | Some found -> List.iter (stanza dir) found
      | None -> add dir (fun d -> { d with others = true }))
    (dune_files ());
  known

(* The directories that compile a source: its own, or one above that takes in
   its subdirectories, and those that copy it, as a native build does with the
   sources of the one for the browser. *)
let compiled_in known path =
  let dir = Filename.dirname path and name = Filename.basename path in
  let rec above dir =
    match Hashtbl.find_opt known dir with
    | Some { takes_subdirectories = true; _ } -> [ dir ]
    | _ -> if dir = "." then [] else above (Filename.dirname dir)
  in
  let own = match Hashtbl.find_opt known dir with Some d when d.modules || d.others -> [ dir ] | _ -> above dir in
  let copying =
    Hashtbl.fold (fun consumer d found -> if List.exists (fun (from, glob) -> from = dir && fits glob name) d.copies then consumer :: found else found) known []
  in
  own @ copying

(* ---- What Dune says *)

let within dir = if dir = "." then "" else dir ^ "/"

(* A text without the codes that colour it on a terminal. *)
let uncoloured text =
  let n = String.length text and out = Buffer.create (String.length text) in
  let rec from i =
    if i < n then
      if text.[i] = '\027' && i + 1 < n && text.[i + 1] = '[' then
        let rec skip j = if j < n && not (text.[j] >= '@' && text.[j] <= '~') then skip (j + 1) else j in
        from (skip (i + 2) + 1)
      else (Buffer.add_char out text.[i]; from (i + 1))
  in
  from 0;
  Buffer.contents out

(* Dune colours what it says where the environment forces it to, and has the
   compiler do so too, which then leaves out the quotes around names. *)
let dune targets =
  if targets = [] then (0, "")
  else (
    Unix.putenv "CLICOLOR_FORCE" "0";
    Unix.putenv "OCAML_COLOR" "never";
    let code, out, err = run "dune" ("build" :: List.sort_uniq compare targets) in
    (code, uncoloured (out ^ err)))

let contains part text =
  let n = String.length part in
  let rec from i = i + n <= String.length text && (String.sub text i n = part || from (i + 1)) in
  from 0

(* Dune breaks its long lines. *)
let on_one_line text =
  String.map (function '\n' -> ' ' | c -> c) text |> String.split_on_char ' ' |> List.filter (( <> ) "") |> String.concat " "

(* One error: the file it is in, its text, and what tells it from others, which
   is not the line, since a change moves that. *)
type problem = { file : string; text : string; sign : string }

(* The errors in what Dune said. A Dune that watches the project answers for
   this one, with whole paths, some lines of its own, and errors said twice. *)
let problems said =
  let root = Sys.getcwd () ^ "/" in
  let relative file =
    let n = String.length root in
    if String.starts_with ~prefix:root file then String.sub file n (String.length file - n) else file
  in
  let named line =
    match String.split_on_char '"' line with "File " :: file :: _ -> Some (relative file) | _ -> None
  in
  let shown line =
    (* The source under the error, with its line number or the marks below it. *)
    let line = String.trim line in
    line = "" || line = "..." || line = "...."
    || String.for_all (fun c -> c = '^' || c = ' ') line
    || match String.index_opt line '|' with Some i -> String.for_all (fun c -> (c >= '0' && c <= '9') || c = ' ') (String.sub line 0 i) | None -> false
  in
  let close file lines =
    let lines = match List.rev lines with [] -> [] | first :: rest -> (
      match String.split_on_char '"' first with
      | before :: _ :: after -> String.concat "\"" (before :: file :: after) :: rest
      | _ -> first :: rest)
    in
    let lines = List.filter (fun line -> String.trim line <> "") lines in
    let words = on_one_line (String.concat " " (List.filter (fun line -> not (shown line)) (match lines with [] -> [] | _ :: rest -> rest))) in
    let words = if String.starts_with ~prefix:"Error: " words then String.sub words 7 (String.length words - 7) else words in
    { file; text = String.concat "\n" lines; sign = file ^ ": " ^ String.sub words 0 (min 80 (String.length words)) }
  in
  let rec split current found = function
    | [] -> List.rev (match current with Some (file, lines) -> close file lines :: found | None -> found)
    | line :: rest -> (
        match (named line, current) with
        | Some file, Some (before, lines) -> split (Some (file, [ line ])) (close before lines :: found) rest
        | Some file, None -> split (Some (file, [ line ])) found rest
        | None, Some _ when String.starts_with ~prefix:"Error: Build failed with" line -> split current found rest
        | None, Some (file, lines) -> split (Some (file, line :: lines)) found rest
        | None, None -> split None found rest)
  in
  let all = split None [] (String.split_on_char '\n' said) in
  let place problem = List.hd (String.split_on_char '\n' problem.text) in
  List.fold_left (fun kept problem -> if List.exists (fun k -> k.sign = problem.sign && place k = place problem) kept then kept else problem :: kept) [] all
  |> List.rev

(* All that a directory has to compile, for the browser and natively. Dune's
   alias check goes as far as the types. It leaves out linking, bundling and
   other rules, which take long and say little of a change. *)
let whole dir = Printf.sprintf "@%scheck" (within dir)

(* A module by its name, for a file of a library, a program or a test. The
   implementation is checked against its interface, which can be there first. *)
let by_name dir path =
  let stem = Filename.remove_extension path in
  let what = if List.exists (fun suffix -> Sys.file_exists (stem ^ suffix)) [ ".ml"; ".re" ] then "cmt" else "cmti" in
  Printf.sprintf "%%{%s:%s%s}" what (within dir) (String.capitalize_ascii (Filename.basename stem))

(* What Dune says of the directories that compile the files, each file with
   each directory, but for those that Dune is told to leave out. It says so of
   the first such and looks at nothing else. *)
let ask known paths =
  let compiled =
    List.concat_map (fun path -> List.map (fun dir -> (path, dir)) (if is_dune path then [ Filename.dirname path ] else compiled_in known path)) paths
  in
  let rec of_them compiled =
    let code, said = dune (List.map (fun (_, dir) -> whole dir) compiled) in
    let refused dir = code <> 0 && contains (Printf.sprintf "Don't know about directory %s specified" dir) (on_one_line said) in
    match List.partition (fun (_, dir) -> refused dir) compiled with
    | [], _ -> (compiled, code, said)
    | _, others -> of_them others
  in
  of_them compiled

let known_for paths = if List.exists is_source paths then directories () else Hashtbl.create 1

(* ---- What did not compile before *)

(* [state] names a directory of the caller's, in which a session keeps the
   directories it has looked at and the errors that were there. *)
let kept state name = match read (Filename.concat state name) with text -> List.filter (( <> ) "") (String.split_on_char '\n' text) | exception Sys_error _ -> []

let look state paths =
  let known = known_for paths in
  let looked = kept state "directories" in
  let dirs = List.concat_map (fun path -> if is_dune path then [ Filename.dirname path ] else compiled_in known path) paths |> List.sort_uniq compare in
  if List.exists (fun dir -> not (List.mem dir looked)) dirs then (
    let _, code, said = ask known paths in
    let there = if code = 0 then [] else List.map (fun p -> p.sign) (problems said) in
    let save name lines = write (Filename.concat state name) (String.concat "\n" (List.sort_uniq compare lines) ^ "\n") in
    save "errors" (kept state "errors" @ there);
    save "directories" (looked @ dirs))

(* ---- What a change did *)

(* Type-checks the changed files wherever they are compiled, and says what is
   wrong with them, and with something beside them if that is new. False if
   anything there does not compile. *)
let build ?state paths =
  let known = known_for paths in
  let compiled, code, said = ask known paths in
  let spoken names = String.concat " " (List.sort_uniq compare names) in
  let show n problems = String.concat "\n" (List.map (fun p -> p.text) problems) |> first_lines n in
  (if compiled <> [] then
     if code = 0 then Printf.printf "compiles: %s\n" (spoken (List.map snd compiled))
     else
       let all = problems said in
       let looked = match state with Some state -> List.for_all (fun (_, dir) -> List.mem dir (kept state "directories")) compiled | None -> false in
       let earlier = match state with Some state -> kept state "errors" | None -> [] in
       let is_new p = not (List.mem p.sign earlier) in
       let about (path, dir) p = p.file = path || p.file = within dir ^ Filename.basename path in
       (* Whether a file compiles in a directory that as a whole does not. No
          error in it is not enough, since something it uses can be wrong. And
          one that several directories compile can have an error in one of them
          that names the file and not the directory. Then Dune is asked for it
          alone, where it knows it by name and does not watch. *)
       let alone (path, dir) =
         let mine = List.filter (about (path, dir)) all in
         let in_several = List.length (List.filter (fun (p, _) -> p = path) compiled) > 1 in
         if mine <> [] && not (in_several && List.exists (fun p -> p.file = path) mine) then `Broken mine
         else
           let by_what_it_said = if mine = [] then `No_error else `Broken mine in
           match Hashtbl.find_opt known dir with
           | Some { modules = true; _ } when is_source path -> (
               match dune [ by_name dir path ] with
               | 0, _ -> `Compiles
               | _, output ->
                   let found = problems output in
                   if found = [] || contains "does not exist" (on_one_line output) || contains "Server returned error" output then by_what_it_said
                   else `Broken found)
           | _ -> by_what_it_said
       in
       let results = List.map (fun one -> (one, alone one)) compiled in
       let name (path, dir) = if Filename.dirname path = dir then path else path ^ " in " ^ dir in
       let broken = List.filter_map (function one, `Broken found -> Some (one, found) | _ -> None) results in
       let now, before = List.partition (fun (_, found) -> List.exists is_new found) broken in
       let names list = String.concat ", " (List.map (fun (one, _) -> name one) list) in
       let fine what = List.filter_map (fun ((path, _), result) -> if result = what && not (List.exists (fun ((p, _), _) -> p = path) broken) then Some path else None) results in
       if now <> [] then
         Printf.printf "does not compile: %s\n%s\n" (names now)
           (show 30 (List.concat_map (fun (_, found) -> List.filter is_new found) now
                     |> List.fold_left (fun kept p -> if List.exists (fun k -> k.text = p.text) kept then kept else kept @ [ p ]) []));
       if before <> [] then
         Printf.printf "does not compile, and did not before the change: %s\n%s\n" (names before) (show 4 (List.concat_map snd before));
       let unsure = fine `No_error in
       let sure = List.filter (fun path -> not (List.mem path unsure)) (fine `Compiles) in
       if sure <> [] then Printf.printf "compiles: %s\n" (spoken sure);
       if unsure <> [] then Printf.printf "no error in: %s\n" (spoken unsure);
       let beside = List.filter (fun p -> is_new p && not (List.exists (fun (_, found) -> List.exists (fun f -> f.sign = p.sign) found) broken)) all in
       if beside <> [] then
         Printf.printf "%s\n%s\n"
           (if looked then "Something beside it compiled before the change and does not now:" else "Something beside it does not compile, because of the change or since before:")
           (show 12 beside)
       else if all = [] then Printf.printf "Dune failed:\n%s\n" (first_lines 12 said));
  let nowhere = List.filter (fun path -> is_source path && not (List.mem_assoc path compiled)) paths in
  if nowhere <> [] then Printf.printf "not checked, since Dune compiles them nowhere: %s\n" (spoken nowhere);
  code = 0

(* ---- Both, for ./ocai put and for a harness *)

(* [before] gives what was in a file right before the change, None if there was
   no such file. False if the build fails. *)
let follow ?state ~format ~build:builds ~before paths =
  if format then lay_out ~before paths;
  (not builds) || build ?state paths

exception Refused of string

(* The files that something else has just written, each inside the project, in
   one spelling. What git ignores is generated, or somebody's own. *)
let accept raw =
  let refuse why = raise (Refused (raw ^ why)) in
  if not (Filename.is_relative raw) then refuse " is not relative to this directory";
  let parts = List.filter (fun part -> part <> "" && part <> ".") (String.split_on_char '/' raw) in
  if parts = [] || List.mem ".." parts then refuse " is not a file in this directory";
  let path = String.concat "/" parts in
  if not (Sys.file_exists path) || Sys.is_directory path then refuse " is not a file";
  (* A link may lead out of this directory, which the path does not show. *)
  let root = Unix.realpath "." in
  let inside = if String.ends_with ~suffix:"/" root then root else root ^ "/" in
  if not (String.starts_with ~prefix:inside (Unix.realpath path)) then refuse " leads out of this directory";
  let ignored = List.mem "_build" parts || match run "git" [ "check-ignore"; "--quiet"; "--"; path ] with 0, _, _ -> true | _ -> false in
  if ignored then None else Some path

let usage = "Usage: [--no-format] [--no-build] [--before DIR] [--state DIR] PATH... | --look DIR PATH... | --formatters"

(* --before DIR names a directory that holds, under the same paths, what the
   files were right before the change. --look DIR, ahead of a change of files,
   keeps in DIR what does not compile where they are compiled, and --state DIR
   after it leaves that out. --formatters prints the formatters that work here. *)
let main arguments =
  let rec options format build earlier state = function
    | "--no-format" :: rest -> options false build earlier state rest
    | "--no-build" :: rest -> options format false earlier state rest
    | "--before" :: dir :: rest -> options format build (Some dir) state rest
    | "--state" :: dir :: rest -> options format build earlier (Some dir) rest
    | paths -> (format, build, earlier, state, paths)
  in
  match arguments with
  | [ "--formatters" ] ->
      List.iter (fun name -> if works name = Ok () then print_endline name) [ "refmt"; "ocamlformat" ];
      0
  (* A file that is still to be written counts too: its directory is there. *)
  | "--look" :: dir :: (_ :: _ as paths) -> look dir (List.map plain (List.filter Filename.is_relative paths)); 0
  | _ -> (
      match options true true None None arguments with
      | _, _, _, _, [] -> prerr_endline usage; 2
      | _, _, _, _, paths when List.exists (String.starts_with ~prefix:"-") paths -> prerr_endline usage; 2
      | format, build, earlier, state, paths -> (
          let before path =
            match earlier with
            | Some dir when Sys.file_exists (Filename.concat dir path) -> Some (read (Filename.concat dir path))
            | _ -> None
          in
          match List.filter_map accept paths |> List.sort_uniq compare with
          | paths -> if follow ?state ~format ~build ~before paths then 0 else 1
          | exception Refused why -> prerr_endline ("ocai: put --after: " ^ why); 1))
