(* ocai tokens: what text costs a model to write.

   A session's time is mostly its output tokens, so this counts them: of
   files, of what a session sent, and of OCaml forms that say the same thing.
   It implements byte-pair encoding over a published vocabulary. The
   vocabulary is not part of the repository; --fetch downloads it once. *)

let fail fmt = Printf.ksprintf (fun message -> prerr_endline ("ocai: " ^ message); exit 1) fmt

(* The vocabulary: one token per line, its bytes in base64 and its rank. *)

let vocabulary_name = "o200k_base"
let vocabulary_url = "https://openaipublic.blob.core.windows.net/encodings/o200k_base.tiktoken"
let vocabulary_sha256 = "446a9538cb6c348e3516120d7c08b09f57c36495e2acfffe59a5bf8b0cfb1a2d"

let vocabulary_path () =
  match Sys.getenv_opt "OCAI_VOCABULARY" with
  | Some path -> path
  | None ->
      let cache =
        match Sys.getenv_opt "XDG_CACHE_HOME" with
        | Some dir when dir <> "" -> dir
        | _ -> Filename.concat (Option.value ~default:"." (Sys.getenv_opt "HOME")) ".cache"
      in
      Filename.concat (Filename.concat cache "ocai") (vocabulary_name ^ ".tiktoken")

let base64 text =
  let value c =
    match c with
    | 'A' .. 'Z' -> Char.code c - 65
    | 'a' .. 'z' -> Char.code c - 71
    | '0' .. '9' -> Char.code c + 4
    | '+' -> 62
    | '/' -> 63
    | _ -> -1
  in
  let out = Buffer.create (String.length text) and bits = ref 0 and held = ref 0 in
  String.iter (fun c ->
      let v = value c in
      if v >= 0 then (
        bits := (!bits lsl 6) lor v;
        held := !held + 6;
        if !held >= 8 then (
          held := !held - 8;
          Buffer.add_char out (Char.chr ((!bits lsr !held) land 255)))))
    text;
  Buffer.contents out

let load path =
  if not (Sys.file_exists path) then
    fail "no vocabulary at %s. Run ./ocai tokens --fetch once, or set OCAI_VOCABULARY." path;
  let ranks = Hashtbl.create 262144 in
  In_channel.with_open_bin path (fun channel ->
      let rec read () =
        match In_channel.input_line channel with
        | None -> ()
        | Some line ->
            (match String.index_opt line ' ' with
             | Some space ->
                 let rank = int_of_string_opt (String.sub line (space + 1) (String.length line - space - 1)) in
                 Option.iter (Hashtbl.replace ranks (base64 (String.sub line 0 space))) rank
             | None -> ());
            read ()
      in
      read ());
  if Hashtbl.length ranks < 256 then fail "%s is not a vocabulary" path;
  ranks

let fetch () =
  let path = vocabulary_path () in
  let dir = Filename.dirname path in
  let command =
    Printf.sprintf "mkdir -p %s && curl -fsSL --max-time 120 -o %s %s" (Filename.quote dir)
      (Filename.quote (path ^ ".part")) (Filename.quote vocabulary_url)
  in
  if Sys.command command <> 0 then fail "could not download %s" vocabulary_url;
  let digest = Filename.quote_command "sha256sum" [ path ^ ".part" ] in
  let channel = Unix.open_process_in digest in
  let line = Option.value ~default:"" (In_channel.input_line channel) in
  ignore (Unix.close_process_in channel);
  if not (String.starts_with ~prefix:vocabulary_sha256 line) then (
    Sys.remove (path ^ ".part");
    fail "the downloaded vocabulary does not have the expected checksum");
  Sys.rename (path ^ ".part") path;
  Printf.printf "%s vocabulary at %s\n" vocabulary_name path

(* Splitting, as the vocabulary's tokenizer does before it merges bytes:
   a word with the one character before it, digits by threes, a run of
   punctuation, line breaks, other white space. Only the classes matter, and
   outside ASCII they are approximate. *)

type kind = Upper | Lower | Letter | Digit | Space | Newline | Other

