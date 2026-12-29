open Parsetree

let usage = {|Usage: ocai brief [DIR]
       ocai map [DIR]
       ocai show QUERY[,QUERY...] [DIR]
       ocai lint [DIR]
       ocai sync [--check] [FILE]

OCaml (.ml, .mli) and Reason (.re, .rei) sources are read alike. map, show and
lint need refmt on PATH for Reason files.
brief lists the Dune, OCaml and Reason sources under DIR (default: .) with sizes,
then prints Dune files, interfaces and modules without an interface in full,
up to 8000 bytes. What does not fit is summarized.
map lists top-level declarations in interfaces under DIR (default: .).
show prints a parsed interface or declaration group per query, e.g. Foo.t,Bar.
lint reports public values without documentation, values that can raise without
saying so, and modules behind an interface that use the file system, clock,
randomness or standard streams directly. It reads syntax, one module at a time.
sync writes the brief for the current directory into a generated block in FILE
(default: AGENTS.md) and keeps the rest of the file. --check fails if it is stale.
Module names come from filenames. Includes are not expanded or type-checked.|}

let fail fmt =
  Printf.ksprintf (fun msg -> Printf.eprintf "ocai: %s\n%!" msg; exit 1) fmt

(* Subdirectories that Dune itself ignores from [dir]: those left out by a
   (dirs ...) stanza and those named in (data_only_dirs ...) or
   (vendored_dirs ...). Plain names, :standard and \ are understood. Any other
   form keeps every directory. *)
let dune_skips dir =
  let text =
    match In_channel.with_open_bin (Filename.concat dir "dune") In_channel.input_all with
    | text -> text
    | exception Sys_error _ -> ""
  in
  (* Atoms and parentheses. A comment runs to the end of its line, and a
     quoted name loses its quotes. *)
  let tokens =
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
  in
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
let read_reason (type a) (kind : a Pparse.ast_kind) path : a =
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
  match result with Ok tree -> tree | Error reason -> fail "%s: %s" path reason

let parse path =
  if is_reason path then read_reason Pparse.Signature path
  else parse_with Parse.interface "interface" path

let parse_implementation path =
  if is_reason path then read_reason Pparse.Structure path
  else parse_with Parse.implementation "implementation" path

let label path =
  if String.starts_with ~prefix:"./" path
  then String.sub path 2 (String.length path - 2) else path

let find_sub sub s =
  let n = String.length sub and m = String.length s in
  let rec at i =
    if i + n > m then None else if String.sub s i n = sub then Some i else at (i + 1)
  in
  at 0

(* Keep a mutually recursive declaration group intact when selecting a name. *)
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
   Implementations behind an interface are listed, never printed. *)
let budget = 8000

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
  Buffer.add_string out "Sources in bytes (hidden and build directories skipped):\n";
  if List.length sources > 200 then (
    (* A large tree: totals two levels down and this directory's own build
       files. The caller narrows from there. *)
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
    Printf.bprintf out
      "%d sources, %d of them interfaces: too many to print. Below are this \
       directory's own Dune files. Run ./ocai brief DIR on a directory above, or \
       ./ocai map DIR for interface symbols.\n"
      (List.length sources)
      (List.length (List.filter (fun (path, _) -> is_interface path) sources));
    List.iter (fun (path, size) ->
        if Filename.dirname path = dir && rank path = Some 0 && size > 0 && size <= budget
        then print path)
      sources;
    Buffer.contents out)
  else (
  List.sort_uniq compare (List.map (fun (path, _) -> Filename.dirname path) sources)
  |> List.iter (fun folder ->
         let here = List.filter (fun (path, _) -> Filename.dirname path = folder) sources in
         Printf.bprintf out "  %s/" (label folder);
         List.iter (fun (path, size) ->
             Printf.bprintf out "  %s %d" (Filename.basename path) size) here;
         Buffer.add_char out '\n');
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
  Buffer.contents out)

(* Nothing is printed if an interface cannot be parsed. *)
let brief dir = print_string (brief_text dir)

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
    List.filter_map (fun item ->
        match item.psig_desc with
        | Psig_value v ->
            let id = v.pval_name.txt in
            let line = v.pval_loc.Location.loc_start.Lexing.pos_lnum in
            let raises = Option.value ~default:[] (List.assoc_opt id causes) in
            let cause = String.concat ", " raises in
            (match doc v.pval_attributes with
             | None ->
                 Some (mli, line, Printf.sprintf "%s.%s has no documentation%s." modname id
                         (if raises = [] then ""
                          else Printf.sprintf "; it can raise (%s)" cause))
             | Some text
               when raises <> [] && find_sub "raise" (String.lowercase_ascii text) = None ->
                 Some (mli, line, Printf.sprintf
                         "%s.%s can raise (%s) but its documentation does not say so. \
                          Return an option or result, or document it." modname id cause)
             | Some _ -> None)
        | _ -> None)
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

