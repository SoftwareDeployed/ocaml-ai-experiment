open Parsetree

let usage = {|Usage: ocai brief [DIR]
       ocai map [DIR]
       ocai show QUERY[,QUERY...] [DIR]

brief lists the Dune and OCaml sources under DIR (default: .) with their sizes,
then prints Dune files, interfaces and modules without an interface in full,
up to 8000 bytes. What does not fit is summarized.
map lists top-level declarations in .mli files under DIR (default: .).
show prints a parsed interface or declaration group per query, e.g. Foo.t,Bar.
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

let parse path =
  In_channel.with_open_text path (fun channel ->
      let lexbuf = Lexing.from_channel channel in
      Location.init lexbuf path;
      try Parse.interface lexbuf with
      | Syntaxerr.Error _ | Lexer.Error _ | Parsing.Parse_error ->
          let pos = Lexing.lexeme_start_p lexbuf in
          fail "%s:%d:%d: invalid interface syntax" path pos.pos_lnum
            (pos.pos_cnum - pos.pos_bol + 1))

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

let brief dir =
  let source entry =
    List.mem entry [ "dune"; "dune-project"; "dune-workspace" ]
    || Filename.check_suffix entry ".ml" || Filename.check_suffix entry ".mli"
  in
  let sources = files source dir in
  if sources = [] then fail "no Dune or OCaml sources under %s" dir;
  let label path =
    if String.starts_with ~prefix:"./" path
    then String.sub path 2 (String.length path - 2) else path
  in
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
  (* Nothing is printed if an interface cannot be parsed. *)
  print_string (Buffer.contents out)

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
    | _ -> prerr_endline usage; exit 2
  with
  | Sys_error msg -> fail "%s" msg
  | Unix.Unix_error (err, _, path) -> fail "%s: %s" path (Unix.error_message err)