let decode text i =
  let byte k = Char.code text.[k] and n = String.length text in
  let c = byte i in
  if c < 0x80 then (c, 1)
  else if c land 0xE0 = 0xC0 && i + 1 < n then (((c land 0x1F) lsl 6) lor (byte (i + 1) land 0x3F), 2)
  else if c land 0xF0 = 0xE0 && i + 2 < n then
    (((c land 0x0F) lsl 12) lor ((byte (i + 1) land 0x3F) lsl 6) lor (byte (i + 2) land 0x3F), 3)
  else if c land 0xF8 = 0xF0 && i + 3 < n then
    ( ((c land 0x07) lsl 18) lor ((byte (i + 1) land 0x3F) lsl 12)
      lor ((byte (i + 2) land 0x3F) lsl 6) lor (byte (i + 3) land 0x3F),
      4 )
  else (c, 1)

let kind cp =
  if cp = 10 || cp = 13 then Newline
  else if cp = 32 || (cp >= 9 && cp <= 12) || cp = 0x85 || cp = 0xA0 || cp = 0x1680
          || (cp >= 0x2000 && cp <= 0x200A) || cp = 0x2028 || cp = 0x2029 || cp = 0x202F
          || cp = 0x205F || cp = 0x3000
  then Space
  else if cp >= 48 && cp <= 57 then Digit
  else if cp >= 65 && cp <= 90 then Upper
  else if cp >= 97 && cp <= 122 then Lower
  else if cp < 0x80 then Other
  else if cp = 0xB2 || cp = 0xB3 || cp = 0xB9 || (cp >= 0xBC && cp <= 0xBE) then Digit
  else if cp = 0xAA || cp = 0xBA then Letter
  else if cp = 0xB5 || (cp >= 0xDF && cp <= 0xFF && cp <> 0xF7) then Lower
  else if cp >= 0xC0 && cp <= 0xDE && cp <> 0xD7 then Upper
  else if cp >= 0x100 && cp <= 0x24F then if cp land 1 = 0 then Upper else Lower
  else if cp >= 0x300 && cp <= 0x36F then Letter
  else if (cp >= 0x391 && cp <= 0x3A9) || (cp >= 0x400 && cp <= 0x42F) then Upper
  else if (cp >= 0x370 && cp <= 0x3FF) || (cp >= 0x430 && cp <= 0x52F) then Lower
  else if (cp >= 0x3040 && cp <= 0x30FF) || (cp >= 0x4E00 && cp <= 0x9FFF) || (cp >= 0xAC00 && cp <= 0xD7AF)
  then Letter
  else Other

