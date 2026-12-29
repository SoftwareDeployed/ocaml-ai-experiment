open Parsetree

let usage = {|Usage: ocai brief [DIR]
       ocai map [DIR]
       ocai show QUERY[,QUERY...] [DIR]
       ocai lint [DIR]
       ocai sync [--check] [FILE]

brief lists the Dune and OCaml sources under DIR (default: .) with their sizes,
then prints Dune files, interfaces and modules without an interface in full,
up to 8000 bytes. What does not fit is summarized.
map lists top-level declarations in .mli files under DIR (default: .).
show prints a parsed interface or declaration group per query, e.g. Foo.t,Bar.
lint reports public values without documentation, values that can raise without
saying so, and modules behind an interface that use the file system, clock,
randomness or standard streams directly. It reads syntax, one module at a time.
sync writes the brief for the current directory into a generated block in FILE
(default: AGENTS.md) and keeps the rest of the file. --check fails if it is stale.
Module names come from filenames. Includes are not expanded or type-checked.|}

let fail fmt =
  Printf.ksprintf (fun msg -> Printf.eprintf "ocai: %s\n%!" msg; exit 1) fmt

(* Regular files under [dir] whose name satisfies [keep], with their sizes.
   Skip hidden entries, build output and installed packages. Never follow links. *)
let files keep dir =
  let rec walk dir acc =
    Array.fold_left
      (fun acc entry ->
        if String.starts_with ~prefix:"." entry || entry = "_build" || entry = "_opam"
        then acc
        else
          let path = Filename.concat dir entry in
          match Unix.lstat path with
          | { Unix.st_kind = Unix.S_DIR; _ } -> walk path acc
          | { Unix.st_kind = Unix.S_REG; st_size; _ } when keep entry ->
              (path, st_size) :: acc
          | _ -> acc)
      acc (Sys.readdir dir)
  in
  if not (Sys.is_directory dir) then fail "not a directory: %s" dir;
  List.sort compare (walk dir [])

let module_name path =
  String.capitalize_ascii (Filename.chop_suffix (Filename.basename path) ".mli")

let interfaces dir =
  files (fun entry -> Filename.check_suffix entry ".mli") dir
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

let parse = parse_with Parse.interface "interface"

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

let map dir = List.iter (fun item -> print_endline (summary item)) (interfaces dir)

(* Orientation in one call: what exists, how it builds and the public contract.
   Implementations behind an interface are listed, never printed. *)
let budget = 8000

let brief_text dir =
  let source entry =
    List.mem entry [ "dune"; "dune-project"; "dune-workspace" ]
    || Filename.check_suffix entry ".ml" || Filename.check_suffix entry ".mli"
  in
  let sources = files source dir in
  if sources = [] then fail "no Dune or OCaml sources under %s" dir;
  let out = Buffer.create 4096 in
  Buffer.add_string out "Sources in bytes (hidden and build directories skipped):\n";
  let listed = List.length sources <= 200 in
  List.sort_uniq compare (List.map (fun (path, _) -> Filename.dirname path) sources)
  |> List.iter (fun folder ->
         let here = List.filter (fun (path, _) -> Filename.dirname path = folder) sources in
         Printf.bprintf out "  %s/" (label folder);
         if listed then
           List.iter (fun (path, size) ->
               Printf.bprintf out "  %s %d" (Filename.basename path) size) here
         else
           Printf.bprintf out "  %d files, %d bytes" (List.length here)
             (List.fold_left (fun sum (_, size) -> sum + size) 0 here);
         Buffer.add_char out '\n');
  Printf.bprintf out
    "In full below, up to %d bytes: Dune files, interfaces, modules without an \
     interface. Other implementations are listed only.\n" budget;
  (* Build files first, then interfaces, then modules that have none. *)
  let rank path =
    if Filename.check_suffix path ".mli" then Some 1
    else if not (Filename.check_suffix path ".ml") then Some 0
    else if List.mem_assoc (path ^ "i") sources then None
    else Some 2
  in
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
  List.iter (fun (_, path, _) ->
      let text = In_channel.with_open_bin path In_channel.input_all in
      Printf.bprintf out "== %s\n%s" (label path) text;
      if not (String.ends_with ~suffix:"\n" text) then Buffer.add_char out '\n')
    (List.rev shown);
  if omitted <> [] then (
    Buffer.add_string out
      "Not shown, over the budget. Use ./ocai show MODULE or ./ocai brief DIR:\n";
    List.iter (fun (rank, path, size) ->
        if rank = 1 then
          Printf.bprintf out "  %s\n" (summary (module_name path, label path))
        else Printf.bprintf out "  %s %d\n" (label path) size)
      (List.rev omitted));
  Buffer.contents out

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
  let rec name = function
    | Longident.Lident s -> Some s
    | Longident.Ldot (path, s) -> Option.map (fun p -> p ^ "." ^ s) (name path)
    | Longident.Lapply _ -> None
  in
  let expr self (e : expression) =
    let line = e.pexp_loc.Location.loc_start.Lexing.pos_lnum in
    (match e.pexp_desc with
     | Pexp_ident { txt; _ } ->
         Option.iter (fun n -> found := (n, line) :: !found) (name txt)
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
  let modname = module_name mli and ml = Filename.chop_suffix mli "i" in
  let implementation =
    if Sys.file_exists ml
    then Some (parse_with Parse.implementation "implementation" ml) else None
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
                   [@@@ocai.edge]." modname n))
    | _ -> []
  in
  values @ outside

let lint_findings dir =
  files (fun entry -> Filename.check_suffix entry ".mli") dir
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

let show queries dir =
  let files = interfaces dir in
  let requests = String.split_on_char ',' queries in
  let batch = List.length requests > 1 in
  (* Resolve everything before printing, so a bad query cannot look complete. *)
  List.map (select files) requests
  |> List.iter (fun (query, path, signature) ->
         if batch then Format.printf "(* %s: %s *)@." query path;
         Format.printf "%a@." Pprintast.signature signature)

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
