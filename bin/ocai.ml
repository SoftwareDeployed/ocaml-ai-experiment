open Parsetree

let usage = {|Usage: ocai brief [DIR]
       ocai map [DIR]
       ocai show QUERY[,QUERY...] [DIR]
       ocai source NAME[,NAME...] [DIR]
       ocai expand FILE [TYPE]
       ocai put [--no-format] [--no-build] < CHANGES
       ocai put [--no-format] [--no-build] --after PATH...
       ocai lint [DIR]
       ocai sync [--check] [--less|--put|--put-tool] [FILE]

OCaml (.ml, .mli) and Reason (.re, .rei) sources are read alike. map, show and
lint need refmt on PATH for Reason files.
brief lists the Dune, OCaml and Reason sources under DIR (default: .) with sizes,
then prints Dune files, interfaces and modules without an interface in full,
up to 8000 bytes. What does not fit is summarized. Above 200 sources it prints
directory totals, the libraries and preprocessors in use and interface symbols.
Either way it names the derivers the sources use and what the files using one
open, counted from the text of every source.
map lists top-level declarations in interfaces under DIR (default: .).
show prints an interface, or the declarations a query names, as written with
their documentation comments, e.g. Foo.t,Bar. A query that names nothing is
reported first, with close names, and the others are still answered.
For a module without an interface file, or a name that an include or a
preprocessor adds, it prints the signature the compiler inferred, from the last
build of the project or from an installed library.
source prints the definitions of names, as written, from the implementations
under DIR, e.g. source scope,Session.invalidate "$(ocamlfind query dream)".
For an installed library it also looks in the directories next to DIR whose
names begin alike.
expand lists the values that derivers generated in a source file, by type, or
prints the code generated for TYPE. It reads what the last build preprocessed.
put applies every change of a step in one call. CHANGES may begin with lines
NAME=DIRECTORY, used as $NAME in paths, and has one section for each change:
== PATH with the whole text of a file, == PATH @ NAME with the new text of the
definition NAME (in a Dune file, of the stanza with that name), == PATH + with
text to add at the end, == PATH ~ with text to find, a line ==>, and its
replacement, or nothing after it to take the text out. Nothing is written
unless every section applies, and no path leaves the current directory. It
then formats changed sources with refmt and, where there is an .ocamlformat,
with ocamlformat, builds their directories and prints the first error. A
source is formatted if it is new or was in the formatter's layout at the last
commit. One with a layout of its own is left in it, and named. A line of a
text cannot begin with "== ".
put --after PATH... does only that last part for files that something else
has just written: it formats them and builds their directories.
lint reports public values without documentation, values that can raise without
saying so, undocumented types whose deriver adds public values, and modules
behind an interface that use the file system, clock, randomness or standard
streams directly. It reads syntax, one module at a time.
sync writes the brief for the current directory into a generated block in FILE
(default: AGENTS.md) and keeps the rest of the file. --check fails if it is stale.
--less adds a section that asks agents to write fewer output tokens, in the
project's terms; --put adds it with a rule that asks for ./ocai put in place of
separate write and edit calls; --put-tool adds it with that rule about the put
tool of the pi extension; --no-less removes it; without any of them the block
keeps what it has.
Module names come from filenames. map and lint do not expand includes.|}

let fail fmt =
  Printf.ksprintf (fun msg -> Printf.eprintf "ocai: %s\n%!" msg; exit 1) fmt

(* The atoms and parentheses of a Dune file. A comment runs to the end of its
   line, and a quoted name loses its quotes. A missing file has none. *)
let dune_tokens path =
  let text =
    match In_channel.with_open_bin path In_channel.input_all with
    | text -> text
    | exception Sys_error _ -> ""
  in
  let atom = Buffer.create 16 and found = ref [] in
  let comment = ref false and quoted = ref false in
  let flush () =
    if Buffer.length atom > 0 then (
      found := Buffer.contents atom :: !found;
      Buffer.clear atom)
  in
  String.iter (fun c ->
      if !comment then (if c = '\n' then comment := false)
      else if !quoted then (
        if c = '"' then (quoted := false; flush ()) else Buffer.add_char atom c)
      else
        match c with
        | ';' -> flush (); comment := true
        | '"' -> flush (); quoted := true
        | '(' | ')' -> flush (); found := String.make 1 c :: !found
        | ' ' | '\t' | '\n' | '\r' -> flush ()
        | c -> Buffer.add_char atom c)
    text;
  flush ();
  List.rev !found

(* The names in one field of the given Dune files, such as libraries or pps,
   with the number of fields that name each, most used first. Flags, variables
   and nested forms are left out. *)
let dune_uses field paths =
  let counts = Hashtbl.create 64 in
  let rec scan = function
    | "(" :: name :: rest when name = field -> args 0 rest
    | _ :: rest -> scan rest
    | [] -> ()
  and args depth = function
    | "(" :: rest -> args (depth + 1) rest
    | ")" :: rest -> if depth = 0 then scan rest else args (depth - 1) rest
    | name :: rest ->
        if depth = 0 && not (List.mem name.[0] [ '-'; ':'; '%' ]) then
          Hashtbl.replace counts name
            (1 + Option.value ~default:0 (Hashtbl.find_opt counts name));
        args depth rest
    | [] -> ()
  in
  List.iter (fun path -> scan (dune_tokens path)) paths;
  Hashtbl.fold (fun name uses rest -> (name, uses) :: rest) counts []
  |> List.sort (fun (a, n) (b, m) -> if n <> m then compare m n else compare a b)

(* Subdirectories that Dune itself ignores from [dir]: those left out by a
   (dirs ...) stanza and those named in (data_only_dirs ...) or
   (vendored_dirs ...). Plain names, :standard and \ are understood. Any other
   form keeps every directory. *)
let dune_skips dir =
  let tokens = dune_tokens (Filename.concat dir "dune") in
  let rec scan depth acc = function
    | "(" :: (("dirs" | "data_only_dirs" | "vendored_dirs") as kind) :: rest when depth = 0 ->
        let rec names taken = function
          | ")" :: rest -> scan 0 ((kind, Some (List.rev taken)) :: acc) rest
          | "(" :: _ | [] -> (kind, None) :: acc
          | name :: rest -> names (name :: taken) rest
        in
        names [] rest
    | "(" :: rest -> scan (depth + 1) acc rest
    | ")" :: rest -> scan (max 0 (depth - 1)) acc rest
    | _ :: rest -> scan depth acc rest
    | [] -> acc
  in
  let stanzas = scan 0 [] tokens in
  let plain =
    List.for_all (fun name ->
        name = ":standard" || name = "\\"
        || not (String.contains name '*' || name.[0] = ':' || name.[0] = '%'))
  in
  let named kind = List.filter_map (fun (k, names) -> if k = kind then Some names else None) stanzas in
  let excluded =
    List.concat_map (function Some names when plain names -> names | _ -> [])
      (named "data_only_dirs" @ named "vendored_dirs")
  in
  let allowed =
    match named "dirs" with
    | [ Some names ] when plain names ->
        let rec split kept = function
          | "\\" :: minus -> (kept, minus)
          | name :: rest -> split (name :: kept) rest
          | [] -> (kept, [])
        in
        let kept, minus = split [] names in
        fun entry ->
          (List.mem ":standard" kept || List.mem entry kept) && not (List.mem entry minus)
    | _ -> fun _ -> true
  in
  fun entry -> List.mem entry excluded || not (allowed entry)

(* Regular files under [dir] whose name satisfies [keep], with their sizes.
   Skip hidden entries, build output, installed packages and directories that
   Dune ignores. Never follow links. *)
let files keep dir =
  let rec walk dir acc =
    let skip = dune_skips dir in
    Array.fold_left
      (fun acc entry ->
        if String.starts_with ~prefix:"." entry || entry = "_build" || entry = "_opam"
        then acc
        else
          let path = Filename.concat dir entry in
          match Unix.lstat path with
          | { Unix.st_kind = Unix.S_DIR; _ } -> if skip entry then acc else walk path acc
          | { Unix.st_kind = Unix.S_REG; st_size; _ } when keep entry ->
              (path, st_size) :: acc
          | _ -> acc)
      acc (Sys.readdir dir)
  in
  if not (Sys.is_directory dir) then fail "not a directory: %s" dir;
  List.sort compare (walk dir [])

(* OCaml and Reason sources are treated alike: .mli and .rei are interfaces,
   .ml and .re implementations. *)
let ends path suffixes = List.exists (Filename.check_suffix path) suffixes
let is_interface path = ends path [ ".mli"; ".rei" ]
let is_implementation path = ends path [ ".ml"; ".re" ]
let is_reason path = ends path [ ".re"; ".rei" ]

(* The interface of an implementation or the other way round, existing or not. *)
let sibling path =
  if is_interface path then String.sub path 0 (String.length path - 1) else path ^ "i"

let module_name path =
  String.capitalize_ascii (Filename.remove_extension (Filename.basename path))

let interfaces dir =
  files is_interface dir
  |> List.map (fun (path, _) -> (module_name path, path))
  |> List.sort compare

let parse_with parser kind path =
  In_channel.with_open_text path (fun channel ->
      let lexbuf = Lexing.from_channel channel in
      Location.init lexbuf path;
      try parser lexbuf with
      | Syntaxerr.Error _ | Lexer.Error _ | Parsing.Parse_error ->
          let pos = Lexing.lexeme_start_p lexbuf in
          fail "%s:%d:%d: invalid %s syntax" path pos.pos_lnum
            (pos.pos_cnum - pos.pos_bol + 1) kind)