let sync ~check file =
  let status =
    match List.length (lint_findings ".") with
    | 0 -> "`./ocai lint` is clean: every public value is documented, including how it can fail."
    | n ->
        Printf.sprintf
          "`./ocai lint` reports %d finding%s: where an interface is silent, check the \
           implementation." n (if n = 1 then "" else "s")
  in
  let block =
    String.concat "\n"
      [ begin_mark; "## Project summary"; "";
        "Current sources, build files and interfaces from `./ocai brief`. Work from \
         these interfaces and run `./ocai show Module.symbol` for a declaration that \
         is not shown. " ^ status;
        ""; "````text"; brief_text "." ^ "````"; end_mark; "" ]
  in
  let current =
    if Sys.file_exists file then In_channel.with_open_bin file In_channel.input_all else ""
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

let select files query =
  let name, symbol =
    match String.split_on_char '.' query with
    | [ name ] when name <> "" -> (name, None)
    | [ name; id ] when name <> "" && id <> "" -> (name, Some id)
    | _ -> fail "expected MODULE[.symbol], got %S" query
  in
  let name = String.capitalize_ascii name in
  match List.filter (fun (m, _) -> m = name) files with
  | [] -> fail "unknown module: %s" name
  | [ (_, path) ] ->
      let signature = parse path in
      let selected =
        match symbol with
        | None -> signature
        | Some id ->
            let matches item = List.exists (fun (_, n) -> n = id) (names item) in
            let items = List.filter matches signature in
            if items = [] then fail "unknown symbol: %s" query;
            items
      in
      (query, path, selected)
  | paths ->
      fail "ambiguous module %s: %s" name (String.concat ", " (List.map snd paths))

(* Reason is shown as written. refmt's item locations cover a declaration
   together with its documentation comment and attributes. *)
let written path (signature : signature) =
  let lines =
    In_channel.with_open_bin path In_channel.input_all
    |> String.split_on_char '\n' |> Array.of_list
  in
  List.concat_map (fun item ->
      let first = max 1 item.psig_loc.Location.loc_start.Lexing.pos_lnum in
      let last = min (Array.length lines) item.psig_loc.Location.loc_end.Lexing.pos_lnum in
      if last < first then [] else Array.to_list (Array.sub lines (first - 1) (last - first + 1)))
    signature
  |> String.concat "\n"

let show queries dir =
  let files = interfaces dir in
  let requests = String.split_on_char ',' queries in
  let batch = List.length requests > 1 in
  (* Resolve everything before printing, so a bad query cannot look complete. *)
  List.map (select files) requests
  |> List.iter (fun (query, path, signature) ->
         if is_reason path then (
           if batch then Printf.printf "/* %s: %s */\n" query path;
           print_endline (written path signature))
         else (
           if batch then Format.printf "(* %s: %s *)@." query path;
           Format.printf "%a@." Pprintast.signature signature))

let () =
  try
    match Array.to_list Sys.argv with
    | [ _; ("-h" | "--help" | "help") ] -> print_endline usage
    | [ _; "brief" ] -> brief "."
    | [ _; "brief"; dir ] -> brief dir
    | [ _; "map" ] -> map "."
    | [ _; "map"; dir ] -> map dir
    | [ _; "show"; query ] -> show query "."
    | [ _; "show"; query; dir ] -> show query dir
    | [ _; "lint" ] -> lint "."
    | [ _; "lint"; dir ] -> lint dir
    | [ _; "sync" ] -> sync ~check:false "AGENTS.md"
    | [ _; "sync"; "--check" ] -> sync ~check:true "AGENTS.md"
    | [ _; "sync"; "--check"; file ] -> sync ~check:true file
    | [ _; "sync"; file ] -> sync ~check:false file
    | _ -> prerr_endline usage; exit 2
  with
  | Sys_error msg -> fail "%s" msg
  | Unix.Unix_error (err, _, path) -> fail "%s: %s" path (Unix.error_message err)