(* The end of the piece that starts at [i]. *)
let piece text i =
  let n = String.length text in
  let at k = if k >= n then None else Some (decode text k) in
  let kind_at k = Option.map (fun (cp, width) -> (kind cp, width)) (at k) in
  (* The end of the longest run from [k] of characters that satisfy [keep]. *)
  let rec run keep k =
    match kind_at k with Some (kd, width) when keep kd -> run keep (k + width) | _ -> k
  in
  let space kd = kd = Space || kd = Newline in
  let upper kd = kd = Upper || kd = Letter and lower kd = kd = Lower || kd = Letter in
  let contraction e =
    if e < n && text.[e] = '\'' then
      let rest = String.lowercase_ascii (String.sub text (e + 1) (min 2 (n - e - 1))) in
      let starts prefix = String.starts_with ~prefix rest in
      if starts "s" || starts "t" || starts "m" || starts "d" then
        (* Two-letter forms come after the one-letter ones in the pattern,
           except that 're, 've and 'll do not begin with one of those. *)
        e + 2
      else if starts "re" || starts "ve" || starts "ll" then e + 3
      else e
    else e
  in
  (* A character that may come before a word: not a line break, letter or digit. *)
  let lead k =
    match kind_at k with
    | Some ((Space | Other), width) -> Some (k + width)
    | _ -> None
  in
  (* Upper-case letters, then at least one lower-case letter. *)
  let word_lower p =
    let stop = run upper p in
    let rec back q =
      if q < p then None
      else
        let e = run lower q in
        if e > q then Some (contraction e)
        else if q = p then None
        else
          (* Step back one character of the upper-case run. *)
          let rec previous k candidate = if k >= q then candidate else previous (k + snd (Option.get (at k))) k in
          back (previous p p)
    in
    back stop
  in
  (* At least one upper-case letter, then lower-case letters. *)
  let word_upper p =
    let stop = run upper p in
    if stop > p then Some (contraction (run lower stop)) else None
  in
  let with_lead word =
    match Option.bind (lead i) word with Some e -> Some e | None -> word i
  in
  let digits () =
    match kind_at i with
    | Some (Digit, _) ->
        let rec take k left =
          if left = 0 then k
          else match kind_at k with Some (Digit, width) -> take (k + width) (left - 1) | _ -> k
        in
        Some (take i 3)
    | _ -> None
  in
  let punctuation () =
    let from p =
      let e = run (fun kd -> kd = Other) p in
      if e > p then
        let rec tail k = if k < n && (text.[k] = '\r' || text.[k] = '\n' || text.[k] = '/') then tail (k + 1) else k in
        Some (tail e)
      else None
    in
    match if i < n && text.[i] = ' ' then from (i + 1) else None with
    | Some e -> Some e
    | None -> from i
  in
  let white () =
    let stop = run space i in
    if stop = i then None
    else
      (* Up to the last line break of the run, if it has one. *)
      let rec last k found =
        if k >= stop then found
        else
          let kd, width = Option.get (kind_at k) in
          last (k + width) (if kd = Newline then Some (k + width) else found)
      in
      match last i None with
      | Some e -> Some e
      | None ->
          if stop >= n then Some stop
          else
            (* Not the last character of the run, which goes with what follows. *)
            let rec before k previous = if k >= stop then previous else before (k + snd (Option.get (at k))) k in
            let e = before i i in
            if e > i then Some e else Some stop
  in
  match with_lead word_lower with
  | Some e -> e
  | None -> (
      match with_lead word_upper with
      | Some e -> e
      | None -> (
          match digits () with
          | Some e -> e
          | None -> (
              match punctuation () with
              | Some e -> e
              | None -> ( match white () with Some e -> e | None -> i + snd (Option.get (at i))))))

(* Byte-pair encoding of one piece: join the neighbours whose union has the
   lowest rank, until no union is in the vocabulary. *)
let merged ranks text =
  if Hashtbl.mem ranks text then 1
  else
    let parts = ref (List.init (String.length text) (fun k -> String.make 1 text.[k])) in
    let rec merge () =
      let rec best list index found =
        match list with
        | a :: (b :: _ as rest) ->
            let found =
              match Hashtbl.find_opt ranks (a ^ b) with
              | Some rank when (match found with None -> true | Some (_, lowest) -> rank < lowest) ->
                  Some (index, rank)
              | _ -> found
            in
            best rest (index + 1) found
        | _ -> found
      in
      match best !parts 0 None with
      | None -> ()
      | Some (index, _) ->
          let rec join list k =
            match list with
            | a :: b :: rest when k = index -> (a ^ b) :: rest
            | a :: rest -> a :: join rest (k + 1)
            | [] -> []
          in
          parts := join !parts 0;
          merge ()
    in
    merge ();
    List.length !parts

let count ranks text =
  let n = String.length text in
  let rec go i total =
    if i >= n then total
    else
      let e = piece text i in
      (* A very long piece is cut, to keep the merging fast. *)
      let e = if e - i > 2000 then i + 2000 else e in
      go e (total + merged ranks (String.sub text i (e - i)))
  in
  go 0 0

(* What a session sent: sent.jsonl, one assistant message per line. *)

let categories =
  [ "implementation code"; "test code"; "interface signatures"; "build files"; "recorded test output";
    "documentation comments of interfaces"; "other comments"; "paths"; "argument names and JSON structure";
    "JSON escaping of file text"; "text to find, in edits"; "shell commands without their paths";
    "messages and reasoning summaries"; "hidden reasoning"; "not accounted" ]

let ends path suffixes = List.exists (fun suffix -> Filename.check_suffix path suffix) suffixes
let contains text sub =
  let n = String.length sub and m = String.length text in
  let rec at i = i + n <= m && (String.sub text i n = sub || at (i + 1)) in
  at 0

(* The kind of file a path names. *)
let file_kind path =
  let base = Filename.basename path in
  if base = "dune" || base = "dune-project" then `Build
  else if ends path [ ".expected" ] then `Recorded
  else if contains path "/test" || contains base "_test." || contains base "Test." then `Test
  else if ends path [ ".mli"; ".rei" ] then `Interface
  else `Implementation

(* The text inside comments, not nested. *)
let comments path text =
  let opening, closing = if ends path [ ".re"; ".rei" ] then ("/*", "*/") else ("(*", "*)") in
  let n = String.length text in
  let find sub from =
    let rec at i = if i + 2 > n then None else if String.sub text i 2 = sub then Some i else at (i + 1) in
    at from
  in
  let rec spans from found =
    match find opening from with
    | None -> found
    | Some start -> (
        match find closing (start + 2) with
        | None -> found
        | Some stop -> spans (stop + 2) (String.sub text start (stop + 2 - start) :: found))
  in
  spans 0 []

(* The words of a shell command that are paths: unquoted, with a slash. A
   command substitution belongs to the word it is in. *)
let paths command =
  let n = String.length command in
  let words = ref [] and word = Buffer.create 64 and depth = ref 0 and quote = ref None and quoted = ref false in
  let flush () =
    if Buffer.length word > 0 then words := (Buffer.contents word, !quoted) :: !words;
    Buffer.clear word;
    quoted := false
  in
  for i = 0 to n - 1 do
    let c = command.[i] in
    match !quote with
    | Some q ->
        Buffer.add_char word c;
        if c = q then quote := None
    | None ->
        if c = '\'' || c = '"' then (
          if !depth = 0 then quoted := true;
          quote := Some c;
          Buffer.add_char word c)
        else if c = '(' && i > 0 && command.[i - 1] = '$' then (incr depth; Buffer.add_char word c)
        else if c = ')' && !depth > 0 then (decr depth; Buffer.add_char word c)
        else if !depth = 0 && (c = ' ' || c = '\n' || c = '\t' || c = ';' || c = '|' || c = '&' || c = '<' || c = '>')
        then flush ()
        else Buffer.add_char word c
  done;
  flush ();
  List.filter_map (fun (w, was_quoted) -> if (not was_quoted) && String.contains w '/' then Some w else None) !words

let budget ranks path =
  let tally = Hashtbl.create 16 in
  let add key n = Hashtbl.replace tally key (n + Option.value ~default:0 (Hashtbl.find_opt tally key)) in
  let tokens = count ranks in
  let json value = Yojson.Safe.to_string value in
  let reported = ref 0 and calls = ref 0 in
  let text_of fields name = match List.assoc_opt name fields with Some (`String s) -> s | _ -> "" in
  In_channel.with_open_bin path (fun channel ->
      let rec read () =
        match In_channel.input_line channel with
        | None -> ()
        | Some "" -> read ()
        | Some line ->
            (match Yojson.Safe.from_string line with
             | `Assoc message ->
                 (match List.assoc_opt "output" message with Some (`Int n) -> reported := !reported + n | _ -> ());
                 (match List.assoc_opt "reasoning" message with Some (`Int n) -> add "hidden reasoning" n | _ -> ());
                 (match List.assoc_opt "parts" message with
                  | Some (`List parts) ->
                      List.iter (fun part ->
                          match part with
                          | `Assoc fields when List.mem_assoc "call" fields ->
                              incr calls;
                              let name = text_of fields "call" in
                              let arguments = match List.assoc_opt "arguments" fields with Some (`Assoc a) -> a | _ -> [] in
                              let whole = tokens (json (`Assoc arguments)) in
                              let accounted = ref 0 in
                              let file_text which target text =
                                let raw = tokens text and escaped = tokens (json (`String text)) - 2 in
                                add "JSON escaping of file text" (max 0 (escaped - raw));
                                accounted := !accounted + escaped;
                                if which = `Old then add "text to find, in edits" raw
                                else
                                  let kind = file_kind target in
                                  let inside = List.fold_left (fun sum c -> sum + tokens c) 0 (comments target text) in
                                  let inside = min inside raw in
                                  (match kind with
                                   | `Interface -> add "documentation comments of interfaces" inside
                                   | _ -> add "other comments" inside);
                                  add
                                    (match kind with
                                     | `Build -> "build files"
                                     | `Recorded -> "recorded test output"
                                     | `Test -> "test code"
                                     | `Interface -> "interface signatures"
                                     | `Implementation -> "implementation code")
                                    (raw - inside)
                              in
                              let path_field () =
                                let target = text_of arguments "path" in
                                let n = tokens target in
                                add "paths" n;
                                accounted := !accounted + n;
                                target
                              in
                              (match name with
                               | "write" ->
                                   let target = path_field () in
                                   file_text `New target (text_of arguments "content")
                               | "edit" ->
                                   let target = path_field () in
                                   (match List.assoc_opt "edits" arguments with
                                    | Some (`List edits) ->
                                        List.iter (function
                                            | `Assoc edit ->
                                                file_text `Old target (text_of edit "oldText");
                                                file_text `New target (text_of edit "newText")
                                            | _ -> ())
                                          edits
                                    | _ -> ())
                               | "read" -> ignore (path_field ())
                               | "bash" ->
                                   let command = text_of arguments "command" in
                                   let in_paths = List.fold_left (fun sum p -> sum + tokens p) 0 (paths command) in
                                   let all = tokens command in
                                   let in_paths = min in_paths all in
                                   add "paths" in_paths;
                                   add "shell commands without their paths" (all - in_paths);
                                   accounted := !accounted + tokens (json (`String command)) - 2
                               | _ -> ());
                              add "argument names and JSON structure" (max 0 (whole - !accounted))
                          | `Assoc fields ->
                              add "messages and reasoning summaries"
                                (tokens (text_of fields "text") + tokens (text_of fields "thinking"))
                          | _ -> ())
                        parts
                  | _ -> ())
             | _ -> ());
            read ()
      in
      read ());
  let counted = Hashtbl.fold (fun _ n sum -> sum + n) tally 0 in
  add "not accounted" (!reported - counted);
  (!reported, !calls, List.map (fun key -> (key, Option.value ~default:0 (Hashtbl.find_opt tally key))) categories)

