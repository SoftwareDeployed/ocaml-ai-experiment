open Parsetree

let usage = {|Usage: ocai map [DIR]
       ocai show QUERY[,QUERY...] [DIR]

map lists top-level declarations in .mli files under DIR (default: .).
show prints a parsed interface or declaration group per query, e.g. Foo.t,Bar.
Module names come from filenames. Includes are not expanded or type-checked.|}

let fail fmt =
  Printf.ksprintf (fun msg -> Printf.eprintf "ocai: %s\n%!" msg; exit 1) fmt

let interfaces dir =
  let rec walk dir acc =
    Array.fold_left
      (fun acc entry ->
        if String.starts_with ~prefix:"." entry || entry = "_build" || entry = "_opam"
        then acc
        else
          let path = Filename.concat dir entry in
          match (Unix.lstat path).st_kind with
          | Unix.S_DIR -> walk path acc
          | Unix.S_REG when Filename.check_suffix entry ".mli" ->
              let name = String.capitalize_ascii (Filename.chop_suffix entry ".mli") in
              (name, path) :: acc
          | _ -> acc)
      acc (Sys.readdir dir)
  in
  if not (Sys.is_directory dir) then fail "not a directory: %s" dir;
  List.sort compare (walk dir [])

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

let map dir =
  interfaces dir
  |> List.iter (fun (name, path) ->
         let entries = List.concat_map names (parse path) in
         Printf.printf "%s (%s)" name path;
         List.iter (fun (kind, id) -> Printf.printf "  %s %s" kind id) entries;
         print_newline ())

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
    | [ _; "map" ] -> map "."
    | [ _; "map"; dir ] -> map dir
    | [ _; "show"; query ] -> show query "."
    | [ _; "show"; query; dir ] -> show query dir
    | _ -> prerr_endline usage; exit 2
  with
  | Sys_error msg -> fail "%s" msg
  | Unix.Unix_error (err, _, path) -> fail "%s: %s" path (Unix.error_message err)