(* Reason goes through refmt, which hands back the compiler's own syntax tree. *)
let reason_tree (type a) (kind : a Pparse.ast_kind) path : (a, string) result =
  let tree = Filename.temp_file "ocai" ".ast" in
  let command =
    Filename.quote_command "refmt" ~stdout:tree
      [ "--parse"; "re"; "--print"; "binary"; "--interface";
        string_of_bool (is_interface path); path ]
  in
  let result =
    match Sys.command command with
    | 0 -> (try Ok (Pparse.read_ast kind tree) with _ -> Error "cannot read the tree refmt printed")
    | 127 -> Error "reading Reason needs refmt on PATH (opam install reason)"
    | _ -> Error "invalid Reason syntax"
  in
  (* Pparse.read_ast deletes the file it has read. *)
  (try Sys.remove tree with Sys_error _ -> ());
  result

let read_reason kind path =
  match reason_tree kind path with Ok tree -> tree | Error reason -> fail "%s: %s" path reason

let parse path =
  if is_reason path then read_reason Pparse.Signature path
  else parse_with Parse.interface "interface" path

let parse_implementation path =
  if is_reason path then read_reason Pparse.Structure path
  else parse_with Parse.implementation "implementation" path

let label path =
  if String.starts_with ~prefix:"./" path
  then String.sub path 2 (String.length path - 2) else path

(* The first place at or after [from] where [sub] occurs in [s]. *)
let find_from s from sub =
  let n = String.length sub and m = String.length s in
  let rec same i j = j = n || (s.[i + j] = sub.[j] && same i (j + 1)) in
  let rec at i = if i + n > m then None else if same i 0 then Some i else at (i + 1) in
  at (max 0 from)

let find_sub sub s = find_from s 0 sub

(* The names an item declares. A recursive group declares several. *)
let names item =
  let module_name m = Option.map (fun name -> ("module", name)) m.pmd_name.txt in
  match item.psig_desc with
  | Psig_value v -> [ ("val", v.pval_name.txt) ]
  | Psig_type (_, ts) ->
      List.map (fun t -> ("type", t.ptype_name.txt)) ts
  | Psig_module m -> Option.to_list (module_name m)
  | Psig_recmodule ms -> List.filter_map module_name ms
  | Psig_modtype m -> [ ("module type", m.pmtd_name.txt) ]
  | Psig_exception e -> [ ("exception", e.ptyexn_constructor.pext_name.txt) ]
  | _ -> []

let summary (name, path) =
  let entries = List.concat_map names (parse path) in
  String.concat ""
    (Printf.sprintf "%s (%s)" name path
     :: List.map (fun (kind, id) -> Printf.sprintf "  %s %s" kind id) entries)

(* Read everything first, so a file that cannot be parsed prints nothing. *)
let map dir = interfaces dir |> List.map summary |> List.iter print_endline

(* Orientation in one call: what exists, how it builds and the public contract.
   Implementations behind an interface are listed, never printed. The result
   says whether the tree was too large to print in full. *)
let budget = 8000

(* A deriver needs helpers in scope, and each project has its own way of
   providing them: usually the file opens a module of primitives. Without it
   the first build fails with an unbound value. This names the derivers the
   sources use, the number of files using each, and the modules that at least
   half of those files open. It reads text, not syntax: a count over every
   source, so a deriver named in a comment counts too. *)
let derivers sources =
  let part c =
    match c with 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' | '.' | '\'' -> true | _ -> false
  in
  (* The names in the payload of one attribute. Options in braces and
     arguments after a tilde are not derivers. *)
  let names payload =
    let token = Buffer.create 16 and found = ref [] and braces = ref 0 and argument = ref false in
    let flush () =
      let name = Buffer.contents token in
      Buffer.clear token;
      if name <> "" then (
        (match name.[0] with
         | 'a' .. 'z' | '_' when !braces = 0 && not !argument -> found := name :: !found
         | _ -> ());
        argument := false)
    in
    String.iter (fun c ->
        match c with
        | '{' -> flush (); incr braces
        | '}' -> flush (); decr braces
        | '~' -> flush (); argument := true
        | c when part c -> Buffer.add_char token c
        | _ -> flush ())
      payload;
    flush ();
    !found
  in
  let used text =
    let length = String.length text in
    let rec scan from found =
      match find_from text from "deriving" with
      | None -> found
      | Some at ->
          let rec back i = if i >= 0 && text.[i] = ' ' then back (i - 1) else i in
          let i = back (at - 1) in
          let attribute =
            i >= 1 && text.[i] = '@'
            && (text.[i - 1] = '[' || (i >= 2 && text.[i - 1] = '@' && text.[i - 2] = '['))
          in
          let start =
            let rec word i = if i < length && part text.[i] then word (i + 1) else i in
            word (at + String.length "deriving")
          in
          if not attribute then scan start found
          else
            let rec close i depth =
              if i >= length then length
              else
                match text.[i] with
                | ']' when depth = 0 -> i
                | ']' -> close (i + 1) (depth - 1)
                | '[' -> close (i + 1) (depth + 1)
                | _ -> close (i + 1) depth
            in
            let stop = close start 0 in
            scan stop (names (String.sub text start (stop - start)) @ found)
    in
    List.sort_uniq compare (scan 0 [])
  in
  let opened text =
    List.filter_map (fun line ->
        let line = String.trim line in
        let after prefix =
          if String.starts_with ~prefix line then
            Some (String.sub line (String.length prefix) (String.length line - String.length prefix))
          else None
        in
        match (after "open! ", after "open ") with
        | Some rest, _ | None, Some rest ->
            let rest = String.trim rest in
            let stop = ref 0 in
            while !stop < String.length rest && part rest.[!stop] do incr stop done;
            let name = String.sub rest 0 !stop in
            if name <> "" && Char.uppercase_ascii name.[0] = name.[0] && name.[0] <> '_' then Some name
            else None
        | None, None -> None)
      (String.split_on_char '\n' text)
    |> List.sort_uniq compare
  in
  let uses = Hashtbl.create 16 in
  List.iter (fun (path, _) ->
      if is_interface path || is_implementation path then
        let text = In_channel.with_open_bin path In_channel.input_all in
        match used text with
        | [] -> ()
        | found ->
            let opens = opened text in
            List.iter (fun name ->
                let files, seen = Option.value ~default:(0, []) (Hashtbl.find_opt uses name) in
                Hashtbl.replace uses name (files + 1, opens @ seen))
              found)
    sources;
  Hashtbl.fold (fun name (files, opens) rest -> (name, files, opens) :: rest) uses []
  |> List.sort (fun (a, m, _) (b, n, _) -> compare (n, a) (m, b))
  |> List.filteri (fun i _ -> i < 8)
  |> List.map (fun (name, files, opens) ->
         let counted =
           List.sort_uniq compare opens
           |> List.map (fun m -> (List.length (List.filter (( = ) m) opens), m))
           |> List.filter (fun (n, _) -> files >= 2 && 2 * n >= files)
           |> List.sort (fun (m, a) (n, b) -> compare (n, a) (m, b))
           |> List.filteri (fun i _ -> i < 2)
         in
         Printf.sprintf "%s in %d file%s%s" name files
           (if files = 1 then "" else "s")
           (match counted with
            | [] -> ""
            | _ ->
                ", "
                ^ String.concat " and "
                    (List.mapi (fun i (n, m) ->
                         Printf.sprintf "%d %sopen %s" n (if i = 0 then "of which " else "") m)
                       counted)))

let brief_text dir =
  let source entry =
    List.mem entry [ "dune"; "dune-project"; "dune-workspace" ]
    || is_interface entry || is_implementation entry
  in
  let dir =
    let n = String.length dir in
    if n > 1 && dir.[n - 1] = '/' then String.sub dir 0 (n - 1) else dir
  in
  let sources = files source dir in
  if sources = [] then fail "no Dune or OCaml sources under %s" dir;
  let out = Buffer.create 4096 in
  let print path =
    let text = In_channel.with_open_bin path In_channel.input_all in
    Printf.bprintf out "== %s\n%s" (label path) text;
    if not (String.ends_with ~suffix:"\n" text) then Buffer.add_char out '\n'
  in
  (* Build files first, then interfaces, then modules that have none. *)
  let rank path =
    if is_interface path then Some 1
    else if not (is_implementation path) then Some 0
    else if List.mem_assoc (sibling path) sources then None
    else Some 2
  in
  (* How the sources use derivers, so new code brings the same helpers in. *)
  let conventions () =
    match derivers sources with
    | [] -> ()
    | found ->
        Printf.bprintf out "Derivers in use: %s%s\n" (String.concat "; " found)
          (if List.exists (fun line -> find_sub " open " line <> None) found then
             ". A file that derives usually needs the same open. To see how a deriver \
              encodes a type, build and run ./ocai expand FILE TYPE: it prints the \
              generated code."
           else
             ". To see how a deriver encodes a type, build and run ./ocai expand FILE \
              TYPE: it prints the generated code.")
  in
  Buffer.add_string out "Sources in bytes (hidden and build directories skipped):\n";
  if List.length sources > 200 then (
    (* A large tree: totals two levels down, what it is built from and its
       interfaces by symbol. The caller narrows from there. *)
    let group path =
      let folder = Filename.dirname path and prefix = String.length dir + 1 in
      if String.length folder <= prefix then dir
      else
        match
          String.split_on_char '/' (String.sub folder prefix (String.length folder - prefix))
        with
        | first :: second :: _ -> String.concat "/" [ dir; first; second ]
        | parts -> String.concat "/" (dir :: parts)
    in
    let totals = Hashtbl.create 64 in
    List.iter (fun (path, size) ->
        let key = group path in
        let files, bytes = Option.value ~default:(0, 0) (Hashtbl.find_opt totals key) in
        Hashtbl.replace totals key (files + 1, bytes + size))
      sources;
    Hashtbl.fold (fun key total rest -> (key, total) :: rest) totals []
    |> List.sort compare
    |> List.iter (fun (key, (files, bytes)) ->
           Printf.bprintf out "  %s/  %d file%s, %d bytes\n" (label key) files
             (if files = 1 then "" else "s") bytes);
    let paths keep = List.filter_map (fun (path, _) -> if keep path then Some path else None) sources in
    let interfaces = paths is_interface in
    Printf.bprintf out
      "%d sources, %d of them interfaces: too many to print. Run ./ocai brief DIR on \
       the directory you will change.\n"
      (List.length sources) (List.length interfaces);
    (* What the tree is built from, so new code follows it. *)
    let dunes = paths (fun path -> Filename.basename path = "dune") in
    let vocabulary title field =
      let uses = dune_uses field dunes in
      let shown = List.filteri (fun i _ -> i < 24) uses in
      if uses <> [] then
        Printf.bprintf out "%s: %s%s\n" title
          (String.concat ", " (List.map (fun (name, n) -> Printf.sprintf "%s %d" name n) shown))
          (match List.length uses - List.length shown with
           | 0 -> ""
           | more -> Printf.sprintf ", %d more" more)
    in
    vocabulary "Libraries, with the number of Dune stanzas using each" "libraries";
    vocabulary "Preprocessors" "pps";
    conventions ();
    (* The contracts, by symbol, while half the budget lasts. Twin directories
       that give one module the same symbols share a line. *)
    let symbols path =
      String.concat ""
        (List.map (fun (kind, id) -> Printf.sprintf "  %s %s" kind id)
           (List.concat_map names (parse path)))
    in
    let line (name, found, symbols) =
      Printf.bprintf out "  %s (%s)%s\n" name (String.concat ", " (List.rev found)) symbols
    in
    if interfaces <> [] then
      Buffer.add_string out "Interfaces (./ocai show MODULE DIR prints one in full):\n";
    let pending, hidden, _ =
      List.sort compare (List.map (fun path -> (module_name path, label path)) interfaces)
      |> List.fold_left (fun (pending, hidden, left) (name, path) ->
             if left <= 0 then (pending, hidden + 1, left)
             else
               let symbols = symbols path in
               match pending with
               | Some (twin, found, same) when twin = name && same = symbols ->
                   (Some (twin, path :: found, same), hidden, left - String.length path)
               | _ ->
                   Option.iter line pending;
                   let cost = String.length name + String.length path + String.length symbols in
                   if cost > left then (None, hidden + 1, 0)
                   else (Some (name, [ path ], symbols), hidden, left - cost))
           (None, 0, budget / 2)
    in
    Option.iter line pending;
    if hidden > 0 then
      Printf.bprintf out "  %d more interface%s (./ocai map DIR)\n" hidden
        (if hidden = 1 then "" else "s");
    (match
       List.filter (fun (path, _) -> Filename.dirname path = dir && rank path = Some 0) sources
     with
     | [] -> ()
     | own ->
         Printf.bprintf out "Build files here:%s\n"
           (String.concat ""
              (List.map (fun (path, size) -> Printf.sprintf "  %s %d" (label path) size) own)));
    (true, Buffer.contents out))
  else (
  List.sort_uniq compare (List.map (fun (path, _) -> Filename.dirname path) sources)
  |> List.iter (fun folder ->
         let here = List.filter (fun (path, _) -> Filename.dirname path = folder) sources in
         Printf.bprintf out "  %s/" (label folder);
         List.iter (fun (path, size) ->
             Printf.bprintf out "  %s %d" (Filename.basename path) size) here;
         Buffer.add_char out '\n');
  conventions ();
  Printf.bprintf out
    "In full below, up to %d bytes: Dune files, interfaces, modules without an \
     interface. Other implementations are listed only.\n" budget;
  let candidates =
    List.filter_map (fun (path, size) ->
        if size = 0 then None else Option.map (fun rank -> (rank, path, size)) (rank path))
      sources
    |> List.sort compare
  in
  let shown, omitted, _ =
    List.fold_left (fun (shown, omitted, left) ((_, path, size) as file) ->
        let cost = size + String.length (label path) + 4 in
        if cost <= left then (file :: shown, omitted, left - cost)
        else (shown, file :: omitted, left))
      ([], [], budget) candidates
  in
  List.iter (fun (_, path, _) -> print path) (List.rev shown);
  if omitted <> [] then (
    Buffer.add_string out
      "Not shown, over the budget. Use ./ocai show MODULE or ./ocai brief DIR:\n";
    (* Interfaces keep their symbols while a second budget lasts. Other files
       are only counted: their names and sizes are in the list above. *)
    let hidden, others, _ =
      List.fold_left (fun (hidden, others, left) (rank, path, _) ->
          if rank <> 1 then (hidden, others + 1, left)
          else
            let line = summary (module_name path, label path) in
            if String.length line <= left then (
              Printf.bprintf out "  %s\n" line;
              (hidden, others, left - String.length line))
            else (hidden + 1, others, 0))
        (0, 0, budget) (List.rev omitted)
    in
    let count n what = Printf.sprintf "%d %s%s" n what (if n = 1 then "" else "s") in
    if hidden > 0 then Printf.bprintf out "  %s (./ocai map DIR)\n" (count hidden "more interface");
    if others > 0 then Printf.bprintf out "  %s\n" (count others "other file"));
  (false, Buffer.contents out))

(* Nothing is printed if an interface cannot be parsed. *)
let brief dir = print_string (snd (brief_text dir))

(* Is each interface sufficient on its own? A reader who trusts it should not
   need the implementation: public values are documented, a value that can
   raise says so, and a module behind an interface does not reach for the
   outside world unless it is the edge that owns it. The check is syntactic
   and per module: it follows helpers in the same file, not other modules. *)
let raisers =
  [ "raise"; "raise_notrace"; "failwith"; "invalid_arg"; "exit"; "assert false";
    "int_of_string"; "float_of_string"; "bool_of_string"; "List.hd"; "List.tl";
    "List.nth"; "List.find"; "List.assoc"; "Hashtbl.find"; "Option.get";
    "String.index"; "Sys.getenv" ]

let ambient name =
  List.mem name
    [ "print_string"; "print_endline"; "print_newline"; "print_int"; "print_char";
      "print_float"; "prerr_string"; "prerr_endline"; "prerr_newline"; "read_line";
      "open_in"; "open_in_bin"; "open_out"; "open_out_bin"; "stdin"; "stdout";
      "stderr"; "Printf.printf"; "Printf.eprintf"; "Format.printf";
      "Format.eprintf"; "Sys.argv"; "Sys.getenv"; "Sys.getenv_opt"; "Sys.time";
      "Sys.file_exists"; "Sys.is_directory"; "Sys.readdir"; "Sys.remove";
      "Sys.rename"; "Sys.command"; "Sys.getcwd"; "Sys.chdir"; "Filename.temp_file";
      "Filename.temp_dir"; "In_channel.with_open_bin"; "In_channel.with_open_text";
      "In_channel.open_bin"; "In_channel.open_text"; "In_channel.stdin";
      "Out_channel.with_open_bin"; "Out_channel.with_open_text";
      "Out_channel.open_bin"; "Out_channel.open_text"; "Out_channel.stdout";
      "Out_channel.stderr" ]
  || List.exists (fun m -> String.starts_with ~prefix:(m ^ ".") name)
       [ "Unix"; "UnixLabels"; "Random" ]

(* Value names used below a syntax node, with the line of each use. *)
let uses (visit : Ast_iterator.iterator -> unit) =
  let found = ref [] in
  let expr self (e : expression) =
    let line = e.pexp_loc.Location.loc_start.Lexing.pos_lnum in
    (match e.pexp_desc with
     | Pexp_ident { txt; _ } ->
         (* Printed rather than matched: the shape of Longident.t differs
            between compiler releases. *)
         found := (Format.asprintf "%a" Pprintast.longident txt, line) :: !found
     | Pexp_assert { pexp_desc = Pexp_construct ({ txt = Lident "false"; _ }, None); _ } ->
         found := ("assert false", line) :: !found
     | _ -> ());
    Ast_iterator.default_iterator.expr self e
  in
  visit { Ast_iterator.default_iterator with expr };
  List.rev !found

let bindings (structure : structure) =
  List.concat_map (fun item ->
      match item.pstr_desc with
      | Pstr_value (_, group) ->
          List.filter_map (fun binding ->
              let rec bound pattern =
                match pattern.ppat_desc with
                | Ppat_var { txt; _ } -> Some txt
                | Ppat_constraint (inner, _) -> bound inner
                | _ -> None
              in
              Option.map
                (fun id -> (id, uses (fun it -> it.expr it binding.pvb_expr)))
                (bound binding.pvb_pat))
            group
      | _ -> [])
    structure

(* What each top-level value can raise, itself or through same-module helpers. *)
let can_raise bound =
  let pick keep (id, used) = (id, List.sort_uniq compare (List.filter_map keep used)) in
  let direct =
    List.map (pick (fun (n, _) -> if List.mem n raisers then Some n else None)) bound
  in
  let helpers =
    List.map (fun ((id, _) as binding) ->
        pick (fun (n, _) -> if n <> id && List.mem_assoc n bound then Some n else None)
          binding)
      bound
  in
  let rec settle table =
    let next =
      List.map (fun (id, causes) ->
          let through = List.concat_map (fun h -> List.assoc h table) (List.assoc id helpers) in
          (id, List.sort_uniq compare (causes @ through)))
        table
    in
    if next = table then table else settle next
  in
  settle direct

let doc (attributes : attributes) =
  List.find_map (fun attribute ->
      if attribute.attr_name.txt <> "ocaml.doc" then None
      else
        match attribute.attr_payload with
        | PStr [ { pstr_desc = Pstr_eval ({ pexp_desc = Pexp_constant
              { pconst_desc = Pconst_string (text, _, _); _ }; _ }, _); _ } ] ->
            Some text
        | _ -> Some "")
    attributes

let lint_interface mli =
  let modname = module_name mli and ml = sibling mli in
  let implementation =
    if Sys.file_exists ml then Some (parse_implementation ml) else None
  in
  let causes = match implementation with Some s -> can_raise (bindings s) | None -> [] in
  let values =
    List.concat_map (fun item ->
        match item.psig_desc with
        | Psig_value v ->
            let id = v.pval_name.txt in
            let line = v.pval_loc.Location.loc_start.Lexing.pos_lnum in
            let raises = Option.value ~default:[] (List.assoc_opt id causes) in
            let cause = String.concat ", " raises in
            (match doc v.pval_attributes with
             | None ->
                 [ (mli, line, Printf.sprintf "%s.%s has no documentation%s." modname id
                      (if raises = [] then ""
                       else Printf.sprintf "; it can raise (%s)" cause)) ]
             | Some text
               when raises <> [] && find_sub "raise" (String.lowercase_ascii text) = None ->
                 [ (mli, line, Printf.sprintf
                      "%s.%s can raise (%s) but its documentation does not say so. \
                       Return an option or result, or document it." modname id cause) ]
             | Some _ -> [])
        | Psig_type (_, declarations) ->
            (* A deriver adds public values that are written nowhere, so the
               documentation of the type is the only place to describe them. *)
            List.filter_map (fun (d : type_declaration) ->
                match
                  List.find_opt (fun a -> a.attr_name.txt = "deriving") d.ptype_attributes
                with
                | Some deriving when doc d.ptype_attributes = None ->
                    let derivers =
                      match deriving.attr_payload with
                      | PStr [ { pstr_desc = Pstr_eval (e, _); _ } ] ->
                          Format.asprintf "%a" Pprintast.expression e
                      | _ -> "values"
                    in
                    Some (mli, d.ptype_loc.Location.loc_start.Lexing.pos_lnum,
                          Printf.sprintf
                            "%s.%s derives %s, which adds public values that are written \
                             nowhere. Document the type, or write their signatures out."
                            modname d.ptype_name.txt derivers)
                | _ -> None)
              declarations
        | _ -> [])
      (parse mli)
  in
  let edge structure =
    List.exists (fun item ->
        match item.pstr_desc with
        | Pstr_attribute a -> a.attr_name.txt = "ocai.edge"
        | _ -> false)
      structure
  in
  let outside =
    match implementation with
    | Some s when not (edge s) ->
        uses (fun it -> it.structure it s)
        |> List.fold_left (fun seen (n, line) ->
               if ambient n && not (List.mem_assoc n seen) then (n, line) :: seen else seen)
             []
        |> List.rev_map (fun (n, line) ->
               (ml, line, Printf.sprintf
                  "%s uses %s directly. Take it as an argument, or mark the module \
                   as an edge with %s" modname n
                  (if is_reason ml then "[@ocai.edge];" else "[@@@ocai.edge]")))
    | _ -> []
  in
  values @ outside

let lint_findings dir =
  files is_interface dir
  |> List.concat_map (fun (mli, _) -> lint_interface mli)
  |> List.sort (fun (p, l, _) (q, m, _) -> compare (p, l) (q, m))

let lint dir =
  match lint_findings dir with
  | [] ->
      let n = List.length (interfaces dir) in
      Printf.printf "ocai lint: %d interface%s, no findings\n" n (if n = 1 then "" else "s")
  | findings ->
      List.iter (fun (path, line, text) ->
          Printf.printf "%s:%d: %s\n" (label path) line text) findings;
      exit 1

(* The same summary, placed where agents load it without a call. *)
let begin_mark = "<!-- BEGIN ocai sync: generated by ./ocai sync, do not edit -->"
let end_mark = "<!-- END ocai sync -->"

(* What an agent writes costs more time than what it looks up: a session's
   time is its output tokens, and code is a third of them. This section of
   the generated summary asks for less, in the project's own terms: the
   formatters it can use, a long directory of its own, and a test only where
   the project has tests. It is opt-in. *)
let less_heading = "## Writing less"

let put_marker = "./ocai put <<"

(* How the rule about one call offers put: from the shell, or as a tool of the
   harness, which the pi extension registers. *)
let put_tool_marker = "The `put` tool takes every change of a step"


let writing_less ~put () =
  let sources = files (fun entry -> is_interface entry || is_implementation entry) "." in
  let reason = List.exists (fun (path, _) -> is_reason path) sources in
  let ocaml = List.exists (fun (path, _) -> not (is_reason path)) sources in
  let formatters =
    (if reason then [ "`refmt --in-place FILES` for Reason" ] else [])
    @ if ocaml && Sys.file_exists ".ocamlformat" then [ "`ocamlformat --inplace FILES` for OCaml" ] else []
  in
  (* A project that has no test is not asked to write one: a Dune file with
     a test stanza or the runtest alias, or a cram test. And the rule gives
     way to a task that names the file its tests go into. *)
  let tests =
    files (fun entry -> entry = "dune" || Filename.check_suffix entry ".t") "."
    |> List.exists (fun (path, _) ->
           Filename.check_suffix path ".t"
           ||
           let text = In_channel.with_open_bin path In_channel.input_all in
           find_sub "(test" text <> None || find_sub "runtest" text <> None)
  in
  (* The longest directory that holds sources, as the example of a path
     worth naming once. *)
  let longest =
    List.fold_left (fun longest (path, _) ->
        let dir = label (Filename.dirname path) in
        if String.length dir > String.length longest then dir else longest)
      "" sources
  in
  let rules =
    [ Printf.sprintf
        "**Dense code.** Open the modules you call instead of qualifying each name. \
         Prefer `>>=`, `function`%s, or-patterns, punning and pipelines to nested \
         calls. Use plain one-word names such as `request` and `user`; abbreviations \
         save nothing. In implementations and tests, write a comment only for a \
         reason the code cannot show. Keep the documentation comments of an \
         interface the task gives, word for word."
        (if reason then " (in Reason `fun | A => … | B => …`)" else "") ]
    @ (let trap = if reason then " In Reason keep the space in `{ |`, since `{|` begins a string." else "" in
       match formatters with
       | [] -> []
       | _ ->
           let own = " One with another layout keeps it: there, write your change in the layout around it." in
           [ "**No layout.** Write a source file that is new, or in the formatter's layout, with as \
              few line breaks and as little indentation as the syntax allows. "
             ^ (match put with
                | `Tool -> "The `put` tool formats it."
                | `Shell -> "`./ocai put` formats it."
                | `No -> "Unless the harness formats it, do so once at the end: " ^ String.concat ", " formatters ^ ".")
             ^ own ^ trap ])
    @ (if put <> `No then
         let dir = if String.length longest < 16 then "some/long/directory" else longest in
         let shell = put = `Shell in
         [ String.concat "\n"
             ([ (if shell then
                   "**One call for your changes.** `./ocai put` takes every change of a step on \
                    standard input. It writes them, formats and builds what changed, and prints \
                    the first error. Use it in place of `write` and `edit` calls and of the build \
                    after them:"
                 else
                   "**One call for your changes.** " ^ put_tool_marker
                   ^ " as one text. It writes them, formats and builds what changed, and returns \
                      the first error. Use it in place of `write` and `edit` calls and of the build \
                      after them:");
                "";
                "   ```" ]
             @ (if shell then [ "   " ^ put_marker ^ "'EOF'" ] else [])
             @ [
               "   a=" ^ dir;
               "   == $a/new_file.ml";
               "   the whole text of a new file";
               "   == $a/old_file.ml @ name";
               "   the new text of the definition of name";
               "   == $a/dune @ name";
               "   the new text of the stanza with (name name)";
               "   == $a/old_file.ml +";
               "   text to add at the end";
               "   == $a/old_file.ml ~";
               "   text to find";
               "   ==>";
               "   its replacement" ]
             @ (if shell then [ "   EOF" ] else [])
             @ [ "   ```";
                 "";
                 (if shell then
                    "   Keep the quotes of `'EOF'`: without them the shell reads the `$` and the \
                     backquotes of your code. Name a directory in the text, as above, and not in the \
                     shell before it. Look at several files in one shell call, not one `read` call each."
                  else "   Look at several files in one shell call, not one `read` call each.") ]) ]
       else
         [ "**Few calls.** Create a file with one `write` call. Put all changes to an \
            existing file in one `edit` call, and make each text to find the shortest \
            line that is unique. Look at several files in one shell call, not one `read` \
            call each." ])
    @ (if String.length longest < 16 then []
       else
         [ Printf.sprintf
             "**Short paths.** Begin a shell command by naming each long directory \
              once, as in `a=%s`, and write `$a` after that." longest ])
    @ (if not tests then []
       else
         (* The rule comes first and its one exception last. In the one run in
            which the exception came first, five attempts of twelve ran a test
            of their own and removed it. *)
         [ "**One test.** Write one test executable of your own, no more and no fewer, \
            and leave it in the tree: a test that is run and then removed is not one. \
            Give it one observation for each behaviour the task lists. Let it print what it \
            observes, one line each, and declare it with `(test (name NAME) ...)` beside \
            an empty `NAME.expected` file. Run `dune test DIR` once, then `dune promote` \
            records the output; read it and check each line against the task. Do not \
            write assertions. The one exception: where the task itself names the file \
            that its tests go into, write them in that file, in the form it has, and \
            nothing else of this rule holds." ])
  in
  String.concat "\n"
    ([ less_heading; "";
       "Output tokens are the cost of a task: every token you write, in files and in \
        commands, takes time."; "" ]
    @ List.mapi (fun i rule -> Printf.sprintf "%d. %s" (i + 1) rule) rules)

(* [less] is [Some true] to add the section on writing less, [Some false] to
   leave it out, and [None] to keep what the file has. [put] is the same for
   how that section has changes made: with ./ocai put from the shell, with the
   tool [put], or with neither. *)
let sync ~check ?less ?put file =
  let status =
    match List.length (lint_findings ".") with
    | 0 -> "`./ocai lint` is clean: every public value is documented, including how it can fail."
    | n ->
        Printf.sprintf
          "`./ocai lint` reports %d finding%s: where an interface is silent, check the \
           implementation." n (if n = 1 then "" else "s")
  in
  let large, summary = brief_text "." in
  let lead =
    if large then
      "Directory totals, the libraries in use and interface symbols from `./ocai \
       brief`. The tree is too large to print in full. Before changing code, run \
       `./ocai brief DIR` on the directory you will work in. For a module you call \
       but will not change, run `./ocai show Module DIR`: it prints the interface, \
       or the signature the compiler inferred at the last build when there is no \
       interface file. The same works for an installed library with `./ocai show \
       Module \"$(ocamlfind query LIBRARY)\"`. Where an interface does not say \
       how a value behaves, `./ocai source name,other DIR` prints the definitions \
       themselves, also from an installed library's directory. "
    else
      "Current sources, build files and interfaces from `./ocai brief`. Work from \
       these interfaces and run `./ocai show Module.symbol` for a declaration that \
       is not shown. `./ocai source name DIR` prints a definition. "
  in
  let current =
    if Sys.file_exists file then In_channel.with_open_bin file In_channel.input_all else ""
  in
  (* What the block holds is read in the block, not in the rest of the file:
     an example that someone wrote there by hand is not the rule. *)
  let generated =
    match (find_sub begin_mark current, find_sub end_mark current) with
    | Some start, Some stop when start < stop -> String.sub current start (stop - start)
    | _ -> ""
  in
  let had_less = find_sub ("\n" ^ less_heading ^ "\n") generated <> None in
  let put =
    match put with
    | Some put -> put
    | None ->
        if had_less && find_sub put_marker generated <> None then `Shell
        else if had_less && find_sub put_tool_marker generated <> None then `Tool
        else `No
  in
  let less = match less with Some less -> less | None -> had_less || put <> `No in
  let block =
    String.concat "\n"
      ([ begin_mark; "## Project summary"; ""; lead ^ status; ""; "````text"; summary ^ "````" ]
      @ (if less then [ ""; writing_less ~put () ] else [])
      @ [ end_mark; "" ])
  in
  let updated =
    match (find_sub begin_mark current, find_sub end_mark current) with
    | Some start, Some stop when start < stop ->
        let rest = stop + String.length end_mark in
        let rest =
          if rest < String.length current && current.[rest] = '\n' then rest + 1 else rest
        in
        String.sub current 0 start ^ block
        ^ String.sub current rest (String.length current - rest)
    | _ when current = "" -> block
    | _ -> current ^ (if String.ends_with ~suffix:"\n" current then "\n" else "\n\n") ^ block
  in
  if updated = current then ()
  else if check then
    fail "%s %s; run ./ocai sync" file
      (if find_sub begin_mark current = None then "has no generated summary"
       else "is out of date")
  else Out_channel.with_open_bin file (fun out -> output_string out updated)

(* A module without an interface file still has the interface the compiler
   inferred. The compiled interfaces of [name] for [dir]: in Dune's build
   directory when [dir] is inside the workspace, and in [dir] itself for an
   installed library. The builds of one library for several modes count once. *)
let compiled dir name =
  let wanted file =
    Filename.check_suffix file ".cmi"
    &&
    let base = Filename.chop_suffix file ".cmi" in
    String.capitalize_ascii base = name || String.ends_with ~suffix:("__" ^ name) base
  in
  let rec walk ~hidden dir acc =
    match Sys.readdir dir with
    | exception Sys_error _ -> acc
    | entries ->
        Array.fold_left (fun acc entry ->
            let path = Filename.concat dir entry in
            match Unix.lstat path with
            | { Unix.st_kind = Unix.S_DIR; _ } ->
                if (not hidden)
                   && (String.starts_with ~prefix:"." entry
                       || List.mem entry [ "_build"; "_opam"; "node_modules" ])
                then acc
                else walk ~hidden path acc
            | { Unix.st_kind = Unix.S_REG; _ } when wanted entry -> path :: acc
            | _ -> acc
            | exception Unix.Unix_error _ -> acc)
          acc entries
  in
  let built = Filename.concat "_build/default" dir in
  let found =
    (if Filename.is_relative dir && Sys.file_exists built then walk ~hidden:true built [] else [])
    @ walk ~hidden:false dir []
  in
  let library path =
    let mode = Filename.dirname path in
    let objects = Filename.dirname mode in
    if List.mem (Filename.basename mode) [ "byte"; "native"; "melange" ]
       && String.ends_with ~suffix:"objs" (Filename.basename objects)
    then objects
    else path
  in
  List.fold_left (fun kept path ->
      if List.exists (fun other -> library other = library path) kept then kept
      else path :: kept)
    [] (List.sort compare found)
  |> List.rev

type selected =
  | Written of string * signature  (* an interface file *)
  | Inferred of string * string * Types.signature
      (* a compiled interface, and why it is shown instead of a written one *)

(* A query that names nothing. The other queries of a batch are still
   answered. *)
exception Unknown of string

let unknown fmt = Printf.ksprintf (fun message -> raise (Unknown message)) fmt

(* Names to offer for one that does not exist: those that contain it or that
   it contains, and otherwise those within one edit of it, or two for a name
   of five characters or more. At most twelve, in the order they are declared.
   A name of one or two characters gets none. *)
let close id candidates =
  let lower = String.lowercase_ascii in
  let wanted = lower id in
  let distance a b =
    let m = String.length a and n = String.length b in
    let row = Array.init (n + 1) Fun.id in
    for i = 1 to m do
      let diagonal = ref row.(0) in
      row.(0) <- i;
      for j = 1 to n do
        let above = row.(j) in
        row.(j) <-
          min (min (above + 1) (row.(j - 1) + 1))
            (!diagonal + if a.[i - 1] = b.[j - 1] then 0 else 1);
        diagonal := above
      done
    done;
    row.(n)
  in
  let distinct =
    List.fold_left (fun kept n -> if List.mem n kept then kept else n :: kept) [] candidates
    |> List.rev
  in
  let length = String.length wanted in
  let containing =
    List.filter (fun n ->
        let n = lower n in
        find_sub wanted n <> None || (String.length n >= 4 && find_sub n wanted <> None))
      distinct
  in
  let near =
    if length < 3 then []
    else if containing <> [] then containing
    else List.filter (fun n -> distance wanted (lower n) <= if length < 5 then 1 else 2) distinct
  in
  List.filteri (fun i _ -> i < 12) near

(* The declarations of [id]. Of a recursive group of types only the members
   asked for are kept, so one name of a long group does not print all of it.
   refmt puts the comment of a group's first member outside that member's own
   location, at the start of the item. *)
let members path id (signature : signature) =
  List.filter_map (fun item ->
      if not (List.exists (fun (_, n) -> n = id) (names item)) then None
      else
        match item.psig_desc with
        | Psig_type (flag, (head :: _ :: _ as group)) -> (
            match List.filter (fun (d : type_declaration) -> d.ptype_name.txt = id) group with
            | [] -> Some item
            | first :: _ as mine ->
                let last = List.nth mine (List.length mine - 1) in
                let start =
                  if is_reason path && first == head then item.psig_loc.Location.loc_start
                  else first.ptype_loc.Location.loc_start
                in
                Some
                  { psig_desc = Psig_type (flag, mine);
                    psig_loc =
                      { first.ptype_loc with
                        Location.loc_start = start;
                        loc_end = last.ptype_loc.Location.loc_end } })
        | _ -> Some item)
    signature

let select dir files query =
  let name, symbol =
    match String.split_on_char '.' query with
    | [ name ] when name <> "" -> (name, None)
    | [ name; id ] when name <> "" && id <> "" -> (name, Some id)
    | _ -> fail "expected MODULE[.symbol], got %S" query
  in
  let name = String.capitalize_ascii name in
  let inferred path =
    match Cmi_format.read_cmi path with
    | cmi -> Some cmi.Cmi_format.cmi_sign
    | exception Cmi_format.Error _ -> None
  in
  let id_of item = Ident.name (Types.signature_item_id item) in
  let missing candidates =
    match close (Option.value ~default:"" symbol) candidates with
    | [] -> unknown "unknown symbol: %s" query
    | near ->
        unknown "unknown symbol: %s. Close names in %s: %s" query name
          (String.concat ", " near)
  in
  match List.filter (fun (m, _) -> m = name) files with
  | [ (_, path) ] -> (
      let all = parse path in
      match symbol with
      | None -> (query, Written (path, all))
      | Some id -> (
          match members path id all with
          | _ :: _ as items -> (query, Written (path, items))
          | [] -> (
              (* Not written here. An include or a preprocessor may still add
                 it, and then the compiled interface has it. *)
              let written = List.concat_map (fun item -> List.map snd (names item)) all in
              match Option.bind (match compiled dir name with [ cmi ] -> Some cmi | _ -> None)
                      (fun cmi -> Option.map (fun sign -> (cmi, sign)) (inferred cmi))
              with
              | None -> missing written
              | Some (cmi, sign) -> (
                  match List.filter (fun item -> id_of item = id) sign with
                  | [] -> missing (written @ List.map id_of sign)
                  | items ->
                      ( query,
                        Inferred
                          ( cmi,
                            Printf.sprintf
                              "not written in %s, where an include or a preprocessor adds it" path,
                            items ) )))))
  | _ :: _ as paths ->
      unknown "ambiguous module %s: %s" name (String.concat ", " (List.map snd paths))
  | [] -> (
      match compiled dir name with
      | [ path ] -> (
          match inferred path with
          | None -> unknown "%s cannot be read by this compiler; rebuild the project" path
          | Some all -> (
              match symbol with
              | None -> (query, Inferred (path, "no interface file", all))
              | Some id -> (
                  match List.filter (fun item -> id_of item = id) all with
                  | [] -> missing (List.map id_of all)
                  | items -> (query, Inferred (path, "no interface file", items)))))
      | [] ->
          unknown
            "unknown module: %s. A module without an interface file is shown from \
             its last build, so build the project first." name
      | paths -> unknown "ambiguous module %s: %s" name (String.concat ", " paths))

(* Declarations are shown as written, with their documentation comments.
   refmt's item locations cover the comment. OCaml's do not: the parser
   attaches a documentation comment as an attribute with a location of its
   own, so an OCaml item is widened to every attribute under it. A comment
   that belongs to two neighbours is printed once. *)
let written path (signature : signature) =
  let lines =
    In_channel.with_open_bin path In_channel.input_all
    |> String.split_on_char '\n' |> Array.of_list
  in
  let range item =
    let first = ref item.psig_loc.Location.loc_start.Lexing.pos_lnum in
    let last = ref item.psig_loc.Location.loc_end.Lexing.pos_lnum in
    if not (is_reason path) then (
      let widen _ (attribute : attribute) =
        let loc = attribute.attr_loc in
        if (not loc.Location.loc_ghost) && loc.loc_start.pos_lnum > 0 then (
          first := min !first loc.loc_start.pos_lnum;
          last := max !last loc.loc_end.pos_lnum)
      in
      let iterator = { Ast_iterator.default_iterator with attribute = widen } in
      iterator.signature_item iterator item);
    (max 1 !first, min (Array.length lines) !last)
  in
  List.fold_left (fun merged item ->
      match (range item, merged) with
      | (first, last), _ when last < first -> merged
      | (first, last), (start, stop) :: rest when first <= stop ->
          (min start first, max stop last) :: rest
      | next, _ -> next :: merged)
    [] signature
  |> List.rev
  |> List.concat_map (fun (first, last) ->
         Array.to_list (Array.sub lines (first - 1) (last - first + 1)))
  |> String.concat "\n"

let show queries dir =
  let files = interfaces dir in
  let requests = String.split_on_char ',' queries in
  let batch = List.length requests > 1 in
  (* Resolve everything before printing. A query that names nothing is
     reported first, so output that is cut short cannot look complete, and the
     exit status is 1. The other queries are still answered: one wrong name in
     a batch should not cost the whole batch. *)
  let resolved =
    List.map (fun query ->
        match select dir files query with
        | answer -> Ok answer
        | exception Unknown message -> Error message)
      requests
  in
  let errors = List.filter_map (function Error m -> Some m | Ok _ -> None) resolved in
  List.iter (fun message -> Printf.eprintf "ocai: %s\n%!" message) errors;
  List.iter (function
      | Error _ -> ()
      | Ok (query, Written (path, signature)) ->
          if batch then
            Printf.printf (if is_reason path then "/* %s: %s */\n" else "(* %s: %s *)\n") query path;
          print_endline (written path signature)
      | Ok (query, Inferred (path, why, items)) ->
          (* Always say where this came from: it has no documentation and is
             only as current as the build. *)
          Format.printf "(* %s: %s. Inferred by the compiler, %s *)@." query why path;
          Format.printf "%a@." (Printtyp.printed_signature path) items)
    resolved;
  if errors <> [] then exit 1

(* The definition of a name, as written: what show is for an interface, this
   is for an implementation. Where an interface is silent about an edge, the
   next step is a search for the definition and a read around it. This prints
   the bindings of each name from the implementations under DIR, which can be
   the directory of an installed library. A file that does not parse is
   skipped: a library may ship sources that another tool rewrites first. *)
let source queries dir =
  let wanted =
    List.map (fun query ->
        match String.split_on_char '.' query with
        | [ name ] when name <> "" -> (query, None, name)
        | [ modname; name ] when modname <> "" && name <> "" ->
            (query, Some (String.capitalize_ascii modname), name)
        | _ -> fail "expected [MODULE.]name, got %S" query)
      (String.split_on_char ',' queries)
  in
  let tree path =
    if is_reason path then Result.to_option (reason_tree Pparse.Structure path)
    else
      In_channel.with_open_text path (fun channel ->
          let lexbuf = Lexing.from_channel channel in
          Location.init lexbuf path;
          try Some (Parse.implementation lexbuf)
          with Syntaxerr.Error _ | Lexer.Error _ | Parsing.Parse_error -> None)
  in
  let lines_of (loc : Location.t) = (loc.loc_start.Lexing.pos_lnum, loc.loc_end.Lexing.pos_lnum) in
  (* Every binding of a structure, with the lines it is written on. Modules
     are entered, so a name bound in several of them is found in each. *)
  let rec bound (items : structure) found =
    List.fold_left (fun found (item : structure_item) ->
        match item.pstr_desc with
        | Pstr_value (_, bindings) ->
            List.fold_left (fun found (binding : value_binding) ->
                let lines = lines_of (if List.length bindings = 1 then item.pstr_loc else binding.pvb_loc) in
                match binding.pvb_pat.ppat_desc with
                | Ppat_var name -> (name.txt, lines) :: found
                | Ppat_constraint ({ ppat_desc = Ppat_var name; _ }, _) -> (name.txt, lines) :: found
                | _ -> found)
              found bindings
        | Pstr_primitive value -> (value.pval_name.txt, lines_of item.pstr_loc) :: found
        | Pstr_module { pmb_expr; _ } -> inside pmb_expr found
        | Pstr_recmodule modules ->
            List.fold_left (fun found (m : module_binding) -> inside m.pmb_expr found) found modules
        | _ -> found)
      found items
  and inside (expr : module_expr) found =
    match expr.pmod_desc with
    | Pmod_structure items -> bound items found
    | Pmod_constraint (expr, _) -> inside expr found
    | Pmod_functor (_, expr) -> inside expr found
    | _ -> found
  in
  let search dir wanted =
    List.concat_map (fun (path, _) ->
        let modname = module_name path in
        let mine =
          List.filter (fun (_, m, _) -> match m with None -> true | Some m -> m = modname) wanted
        in
        if mine = [] then []
        else
          let text = In_channel.with_open_bin path In_channel.input_all in
          (* Parsing costs more than reading, and Reason needs a process. *)
          if not (List.exists (fun (_, _, name) -> find_sub name text <> None) mine) then []
          else
            match tree path with
            | None -> []
            | Some items ->
                let lines = Array.of_list (String.split_on_char '\n' text) in
                List.filter_map (fun (name, (first, last)) ->
                    if first < 1 || last > Array.length lines || last < first then None
                    else
                      List.find_map (fun (query, _, wanted) ->
                          if wanted = name then
                            Some
                              ( query,
                                path,
                                first,
                                String.concat "\n"
                                  (Array.to_list (Array.sub lines (first - 1) (last - first + 1))) )
                          else None)
                        mine)
                  (List.rev (bound items [])))
      (files is_implementation dir)
  in
  let lacking found wanted =
    List.filter (fun (query, _, _) -> not (List.exists (fun (q, _, _, _) -> q = query) found)) wanted
  in
  let definitions = search dir wanted in
  (* An installed library often comes as several directories, such as dream
     and dream-pure, and an agent that guesses the wrong one gets nothing. A
     name not found under an installed DIR is looked up in the directories
     next to it whose names begin alike. *)
  let nearby =
    match lacking definitions wanted with
    | [] -> []
    | absent when not (Filename.is_relative dir) ->
        let dir =
          let n = String.length dir in
          if n > 1 && dir.[n - 1] = '/' then String.sub dir 0 (n - 1) else dir
        in
        let family name =
          let stop =
            List.fold_left (fun stop c ->
                match String.index_opt name c with Some i when i < stop -> i | _ -> stop)
              (String.length name) [ '-'; '.' ]
          in
          String.sub name 0 stop
        in
        let base = Filename.basename dir and parent = Filename.dirname dir in
        Array.to_list (Sys.readdir parent)
        |> List.filter (fun entry ->
               entry <> base && family entry = family base
               && Sys.is_directory (Filename.concat parent entry))
        |> List.sort compare
        |> List.concat_map (fun entry -> search (Filename.concat parent entry) absent)
    | _ -> []
  in
  let missing = lacking (definitions @ nearby) wanted in
  (* As with show: what was not found is said first, and the rest is answered. *)
  List.iter (fun (query, _, _) ->
      Printf.eprintf "ocai: no definition of %s under %s%s\n%!" query (label dir)
        (if Filename.is_relative dir then "" else " or the libraries next to it"))
    missing;
  List.iter (fun (query, _, _) ->
      let mine =
        match List.filter (fun (q, _, _, _) -> q = query) definitions with
        | [] ->
            let found = List.filter (fun (q, _, _, _) -> q = query) nearby in
            if found <> [] then
              Printf.printf "(* %s is not defined under %s. In a library next to it: *)\n" query
                (label dir);
            found
        | found -> found
      in
      List.iteri (fun i (_, path, line, text) ->
          if i < 6 then Printf.printf "(* %s: %s:%d *)\n%s\n" query (label path) line text)
        mine;
      match List.filteri (fun i _ -> i >= 6) mine with
      | [] -> ()
      | more ->
          (* A name every module binds, such as a component's make, would fill
             pages: the places are named up to eight, the rest counted. *)
          let places =
            List.filteri (fun i _ -> i < 8) more
            |> List.map (fun (_, path, line, _) -> Printf.sprintf "%s:%d" (label path) line)
          in
          Printf.printf "(* %s: %d more at %s%s *)\n" query (List.length more)
            (String.concat ", " places)
            (if List.length more > 8 then ", ... Give Module.name or a narrower directory." else ""))
    wanted;
  if missing <> [] then exit 1

(* A Dune file as a tree, to find a stanza by its (name ...) field. Comments
   and strings are passed over, so a name inside one is not a field. *)
type sexp = Sexp_atom of string | Sexp_list of sexp list

(* The top-level expressions of a Dune file, each with where it begins and ends. *)
let dune_stanzas text =
  let n = String.length text in
  let rec skip i =
    if i >= n then n
    else
      match text.[i] with
      | ' ' | '\t' | '\n' | '\r' | '\012' -> skip (i + 1)
      | ';' -> skip (try String.index_from text i '\n' with Not_found -> n)
      | _ -> i
  in
  let atom i =
    if text.[i] = '"' then
      if i + 2 < n && text.[i + 1] = '\\' && (text.[i + 2] = '|' || text.[i + 2] = '>') then
        (* A string that runs to the end of its line. *)
        try String.index_from text i '\n' with Not_found -> n
      else
        let rec closing k =
          if k >= n then n else if text.[k] = '\\' then closing (k + 2) else if text.[k] = '"' then k + 1 else closing (k + 1)
        in
        closing (i + 1)
    else
      let rec stop k =
        if k >= n then n
        else match text.[k] with ' ' | '\t' | '\n' | '\r' | '\012' | '(' | ')' | ';' | '"' -> k | _ -> stop (k + 1)
      in
      stop i
  in
  let rec expression i =
    if text.[i] = '(' then
      let rec items k found =
        let k = skip k in
        if k >= n then (n, Sexp_list (List.rev found))
        else if text.[k] = ')' then (k + 1, Sexp_list (List.rev found))
        else
          let stop, item = expression k in
          items stop (item :: found)
      in
      items (i + 1) []
    else
      let stop = min n (max (atom i) (i + 1)) in
      (stop, Sexp_atom (String.sub text i (stop - i)))
  in
  let rec top i found =
    let i = skip i in
    if i >= n then List.rev found
    else
      let stop, item = expression i in
      top stop ((i, stop, item) :: found)
  in
  top 0 []

(* The names a stanza gives itself: its own (name NAME) fields. *)
let stanza_names = function
  | Sexp_list (_ :: fields) ->
      List.filter_map (function
          | Sexp_list [ Sexp_atom "name"; Sexp_atom value ] ->
              let n = String.length value in
              Some (if n >= 2 && value.[0] = '"' && value.[n - 1] = '"' then String.sub value 1 (n - 2) else value)
          | _ -> None)
        fields
  | _ -> []

let is_dune path = List.mem (Filename.basename path) [ "dune"; "dune-project"; "dune-workspace" ]

(* The exit code of a program and what it wrote to standard output. *)
let captured ?stdin command arguments =
  let out = Filename.temp_file "ocai" ".out" in
  let code = Sys.command (Filename.quote_command command ?stdin ~stdout:out ~stderr:Filename.null arguments) in
  let output = In_channel.with_open_bin out In_channel.input_all in
  (try Sys.remove out with Sys_error _ -> ());
  (code, output)

(* Whether a text is as the formatter writes it. [`No_formatter] where there is
   none to ask, and [`Unreadable] where it cannot read the text. *)
let layout path text =
  let copy = Filename.temp_file "ocai" (Filename.extension path) in
  Out_channel.with_open_bin copy (fun out -> output_string out text);
  let code, printed =
    if is_reason path then captured "refmt" [ copy ]
    else captured ~stdin:copy "ocamlformat" [ "--name"; path; "-" ]
  in
  (try Sys.remove copy with Sys_error _ -> ());
  match code with
  | 0 -> if String.trim printed = String.trim text then `Formatted else `Own
  | 127 -> `No_formatter
  | _ -> `Unreadable

(* Whether a changed source is to be formatted: it is new, or it was as the
   formatter writes it. That is asked of the last commit and not of the text
   before the change, since a step can take several changes, and a new file
   can be unreadable after the first. Outside a repository [before] has to do:
   the text before the change, if there was one. *)
let formats ~before path =
  match captured "git" [ "show"; "HEAD:./" ^ path ] with
  | 0, committed -> ( match layout path committed with `Formatted | `No_formatter -> true | `Own | `Unreadable -> false)
  | _ -> (
      fst (captured "git" [ "rev-parse"; "--quiet"; "--verify"; "HEAD" ]) = 0
      || match before path with None -> true | Some text -> layout path text <> `Own)

(* What put does once the files are written: layout, then a build. [text]
   gives what was written to a path, and [before] what was there before the
   change, if anything was. *)
let after_writing ~format ~build ~text ~before changed =
  let read path = In_channel.with_open_bin path In_channel.input_all in
  (* Layout is the formatter's work, so that it need not be written. But a
     file with a layout of its own keeps it: formatted, it would bury the
     change among lines that nobody meant to touch. *)
  let run command arguments =
    let log = Filename.temp_file "ocai" ".log" in
    let code = Sys.command (Filename.quote_command command ~stdout:log ~stderr:log arguments) in
    let output = read log in
    (try Sys.remove log with Sys_error _ -> ());
    (code, output)
  in
  let first_lines n output =
    String.split_on_char '\n' output |> List.filter (( <> ) "") |> List.filteri (fun i _ -> i < n) |> String.concat "\n"
  in
  if format then (
    let sources =
      List.filter (fun p -> is_reason p || ((is_interface p || is_implementation p) && Sys.file_exists ".ocamlformat")) changed
    in
    let sources, own = List.partition (formats ~before) sources in
    let reason, ocaml = List.partition is_reason sources in
    let formatter command arguments files =
      if files <> [] then
        match run command (arguments @ files) with
        | 0, _ -> Printf.printf "formatted with %s: %d\n" command (List.length files)
        | 127, _ -> Printf.printf "%s is not on PATH: %d not formatted\n" command (List.length files)
        | _ ->
            (* A formatter stops at the first file it cannot read and leaves
               those after it as they were. So each file is formatted on its
               own, and only those that fail are reported. *)
            let failed =
              List.filter_map (fun file ->
                  match run command (arguments @ [ file ]) with 0, _ -> None | _, said -> Some (file, said))
                files
            in
            let formatted = List.length files - List.length failed in
            if formatted > 0 then Printf.printf "formatted with %s: %d\n" command formatted;
            (* Each file that fails, with what the formatter said of it. *)
            List.iter (fun (_, said) -> Printf.printf "%s could not format:\n%s\n" command (first_lines 6 said)) failed;
            let failed = List.map fst failed in
            (* A brace and a bar after a closing parenthesis or a name open a
               block and its first case: a string cannot stand there. *)
            let trap text =
              let rec from i =
                match find_from text i "{|" with
                | None -> false
                | Some at ->
                    let rec before k = if k >= 0 && (text.[k] = ' ' || text.[k] = '\n' || text.[k] = '\t') then before (k - 1) else k in
                    let k = before (at - 1) in
                    (k >= 0
                     && (text.[k] = ')' || text.[k] = '_' || (text.[k] >= 'a' && text.[k] <= 'z')
                         || (text.[k] >= 'A' && text.[k] <= 'Z') || (text.[k] >= '0' && text.[k] <= '9')))
                    || from (at + 2)
              in
              from 0
            in
            if command = "refmt" && List.exists (fun path -> trap (text path)) failed then
              print_endline "In Reason {| begins a string: write { | with a space."
    in
    formatter "refmt" [ "--in-place" ] reason;
    formatter "ocamlformat" [ "--inplace" ] ocaml;
    if own <> [] then Printf.printf "left in their own layout: %s\n" (String.concat " " own));
  if build then
    (* Only what Dune builds: a note or a recorded output needs no build. *)
    let dirs =
      List.filter (fun p -> is_interface p || is_implementation p || is_dune p) changed
      |> List.map Filename.dirname |> List.sort_uniq compare
    in
    if dirs <> [] then
      match run "dune" ("build" :: dirs) with
      | 0, _ -> Printf.printf "built: %s\n" (String.concat " " dirs)
      | _, output ->
          Printf.printf "dune build %s failed:\n%s\n" (String.concat " " dirs) (first_lines 30 output);
          exit 1

(* The same for files that something else has just written, such as a tool of
   the harness: put --after PATH... *)
let put_after ~format ~build paths =
  (* A link may lead out of this directory, which the spelling of a path does
     not show. So the place a path leads to is looked at too. *)
  let root = Unix.realpath "." in
  let inside = if String.ends_with ~suffix:"/" root then root else root ^ "/" in
  let changed =
    List.map (fun raw ->
        if not (Filename.is_relative raw) then fail "put --after: give %s relative to this directory" raw;
        let parts = List.filter (fun part -> part <> "" && part <> ".") (String.split_on_char '/' raw) in
        if parts = [] || List.mem ".." parts then fail "put --after: %s is not a file in this directory" raw;
        let path = String.concat "/" parts in
        if not (Sys.file_exists path) || Sys.is_directory path then fail "put --after: %s is not a file" path;
        if not (String.starts_with ~prefix:inside (Unix.realpath path)) then
          fail "put --after: %s leads out of this directory" path;
        path)
      paths
    |> List.sort_uniq compare
  in
  after_writing ~format ~build ~before:(fun _ -> None) ~text:(fun path -> In_channel.with_open_bin path In_channel.input_all) changed

(* One call for all the changes of a step. About 30% of what an agent writes
   is the packaging of its tool calls: the path of every call, the JSON around
   it, the text an edit has to find. `put` reads every change of a step from
   standard input, with a path named once and a definition addressed by its
   name, then formats and builds what changed and prints the first error.

     a=some/long/directory
     == $a/new.ml               the whole text of a file
     == $a/old.ml @ name        the new text of the definition of name
     == $a/dune @ name          the new text of the stanza with (name name)
     == $a/old.ml +             text to add at the end
     == $a/notes.md ~           text to find, a line ==>, and its replacement

   Nothing is written unless every section applies. Paths stay inside the
   current directory, as far as their spelling tells: a link is followed. *)
let put ~format ~build () =
  (* Line breaks are written as they are in Unix. *)
  let lines =
    List.map (fun line -> if String.ends_with ~suffix:"\r" line then String.sub line 0 (String.length line - 1) else line)
      (String.split_on_char '\n' (In_channel.input_all stdin))
  in
  let trim = String.trim in
  let is_name c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c = '_' in
  (* Names for long directories, defined once before the first section. *)
  let variables, rest =
    let rec take variables = function
      | line :: rest when not (String.starts_with ~prefix:"== " line) -> (
          if trim line = "" then take variables rest
          else
            match String.index_opt line '=' with
            | Some at when at > 0 && String.for_all is_name (trim (String.sub line 0 at)) ->
                let value = trim (String.sub line (at + 1) (String.length line - at - 1)) in
                let n = String.length value in
                let value =
                  if n >= 2 && (value.[0] = '\'' || value.[0] = '"') && value.[n - 1] = value.[0] then String.sub value 1 (n - 2)
                  else value
                in
                take ((trim (String.sub line 0 at), value) :: variables) rest
            | _ -> fail "put: expected NAME=DIRECTORY or a section that begins with \"== \", got %S" line)
      | rest -> (variables, rest)
    in
    take [] lines
  in
  (* The path of a section: names replaced, inside this directory, and in one
     spelling, so that two sections that name one file change one file. *)
  let place raw =
    let n = String.length raw and out = Buffer.create 64 in
    let rec expand i =
      if i >= n then Ok ()
      else if raw.[i] = '$' then
        let braces = i + 1 < n && raw.[i + 1] = '{' in
        let start = if braces then i + 2 else i + 1 in
        let rec stop k = if k < n && is_name raw.[k] then stop (k + 1) else k in
        let e = stop start in
        let name = String.sub raw start (e - start) in
        if braces && not (e < n && raw.[e] = '}') then Error (Printf.sprintf "%s: ${ without }" raw)
        else
          match List.assoc_opt name variables with
          | Some value ->
              Buffer.add_string out value;
              expand (if braces then e + 1 else e)
          | None -> Error (Printf.sprintf "%s: no line %s=DIRECTORY comes before the first section" raw (if name = "" then "NAME" else name))
      else (
        Buffer.add_char out raw.[i];
        expand (i + 1))
    in
    match expand 0 with
    | Error _ as error -> error
    | Ok () -> (
        let path = Buffer.contents out in
        if path = "" then Error "a section needs a path"
        else if path.[0] = '/' then Error (path ^ " is outside this directory: write a relative path")
        else if String.exists (fun c -> Char.code c < 32) path then Error (Printf.sprintf "%S is not a path" path)
        else
          let rec fold kept = function
            | [] -> Ok (List.rev kept)
            | ("" | ".") :: rest -> fold kept rest
            | ".." :: rest -> ( match kept with [] -> Error (path ^ " is outside this directory") | _ :: kept -> fold kept rest)
            | part :: rest -> fold (part :: kept) rest
          in
          match fold [] (String.split_on_char '/' path) with
          | Error _ as error -> error
          | Ok [] -> Error (path ^ " is this directory, not a file")
          | Ok parts when List.mem ".git" parts -> Error (path ^ " is inside .git")
          | Ok parts ->
              let clean = String.concat "/" parts in
              (* A bare word is more likely a line of a body that begins with
                 "== " than a file to create. *)
              if (not (String.contains path '/')) && (not (String.contains path '.')) && (not (Sys.file_exists clean))
                 && not (List.mem clean [ "dune"; "dune-project"; "dune-workspace" ])
              then
                Error
                  (Printf.sprintf "== %s: there is no file %s. Write ./%s to create it. A line of a text cannot begin with \"== \"" path path path)
              else Ok clean)
  in
  (* Sections: a header line and the text up to the next header. *)
  let sections =
    let close header body found =
      match header with
      | None -> found
      | Some header ->
          let rec strip = function "" :: rest -> strip rest | rest -> rest in
          let body = List.rev (strip body) in
          (header, body) :: found
    in
    let rec split header body found = function
      | [] -> List.rev (close header body found)
      | line :: rest when String.starts_with ~prefix:"== " line ->
          split (Some (String.sub line 3 (String.length line - 3))) [] (close header body found) rest
      | line :: rest -> split header (line :: body) found rest
    in
    split None [] [] rest
  in
  if sections = [] then fail "put: no section. A section begins with a line == PATH";
  (* The text each file will have, so that two sections may change one file. *)
  let planned = Hashtbl.create 8 and order = ref [] and problems = ref [] and notes = ref [] in
  let read path = In_channel.with_open_bin path In_channel.input_all in
  let exists path = Sys.file_exists path && not (Sys.is_directory path) in
  let current path =
    match Hashtbl.find_opt planned path with
    | Some text -> Some text
    | None -> if exists path then Some (read path) else None
  in
  let set path text note =
    if not (Hashtbl.mem planned path) then order := path :: !order;
    Hashtbl.replace planned path (if text = "" || String.ends_with ~suffix:"\n" text then text else text ^ "\n");
    notes := Printf.sprintf "%s: %s" path note :: !notes
  in
  let problem fmt = Printf.ksprintf (fun message -> problems := message :: !problems) fmt in
  (* Where the definition of a name is in a source: byte offsets. *)
  let definition path text name =
    let parsed (type a) (kind : a Pparse.ast_kind) (parser : Lexing.lexbuf -> a) : (a, string) result =
      if is_reason path then (
        let copy = Filename.temp_file "ocai" (Filename.extension path) in
        Out_channel.with_open_bin copy (fun out -> output_string out text);
        let result = reason_tree kind copy in
        (try Sys.remove copy with Sys_error _ -> ());
        result)
      else
        let lexbuf = Lexing.from_string text in
        Location.init lexbuf path;
        try Ok (parser lexbuf)
        with Syntaxerr.Error _ | Lexer.Error _ | Parsing.Parse_error -> Error "does not parse"
    in
    let span (loc : Location.t) = (loc.loc_start.Lexing.pos_cnum, loc.loc_end.Lexing.pos_cnum) in
    let found =
      if is_interface path then
        Result.map (fun (items : signature) ->
            List.concat_map (fun (item : signature_item) ->
                let whole = span item.psig_loc in
                match item.psig_desc with
                | Psig_value v -> [ (v.pval_name.txt, whole) ]
                | Psig_type (_, [ d ]) -> [ (d.ptype_name.txt, whole) ]
                | Psig_type (_, ds) -> List.map (fun (d : type_declaration) -> (d.ptype_name.txt, span d.ptype_loc)) ds
                | Psig_module { pmd_name = { txt = Some name; _ }; _ } -> [ (name, whole) ]
                | Psig_exception e -> [ (e.ptyexn_constructor.pext_name.txt, whole) ]
                | _ -> [])
              items)
          (parsed Pparse.Signature Parse.interface)
      else
        Result.map (fun (items : structure) ->
            List.concat_map (fun (item : structure_item) ->
                let whole = span item.pstr_loc in
                match item.pstr_desc with
                | Pstr_value (_, bindings) ->
                    List.filter_map (fun (b : value_binding) ->
                        let at = if List.length bindings = 1 then whole else span b.pvb_loc in
                        match b.pvb_pat.ppat_desc with
                        | Ppat_var v -> Some (v.txt, at)
                        | Ppat_constraint ({ ppat_desc = Ppat_var v; _ }, _) -> Some (v.txt, at)
                        | _ -> None)
                      bindings
                | Pstr_primitive v -> [ (v.pval_name.txt, whole) ]
                | Pstr_type (_, [ d ]) -> [ (d.ptype_name.txt, whole) ]
                | Pstr_type (_, ds) -> List.map (fun (d : type_declaration) -> (d.ptype_name.txt, span d.ptype_loc)) ds
                | Pstr_module { pmb_name = { txt = Some name; _ }; _ } -> [ (name, whole) ]
                | Pstr_exception e -> [ (e.ptyexn_constructor.pext_name.txt, whole) ]
                | _ -> [])
              items)
          (parsed Pparse.Structure Parse.implementation)
    in
    match found with
    | Error reason -> Error (Printf.sprintf "%s %s, so %s cannot be found in it" path reason name)
    | Ok all -> (
        match List.filter (fun (n, _) -> n = name) all with
        | [ (_, at) ] -> Ok at
        | [] ->
            Error
              (Printf.sprintf "no definition of %s in %s%s" name path
                 (match close name (List.map fst all) with
                  | [] -> ""
                  | near -> ". Close names: " ^ String.concat ", " near))
        | several -> Error (Printf.sprintf "%d definitions of %s in %s; replace the file" (List.length several) name path))
  in
  (* The stanza of a Dune file whose own field is (name NAME): byte offsets. *)
  let stanza path text name =
    let all = dune_stanzas text in
    match List.filter (fun (_, _, item) -> List.mem name (stanza_names item)) all with
    | [ (start, stop, _) ] -> Ok (start, stop)
    | [] ->
        Error
          (Printf.sprintf "no stanza with (name %s) in %s%s" name path
             (match List.concat_map (fun (_, _, item) -> stanza_names item) all with
              | [] -> ""
              | names -> ". It has: " ^ String.concat ", " names))
    | _ -> Error (Printf.sprintf "several stanzas with (name %s) in %s; replace the file" name path)
  in
  List.iter (fun (header, lines) ->
      let body = String.concat "\n" lines in
      let words = List.filter (( <> ) "") (String.split_on_char ' ' header) in
      let at raw apply = match place raw with Error message -> problem "%s" message | Ok path -> apply path in
      match words with
      | [ raw ] -> at raw (fun path -> set path body (if exists path || Hashtbl.mem planned path then "replaced" else "created"))
      | [ raw; "+" ] ->
          at raw (fun path ->
              match current path with
              | None -> set path body "created"
              | Some before -> set path (before ^ (if before = "" || String.ends_with ~suffix:"\n" before then "" else "\n") ^ body) "added to")
      | [ raw; "@"; name ] ->
          at raw (fun path ->
              match current path with
              | None -> problem "%s does not exist, so %s cannot be replaced in it" path name
              | Some text -> (
                  match if is_dune path then stanza path text name else definition path text name with
                  | Error message -> problem "%s" message
                  | Ok (start, stop) ->
                      (* In Reason the semicolon after an item is not part of it. *)
                      let stop, body =
                        let rec blank k = if k < String.length text && (text.[k] = ' ' || text.[k] = '\t' || text.[k] = '\n') then blank (k + 1) else k in
                        let semicolon = blank stop in
                        if is_reason path && semicolon < String.length text && text.[semicolon] = ';' then
                          (semicolon + 1, if trim body = "" || String.ends_with ~suffix:";" (trim body) then trim body else trim body ^ ";")
                        else (stop, body)
                      in
                      set path (String.sub text 0 start ^ body ^ String.sub text stop (String.length text - stop)) (name ^ " replaced")))
      | [ raw; "~" ] ->
          at raw (fun path ->
              let rec split before = function
                | "==>" :: after -> Some (String.concat "\n" (List.rev before), String.concat "\n" after)
                | line :: rest -> split (line :: before) rest
                | [] -> None
              in
              match (current path, split [] lines) with
              | None, _ -> problem "%s does not exist" path
              | _, None -> problem "%s ~: put a line ==> between the text to find and its replacement" path
              | _, Some ("", _) -> problem "%s ~: no text to find before the line ==>" path
              | Some text, Some (old, fresh) -> (
                  match find_sub old text with
                  | None -> problem "%s: the text to find is not in it" path
                  | Some first when find_from text (first + 1) old <> None -> problem "%s: the text to find is in it more than once" path
                  | Some first ->
                      let stop = first + String.length old in
                      (* Whole lines that are replaced by nothing go with their line break. *)
                      let stop =
                        if fresh = "" && (first = 0 || text.[first - 1] = '\n') && stop < String.length text && text.[stop] = '\n' then stop + 1
                        else stop
                      in
                      set path (String.sub text 0 first ^ fresh ^ String.sub text stop (String.length text - stop)) "text replaced"))
      | _ -> problem "== %s: expected PATH, PATH @ NAME, PATH + or PATH ~" header)
    sections;
  let changed = List.rev !order in
  (* What would make a write fail part of the way. *)
  List.iter (fun path ->
      if Sys.file_exists path && Sys.is_directory path then problem "%s is a directory" path;
      let rec above dir =
        if dir <> "." then (
          if Hashtbl.mem planned dir then problem "%s: this call also writes %s as a file" path dir
          else if Sys.file_exists dir && not (Sys.is_directory dir) then problem "%s: %s is a file, not a directory" path dir;
          above (Filename.dirname dir))
      in
      above (Filename.dirname path))
    changed;
  let nothing () =
    prerr_endline "ocai: nothing was written";
    exit 1
  in
  if !problems <> [] then (
    List.iter (fun message -> prerr_endline ("ocai: " ^ message)) (List.rev !problems);
    nothing ());
  (* Write, and put everything back if a write fails. *)
  let before = List.map (fun path -> (path, if exists path then Some (read path) else None)) changed in
  let made = ref [] and written = ref [] in
  let write path text = Out_channel.with_open_bin path (fun out -> output_string out text) in
  let rec make dir =
    if dir <> "." && not (Sys.file_exists dir) then (
      make (Filename.dirname dir);
      Unix.mkdir dir 0o755;
      made := dir :: !made)
  in
  (try
     List.iter (fun path ->
         make (Filename.dirname path);
         written := path :: !written;
         write path (Hashtbl.find planned path))
       changed
   with (Sys_error _ | Unix.Unix_error _) as error ->
     List.iter (fun path ->
         try match List.assoc path before with Some text -> write path text | None -> Sys.remove path
         with Sys_error _ -> ())
       !written;
     List.iter (fun dir -> try Unix.rmdir dir with Unix.Unix_error _ -> ()) !made;
     prerr_endline
       ("ocai: "
       ^ match error with Sys_error message -> message | Unix.Unix_error (code, _, at) -> at ^ ": " ^ Unix.error_message code | _ -> "");
     nothing ());
  List.iter print_endline (List.rev !notes);
  after_writing ~format ~build ~text:(Hashtbl.find planned) ~before:(fun path -> List.assoc path before) changed

(* What the preprocessors made of a source file, and so what a deriver
   generated for a type. Dune keeps the tree it compiled beside each library's
   build, for native and Melange libraries alike, most often as a binary
   syntax tree. `dune describe pp` prints the same for an OCaml source but
   fails on a Reason source of a Melange library. *)
let expand file wanted =
  if not (is_interface file || is_implementation file) then
    fail "expected an OCaml or Reason source, got %s" file;
  if not (Sys.file_exists file) then fail "%s: No such file or directory" file;
  if not (Filename.is_relative file) then
    fail "give %s relative to the project root, where _build is" file;
  let file =
    if String.starts_with ~prefix:"./" file then String.sub file 2 (String.length file - 2) else file
  in
  let base = Filename.basename file in
  let stem = if is_reason file then base else Filename.remove_extension base in
  let name = stem ^ if is_interface file then ".pp.mli" else ".pp.ml" in
  let built = Filename.concat "_build/default" (Filename.dirname file) in
  let tree =
    match
      List.filter Sys.file_exists
        [ Filename.concat built name; Filename.concat (Filename.concat built ".melange_src") name ]
    with
    | found :: _ -> found
    | [] ->
        if Sys.file_exists built then
          fail
            "no preprocessed tree for %s under %s. Its library runs no preprocessor, or \
             the file has not been built since it was added."
            file built
        else
          fail "%s has not been built. Run dune build %s first." (Filename.dirname file)
            (Filename.dirname file)
  in
  let stale = (Unix.stat tree).Unix.st_mtime < (Unix.stat file).Unix.st_mtime in
  let text = In_channel.with_open_bin tree In_channel.input_all in
  let binary = String.starts_with ~prefix:"Caml1999" text in
  let read (type a) (kind : a Pparse.ast_kind) (parser : Lexing.lexbuf -> a) : a =
    if binary then (
      (* Pparse.read_ast deletes the file it has read, so it gets a copy. *)
      let copy = Filename.temp_file "ocai" ".pp" in
      Out_channel.with_open_bin copy (fun out -> output_string out text);
      match Pparse.read_ast kind copy with
      | tree -> tree
      | exception _ ->
          (try Sys.remove copy with Sys_error _ -> ());
          fail
            "%s was written by another compiler version than this CLI was built with. \
             Build both with the same compiler."
            tree)
    else
      let lexbuf = Lexing.from_string text in
      Location.init lexbuf tree;
      try parser lexbuf
      with Syntaxerr.Error _ | Lexer.Error _ | Parsing.Parse_error ->
        fail "%s is not OCaml syntax" tree
  in
  let hidden (attributes : attributes) =
    List.exists (fun a -> a.attr_name.txt = "merlin.hide") attributes
  in
  (* The types of the file, each with what was generated right after it. A
     type inside a module is named with the module, as in [Admin.t]. *)
  let groups : (string list * string list * (Format.formatter -> unit)) list =
    if is_interface file then
      let rec walk prefix (items : signature) =
        match items with
        | { psig_desc =
              Psig_module
                { pmd_name = { txt = Some name; _ };
                  pmd_type = { pmty_desc = Pmty_signature inner; _ };
                  _ };
            _ }
          :: rest ->
            walk (prefix ^ name ^ ".") inner @ walk prefix rest
        | { psig_desc = Psig_type (_, declarations); _ } :: rest ->
            let rec take generated = function
              | { psig_desc =
                    Psig_include { pincl_mod = { pmty_desc = Pmty_signature inner; _ }; pincl_attributes; _ };
                  _ }
                :: rest
                when hidden pincl_attributes ->
                  take (generated @ inner) rest
              | rest -> (generated, rest)
            in
            let generated, rest = take [] rest in
            let generated =
              List.filter (fun item ->
                  match item.psig_desc with Psig_attribute _ -> false | _ -> true)
                generated
            in
            let values =
              List.filter_map (fun item ->
                  match item.psig_desc with Psig_value v -> Some v.pval_name.txt | _ -> None)
                generated
            in
            ( List.map (fun (d : type_declaration) -> prefix ^ d.ptype_name.txt) declarations,
              values,
              fun ppf -> Pprintast.signature ppf generated )
            :: walk prefix rest
        | _ :: rest -> walk prefix rest
        | [] -> []
      in
      walk "" (read Pparse.Signature Parse.interface)
    else
      let rec walk prefix (items : structure) =
        match items with
        | { pstr_desc = Pstr_module { pmb_name = { txt = Some name; _ }; pmb_expr; _ }; _ } :: rest ->
            let rec body (expr : module_expr) =
              match expr.pmod_desc with
              | Pmod_structure inner -> walk (prefix ^ name ^ ".") inner
              | Pmod_constraint (expr, _) | Pmod_functor (_, expr) -> body expr
              | _ -> []
            in
            let inside = body pmb_expr in
            inside @ walk prefix rest
        | { pstr_desc = Pstr_type (_, declarations); _ } :: rest ->
            let rec take generated = function
              | { pstr_desc =
                    Pstr_include { pincl_mod = { pmod_desc = Pmod_structure inner; _ }; pincl_attributes; _ };
                  _ }
                :: rest
                when hidden pincl_attributes ->
                  take (generated @ inner) rest
              | rest -> (generated, rest)
            in
            let generated, rest = take [] rest in
            let named (binding : value_binding) =
              match binding.pvb_pat.ppat_desc with
              | Ppat_var name -> Some name.txt
              | Ppat_constraint ({ ppat_desc = Ppat_var name; _ }, _) -> Some name.txt
              | _ -> None
            in
            (* Derivers also emit bindings to [_] that only silence warnings. *)
            let generated =
              List.filter (fun item ->
                  match item.pstr_desc with
                  | Pstr_attribute _ -> false
                  | Pstr_value (_, bindings) -> List.exists (fun b -> named b <> None) bindings
                  | _ -> true)
                generated
            in
            let values =
              List.concat_map (fun item ->
                  match item.pstr_desc with
                  | Pstr_value (_, bindings) -> List.filter_map named bindings
                  | _ -> [])
                generated
            in
            ( List.map (fun (d : type_declaration) -> prefix ^ d.ptype_name.txt) declarations,
              values,
              fun ppf -> Pprintast.structure ppf generated )
            :: walk prefix rest
        | _ :: rest -> walk prefix rest
        | [] -> []
      in
      walk "" (read Pparse.Structure Parse.implementation)
  in
  let derived = List.filter (fun (_, values, _) -> values <> []) groups in
  if stale then
    Printf.printf "(* %s changed after %s was built. Build again for the current code. *)\n" file tree;
  match wanted with
  | None ->
      if derived = [] then Printf.printf "No derived code in %s (%s).\n" file tree
      else
        List.iter (fun (types, values, _) ->
            Printf.printf "%s: %s\n" (String.concat ", " types) (String.concat ", " values))
          derived
  | Some name -> (
      (* The name as given, or without its modules; a type with generated code
         before one without. *)
      let bare qualified =
        match String.rindex_opt qualified '.' with
        | Some dot -> String.sub qualified (dot + 1) (String.length qualified - dot - 1)
        | None -> qualified
      in
      let named (types, _, _) = List.exists (fun t -> t = name || bare t = name) types in
      let candidates = List.filter named groups in
      match
        match List.find_opt (fun (_, values, _) -> values <> []) candidates with
        | Some _ as generated -> generated
        | None -> List.nth_opt candidates 0
      with
      | Some (types, _ :: _, print) ->
          let full = Option.value ~default:name (List.find_opt (fun t -> t = name || bare t = name) types) in
          Format.printf "(* generated for %s, %s *)@.%t@." full tree print
      | Some (_, [], _) -> fail "nothing was generated for type %s in %s" name file
      | None -> (
          match close name (List.concat_map (fun (types, _, _) -> types) groups) with
          | [] -> fail "no type %s in %s" name file
          | near -> fail "no type %s in %s. Close names: %s" name file (String.concat ", " near)))

let () =
  try
    match Array.to_list Sys.argv with
    | [ _; ("-h" | "--help" | "help") ] -> print_endline usage
    | _ :: "put" :: flags when List.for_all (fun flag -> List.mem flag [ "--no-format"; "--no-build" ]) flags ->
        put ~format:(not (List.mem "--no-format" flags)) ~build:(not (List.mem "--no-build" flags)) ()
    | _ :: "put" :: rest when List.mem "--after" rest -> (
        let rec split flags = function
          | "--after" :: paths -> (List.rev flags, paths)
          | flag :: rest -> split (flag :: flags) rest
          | [] -> (List.rev flags, [])
        in
        match split [] rest with
        | flags, (_ :: _ as paths)
          when List.for_all (fun flag -> List.mem flag [ "--no-format"; "--no-build" ]) flags
               && not (List.exists (String.starts_with ~prefix:"-") paths) ->
            put_after ~format:(not (List.mem "--no-format" flags)) ~build:(not (List.mem "--no-build" flags)) paths
        | _ -> prerr_endline usage; exit 2)
    | [ _; "source"; query ] -> source query "."
    | [ _; "source"; query; dir ] -> source query dir
    | [ _; "expand"; file ] -> expand file None
    | [ _; "expand"; file; name ] -> expand file (Some name)
    | [ _; "brief" ] -> brief "."
    | [ _; "brief"; dir ] -> brief dir
    | [ _; "map" ] -> map "."
    | [ _; "map"; dir ] -> map dir
    | [ _; "show"; query ] -> show query "."
    | [ _; "show"; query; dir ] -> show query dir
    | [ _; "lint" ] -> lint "."
    | [ _; "lint"; dir ] -> lint dir
    | _ :: "sync" :: rest ->
        let flag name = List.mem name rest in
        let less =
          if flag "--less" || flag "--put" || flag "--put-tool" then Some true
          else if flag "--no-less" then Some false
          else None
        in
        let put =
          if flag "--put-tool" then Some `Tool
          else if flag "--put" then Some `Shell
          else if flag "--less" || flag "--no-less" then Some `No
          else None
        in
        (match List.filter (fun arg -> not (String.starts_with ~prefix:"--" arg)) rest with
         | _ when List.exists (fun arg ->
                      String.starts_with ~prefix:"--" arg
                      && not (List.mem arg [ "--check"; "--less"; "--put"; "--put-tool"; "--no-less" ])) rest ->
             prerr_endline usage; exit 2
         | [] -> sync ~check:(flag "--check") ?less ?put "AGENTS.md"
         | [ file ] -> sync ~check:(flag "--check") ?less ?put file
         | _ -> prerr_endline usage; exit 2)
    | _ -> prerr_endline usage; exit 2
  with
  | Sys_error msg -> fail "%s" msg
  | Unix.Unix_error (err, _, path) -> fail "%s: %s" path (Unix.error_message err)