(* What the same thing costs written two ways, and which operators are one
   token: the answers differ from one vocabulary to the next. *)
let dictionary ranks =
  let tokens = count ranks in
  let operators =
    [ ">>="; ">>|"; ">|="; ">>"; "<<"; "<$>"; "<*>"; "<|>"; "<&>"; ">=>"; "|>"; "@@"; "%"; "%>"; "<%"; "|?";
      "||>"; "=~"; "--"; "++"; "**"; "^^"; "<>"; "==>"; "-->"; "@"; "^"; "$"; "//"; "/."; "+."; "*."; "&&&";
      "|||"; "<--"; ":="; "!="; "=="; "|-"; ">>>"; "<<<"; "+>"; "<+"; "~>"; "<~" ]
  in
  let cost op = tokens ("a " ^ op ^ " b") - 2 in
  List.iter (fun n ->
      let these = List.filter (fun op -> (if n = 3 then cost op >= 3 else cost op = n)) operators in
      Printf.printf "%s as an infix operator: %s\n"
        (match n with 1 -> "One token" | 2 -> "Two tokens" | _ -> "Three or more")
        (String.concat " " these))
    [ 1; 2; 3 ];
  print_newline ();
  List.iter (fun words ->
      Printf.printf "%s\n"
        (String.concat "  " (List.map (fun w -> Printf.sprintf "%s %d" w (tokens (" " ^ w))) words)))
    [ [ "request"; "req"; "r"; "handler"; "h"; "location" ];
      [ "lifetime"; "redirect_to"; "auth_state_to_json"; "with_dream_middleware" ];
      [ "let*"; "let+"; "let%lwt"; "!!x"; "a.%{b}" ] ];
  print_newline ();
  Printf.printf "%5s %5s  %s\n" "long" "short" "form";
  List.iter (fun (label, long, short) ->
      Printf.printf "%5d %5d  %s: %s\n" (tokens long) (tokens short) label short)
    [ ("function", "fun x -> match x with A -> 1 | B -> 2", "function A -> 1 | B -> 2");
      ("no lambda", "List.iter (fun x -> f x) xs", "List.iter f xs");
      ("punning", "{ id = id; role = role }", "{ id; role }");
      ("label punning", "f ~status:status ~path:path", "f ~status ~path");
      ("infix bind", "Lwt.bind (f x) (fun y -> g y)", "f x >>= g");
      ("binding operator", "match find id with Error e -> Error e | Ok user -> check user", "let* user = find id in check user");
      ("record update", "{ routes = t.routes; port = t.port; items = x :: t.items }", "{ t with items = x :: t.items }");
      ("or-pattern", "| exception A _ -> d | exception B _ -> d", "with A _ | B _ -> d");
      ("open", "Dream.get p (fun r -> Dream.html (Dream.param r \"x\"))", "get p (fun r -> html (param r \"x\"))");
      ("deriver",
       "let to_json u = `Assoc [ \"id\", `String u.id; \"role\", `String u.role ]",
       "[@@deriving json]");
      ("application", "f(x, y)", "f x y");
      ("nested application", "f(g(x), h(y))", "f (g x) (h y)") ]

let usage =
  {|Usage: ocai tokens [FILE...]
       ocai tokens --pieces [FILE]
       ocai tokens --session [--json] SENT.jsonl...
       ocai tokens --dictionary
       ocai tokens --fetch

Counts the tokens of files, or of standard input without a file or with -.
--session prints where the output tokens of a session went, from the sent.jsonl
that the trial archive keeps: code by kind, comments, paths, the JSON around
tool arguments, text to find, commands.
--pieces prints the pieces the text is split into before bytes are merged.
--dictionary prints which operators are one token and what OCaml forms cost.
--fetch downloads the vocabulary (o200k_base) to the cache; OCAI_VOCABULARY
names another file in the same format.|}

let () =
  match List.tl (Array.to_list Sys.argv) with
  | [ ("-h" | "--help" | "help") ] -> print_endline usage
  | [ "--fetch" ] -> fetch ()
  | [ "--dictionary" ] -> dictionary (load (vocabulary_path ()))
  | "--pieces" :: rest ->
      let text =
        match rest with
        | [] | [ "-" ] -> In_channel.input_all stdin
        | [ file ] -> In_channel.with_open_bin file In_channel.input_all
        | _ -> prerr_endline usage; exit 2
      in
      let rec go i =
        if i < String.length text then (
          let e = piece text i in
          Printf.printf "%S\n" (String.sub text i (e - i));
          go e)
      in
      go 0
  | "--session" :: rest ->
      let as_json = List.mem "--json" rest in
      let files = List.filter (fun a -> a <> "--json") rest in
      if files = [] then (prerr_endline usage; exit 2);
      let ranks = load (vocabulary_path ()) in
      List.iter (fun file ->
          let reported, calls, rows = budget ranks file in
          if as_json then
            print_endline
              (Yojson.Safe.to_string
                 (`Assoc
                    [ ("file", `String file); ("reported", `Int reported); ("calls", `Int calls);
                      ("tokens", `Assoc (List.map (fun (key, n) -> (key, `Int n)) rows)) ]))
          else (
            Printf.printf "%s: %d output tokens reported, %d tool calls\n" file reported calls;
            List.iter (fun (key, n) ->
                Printf.printf "  %6d  %5.1f%%  %s\n" n
                  (if reported = 0 then 0. else 100. *. float_of_int n /. float_of_int reported) key)
              rows))
        files
  | args when List.exists (fun a -> String.length a > 1 && a.[0] = '-') args -> prerr_endline usage; exit 2
  | files ->
      let ranks = load (vocabulary_path ()) in
      let read file = if file = "-" then In_channel.input_all stdin else In_channel.with_open_bin file In_channel.input_all in
      (match files with
       | [] -> Printf.printf "%d\n" (count ranks (In_channel.input_all stdin))
       | [ file ] -> Printf.printf "%d\n" (count ranks (read file))
       | files ->
           let total =
             List.fold_left (fun total file ->
                 let n = count ranks (read file) in
                 Printf.printf "%7d  %s\n" n file;
                 total + n)
               0 files
           in
           Printf.printf "%7d  total\n" total)
