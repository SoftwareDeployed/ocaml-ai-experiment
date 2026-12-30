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
   punctuation, line breaks, other white space. Its pattern is

     [^\r\n\p{L}\p{N}]?[\p{Lu}\p{Lt}\p{Lm}\p{Lo}\p{M}]*[\p{Ll}\p{Lm}\p{Lo}\p{M}]+(?i:'s|'t|'re|'ve|'m|'ll|'d)?
     |[^\r\n\p{L}\p{N}]?[\p{Lu}\p{Lt}\p{Lm}\p{Lo}\p{M}]+[\p{Ll}\p{Lm}\p{Lo}\p{M}]*(?i:'s|'t|'re|'ve|'m|'ll|'d)?
     |\p{N}{1,3}| ?[^\s\p{L}\p{N}]+[\r\n/]*|\s*[\r\n]+|\s+(?!\S)|\s+

   so what matters about a character is which of these classes it is in. *)

type kind = Upper | Lower | Letter | Mark | Digit | Space | Newline | Other

(* The classes of the characters from U+0080 on, as runs: a length, 1 if it
   is left out, and a letter. u is an upper-case or title-case letter, l a
   lower-case one, x a letter without case, m a mark, d a number, o anything
   else; A and a are runs in which upper and lower case alternate, beginning
   with upper or with lower. Printed by `ocai tokens --classes` from
   UnicodeData.txt of the Unicode Character Database, version 16.0.0. *)
let classes =
  "42ox7o2dol3odxo3do23uo7u24lo8l55A2l15A2l46A2u4a3l2u3a2ul3u2l4ul2ul3u3l2ul2u5a2u2a2l2A2ul3u3a2u2l\
   xu3l4x2ul2ul2u16a2l17A2l2u3a3u58a7l2ul2u2l2A4u8a69lx27l18x4o12x14o5x7oxox17o112m4Axo2A2ox3lou6ou\
   o3uouo2ul17uo9u35lu2l3u3l23A5l2Ao2A2u2l51u48l34Ao7m54A2u12a2l96Ao38u2ox6o41l8o45momo2mo2mom8o27x\
   4o4x29o11m5o43x21m10d4o2xm99xox7m2o6m2x2mo4m2x10d3x2ox16oxm30x27m2o89x11mx14o10d33x9m2x4ox2om2o2\
   2x4mx9mx3mx5m18o25x3m4o11x5o24xo6x8o9m42x24mo33m54x3mx18mx7m10x2m2o10do16x3mo8x2o2x2o22xo7xox3o4\
   x2omx7m2o2m2o3mx8om4o2xo3x2m2o10d2x2o6d2oxom2o3mo6x4o2x2o22xo7xo2xo2xo2x2omo5m4o2m2o3m3om7o4xox7\
   o10d2m3xm11o3mo9xo3xo22xo7xo2xo5x2omx8mo3mo3m2ox15o2x2m2o10d9ox6mo3mo8x2o2x2o22xo7xo2xo5x2omx7m2\
   o2m2o3m7o3m4o2xo3x2m2o10dox6d10omxo6x3o3xo4x3o2xoxo2x3o2x3o3x3o12x4o5m3o3mo4m2ox6om14o13d13o5m8x\
   o3xo23xo16x2omx7mo3mo4m7o2mo3x2ox2o2x2m2o10d8o7dox3mo8xo3xo23xo10xo5x2omx7mo3mo4m7o2m6o2xo2x2m2o\
   10do2xm12o4m9xo3xo41x2mx7mo3mo4mx5o3xm7d3x2m2o19do6xo3mo18x3o24xo9xox2o7x3om4o6momo8m6o10d2o2m13\
   o48xm2x7m5o7x8mo10d39o2xoxo5xo24xoxo10xm2x9mx2o5xoxo7mo10d2o4x32ox23o2m6o20domomom4o2m8xo36x4o20\
   mo2m5x11mo36m9om57o43x20mx10d6o6x4m4x3mx3m2x7m3x4m13x12mxm10d4m2o38uou5ou2o43lox3l329xo4x2o7xoxo\
   4x2o41xo4x2o33xo4x2o7xoxo4x2o15xo57xo4x2o67x2o3m9o20d3o16x16o86u2o6l3o620x2o17xo26x5o75x3o3d8x7o\
   18x4m9o19x3m11o18x2m12o13xo3xo2m12o52x32m3ox4oxm2o10d6o10d17o3mom10d6o89x7o5x2m34xmx5o70x10o31xo\
   12m4o12m10o10d30x2o5x11o44x4o26x6o11d37o23x5m4o53x10mo29m2om10d6o10d13ox8o31m49o5m47x17m8x3o10d1\
   7o9m12o3m30x13m2x10d44x14m12o36x20m8o10d3o3x10d36x2o9l2A5o43u2o3u16o3mo21m4xm6xm2x3mx5o44l63x13l\
   x34l37x64m149A9l97A9l8u6l2o6u2o8l8u8l8u6l2o6u2o8louououou8l8u14l2o8l8u8l8u8l8u5lo2l5uol3o3lo2l5u\
   3o4l2o2l4u4o8l5u5o3lo2l5u115odx2o6d5ox10d6o13x51o33m17ou4ou2ol3u2l3ulou3o5u6ouououo4uol4ul4xl2o2\
   l2u5ou4l4olo51d2A5d726o60d78o22d630o30d1132o48u48l2A3u2l6A4u2a2lu6l2x3u98a2l6o4A3m2A9od2o38lol5o\
   l2o56x7ox15om23x9o7xo7xo7xo7xo7xo7xo7xo7xo32m47ox469o2xd25o9d6mo5x2o3d2x4o86x2o2m2o3xo90xo4x5o43\
   xo94x3o4d10o32x48o16x32o10d30o8do15d32o10d39o15d320o6592x64o22157x67o46x2o269x3o16x10d2x20o46Ax4\
   mo10mox28A2x2m70x10d2m37o9x2o13A3l62Ax8l4A2u9ax2o4Ax3A3l20A5ul5u15a4u3a2ul2o2Aolo8a21o3x2A3xl7xm\
   3xm4xm23x5m4om3o6d10o52x12o2m50x18m10o10d6o18m6x3oxo2xm10d28x8m2o23x13m12o29x3o4m47x14m14ox10d6o\
   5xm10x10d5xo41x14m9o3xm8x2m2o10d6o23x3ox3m50xmx3m2x2m5x2mxmx24o3x2o11x5m2o3x2m10o6x2o6x2o6x9o7xo\
   7xo43lo4x9lx6o80l35x8mo2m2o10d6o11172x12o23x4o49x8452o366x2o106x38o7l12o5l5oxm10xo13xo5xoxo2xo2x\
   o108x33o363x18o64x2o54x40o12x4o16m16o16m64o5xo135x19o10d7o26u6o26l11o89x3o6x2o6x2o6x2o3x35o12xo2\
   6xo19xo2xo15x2o14x34o123x12o45d12o57d17o2d113om130o29x3o49x15om27d4o32x4d9o20xd8xd5o38x5m5o30x2o\
   36x4o8xo5d42o40u40l78x2o10d6o36u4o36l4o40x8o52x12o11uo15uo7uo2uo11lo15lo7lo2l3o52x12o311x9o22x10\
   o8x24o6xo42xo9x69o6x2oxo44xo2x3ox2o23x2o8d23x2o7d31x8o9d48o19xo2x5o5d22x6d4o26x70o56x4o2d2x16d2o\
   46dx3mo2m5o4m4xo3xo29x2o3m4om9d23o29x2do29x3d32o8xo28x2m4o5d16o54x10o22x2o8d19x5o8d18x23o7d80o73\
   x55o51u13o51l7o6d36x4m8o10d6o10d6x22u3o5mox22l218o31do42xo2m3o2x16o3x55o4m29x10dx8o22x11m4d27o18\
   x4m42o21x7d20o23x9o3m53x15m11o30dm2x2mx9o4m45x11m7om13o25x7o10d6o3m36x14mo10d4ox2mx8o35xm2ox9o3m\
   48x14m4x4o4mo2m10dxox4o20d11o18xo25x12m6om2xm62o7xoxo4xo15xo10x7o47x12m5o10d6o4mo8x2o2x2o22xo7xo\
   2xo5xo2mx7m2o2m2o3m2ox6om5o5x2m2o7m3o5m11o10xox2oxo38xox9mom2omo4mo5mxmx13o2m29o53x18m4x5o10d4om\
   3x30o48x20m2xox8o10d166o47x7m2o9m23o4x2m34o48x17m3ox11o10d38o43x13mx7o10d6o20d28o27x2o15m4o12d4o\
   7x185o44x15m101o32u32l19d12o8x2ox2o8xo2xo24x6mo2m2o4mxmx2m12o10d70o8x2o39x7m2o7mxoxm27ox10m40x7m\
   x4m8om8ox11m46x16m3ox18o73x199o33x15o10d6o9xo37x8mo8mx15o29d5o30x2o22mo14m73o7xo2xo38x6m3omo2mo7\
   mxm8o10d6o6xo2xo32x5mo2mo5mx7o10d310o19x4m9o2mxm13xo34x7m3o5m13o10dm85ox15o21d43o922x102o111d17o\
   196x2636o97x15o1072x16om6x15m10o3995x5o583x6841o30x18m10d1734o569x7o31xo10d6o79xo10d6o30x2o5m11o\
   48x7m9o4x12o10do7do21x5o19x432o45x3o10d198o32u32l23d105o75x4omx55m7o4m13x64o2xoxm11o2m14o6136x8o\
   1238x41o10x8935o4xo7xo2xo291x15ox29o3x2ox14o4x8o396x2308o107x5o13x3o9x7o10x3o2m4177o10d518o46m2o\
   23m542o5m3o6m8o8m2o7m30o4m148o3m123o20d12o20d108o25d135o26u26l26u7lo18l26u26luo2u2ou2o2u2o4uo8u4\
   lolo7lo11l26u26l2uo4u2o8uo7uo26l2uo4uo5uou3o7uo26l26u26l26u26l26u26l26u26l26u26l26u28l2o25uo25lo\
   6l25uo25lo6l25uo25lo6l25uo25lo6l25uo25lo6l2A2o50d512o55m4o50m8om14om22o5mo15m1104o10lx20l6o6l213\
   o7mo17m2o7mo2mo5m5o62x33om112o45x3o7m7x2o10d4ox321o30xm17o44x4m10d470o28x4m10d214o30x2mx10d485o7\
   xo4xo2xo15xo197x2o9d7m41o34u34l7mx4o10d791o59do3do4d76o45do15d194o4xo27xo2xox2oxo10xo4xoxox6ox4o\
   xoxoxo3xo2xox2oxoxoxoxoxo2xox2o4xo7xo4xo4xoxo10xo17x5o3xo5xo17x580o13d2787o10d1030o42720x32o4154\
   x6o222x2o5762x14o7473x15o622x2466o542x1506o4939x5o4192x712016o240m196112o"

let class_runs =
  lazy
    (let n = String.length classes in
     let rec read i cp starts letters =
       if i >= n then (Array.of_list (List.rev starts), Array.of_list (List.rev letters))
       else
         let rec digits k value =
           if k < n && classes.[k] >= '0' && classes.[k] <= '9' then digits (k + 1) ((value * 10) + Char.code classes.[k] - 48)
           else (k, value)
         in
         let k, length = digits i 0 in
         read (k + 1) (cp + if k = i then 1 else length) (cp :: starts) (classes.[k] :: letters)
     in
     read 0 0x80 [] [])

(* The code point at byte [i] and its width. A byte that is not UTF-8 counts
   as the replacement character, one byte wide. *)
let decode text i =
  let n = String.length text in
  let byte k = Char.code (String.unsafe_get text k) in
  let continues k = k < n && byte k land 0xC0 = 0x80 in
  let c = byte i in
  if c < 0x80 then (c, 1)
  else if c land 0xE0 = 0xC0 && continues (i + 1) then
    let cp = ((c land 0x1F) lsl 6) lor (byte (i + 1) land 0x3F) in
    if cp >= 0x80 then (cp, 2) else (0xFFFD, 1)
  else if c land 0xF0 = 0xE0 && continues (i + 1) && continues (i + 2) then
    let cp = ((c land 0x0F) lsl 12) lor ((byte (i + 1) land 0x3F) lsl 6) lor (byte (i + 2) land 0x3F) in
    if cp >= 0x800 && not (cp >= 0xD800 && cp <= 0xDFFF) then (cp, 3) else (0xFFFD, 1)
  else if c land 0xF8 = 0xF0 && continues (i + 1) && continues (i + 2) && continues (i + 3) then
    let cp =
      ((c land 0x07) lsl 18) lor ((byte (i + 1) land 0x3F) lsl 12)
      lor ((byte (i + 2) land 0x3F) lsl 6) lor (byte (i + 3) land 0x3F)
    in
    if cp >= 0x10000 && cp <= 0x10FFFF then (cp, 4) else (0xFFFD, 1)
  else (0xFFFD, 1)

let kind cp =
  if cp = 10 || cp = 13 then Newline
  else if cp = 32 || (cp >= 9 && cp <= 12) then Space
  else if cp < 0x80 then
    if cp >= 48 && cp <= 57 then Digit
    else if cp >= 65 && cp <= 90 then Upper
    else if cp >= 97 && cp <= 122 then Lower
    else Other
  else if cp = 0x85 || cp = 0xA0 || cp = 0x1680 || (cp >= 0x2000 && cp <= 0x200A) || cp = 0x2028 || cp = 0x2029
          || cp = 0x202F || cp = 0x205F || cp = 0x3000
  then Space
  else
    let starts, letters = Lazy.force class_runs in
    (* The last run that starts at or before the code point. *)
    let rec find low high = if low >= high then low else let mid = (low + high + 1) / 2 in if starts.(mid) <= cp then find mid high else find low (mid - 1) in
    let run = find 0 (Array.length starts - 1) in
    match letters.(run) with
    | 'u' -> Upper
    | 'l' -> Lower
    | 'x' -> Letter
    | 'm' -> Mark
    | 'd' -> Digit
    | 'A' -> if (cp - starts.(run)) land 1 = 0 then Upper else Lower
    | 'a' -> if (cp - starts.(run)) land 1 = 0 then Lower else Upper
    | _ -> Other

(* Print [classes] from UnicodeData.txt. *)
let print_classes file =
  let table = Bytes.make 0x110000 'o' in
  let letter = function
    | "Lu" | "Lt" -> 'u'
    | "Ll" -> 'l'
    | "Lm" | "Lo" -> 'x'
    | "Mn" | "Mc" | "Me" -> 'm'
    | "Nd" | "Nl" | "No" -> 'd'
    | _ -> 'o'
  in
  let first = ref 0 in
  In_channel.with_open_bin file (fun channel ->
      let rec read () =
        match In_channel.input_line channel with
        | None -> ()
        | Some line ->
            (match String.split_on_char ';' line with
             | code :: name :: category :: _ ->
                 let cp = int_of_string ("0x" ^ code) in
                 (* A large block is given by its first and last character. *)
                 if String.ends_with ~suffix:", First>" name then first := cp
                 else if String.ends_with ~suffix:", Last>" name then Bytes.fill table !first (cp - !first + 1) (letter category)
                 else Bytes.set table cp (letter category)
             | _ -> ());
            read ()
      in
      read ());
  let out = Buffer.create 16384 in
  let emit length letter =
    if length > 1 then Buffer.add_string out (string_of_int length);
    Buffer.add_char out letter
  in
  let rec go i =
    if i < 0x110000 then (
      let c = Bytes.get table i in
      let rec same k = if k < 0x110000 && Bytes.get table k = c then same (k + 1) else k in
      let stop = same i in
      if stop - i > 1 || (c <> 'u' && c <> 'l') then (emit (stop - i) c; go stop)
      else
        let other = function 'u' -> 'l' | _ -> 'u' in
        let rec alternate k expected = if k < 0x110000 && Bytes.get table k = expected then alternate (k + 1) (other expected) else k in
        let stop = alternate (i + 1) (other c) in
        (* The last of an alternating run may begin a run of its own case. *)
        let stop = if stop - i > 1 && stop < 0x110000 && Bytes.get table stop = Bytes.get table (stop - 1) then stop - 1 else stop in
        if stop - i = 1 then (emit 1 c; go stop) else (emit (stop - i) (if c = 'u' then 'A' else 'a'); go stop))
  in
  go 0x80;
  print_endline (Buffer.contents out)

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
  let upper kd = kd = Upper || kd = Letter || kd = Mark and lower kd = kd = Lower || kd = Letter || kd = Mark in
  let contraction e =
    if e < n && text.[e] = '\'' then
      let rest = String.lowercase_ascii (String.sub text (e + 1) (min 2 (n - e - 1))) in
      let starts prefix = String.starts_with ~prefix rest in
      if starts "s" || starts "t" || starts "m" || starts "d" then e + 2
      else if starts "re" || starts "ve" || starts "ll" then e + 3
      else if e + 2 < n && text.[e + 1] = '\xC5' && text.[e + 2] = '\xBF' then
        (* Without regard to case, an s is also the long s, U+017F. *)
        e + 3
      else e
    else e
  in
  (* A character that may come before a word: not a line break, letter or number. *)
  let lead k =
    match kind_at k with
    | Some ((Space | Other | Mark), width) -> Some (k + width)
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
      let e = run (fun kd -> kd = Other || kd = Mark) p in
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
   lowest rank, the leftmost of them first, until no union is in the
   vocabulary. The pairs that can be joined are kept in order of rank, so a
   long piece takes time in proportion to its length. *)
module Keys = Set.Make (Int)

let merged ranks text =
  if Hashtbl.mem ranks text then 1
  else
    let n = String.length text in
    (* A part begins at byte k; [next.(k)] is where the part after it begins. *)
    let next = Array.init (n + 1) (fun k -> k + 1) and before = Array.init (n + 1) (fun k -> k - 1) in
    let rank = Array.make (n + 1) max_int and keys = ref Keys.empty in
    let key k = (rank.(k) * (n + 1)) + k in
    (* Look up again what part k and the part after it would make. *)
    let look k =
      if rank.(k) <> max_int then keys := Keys.remove (key k) !keys;
      let after = next.(k) in
      rank.(k) <-
        (if after >= n then max_int
         else Option.value ~default:max_int (Hashtbl.find_opt ranks (String.sub text k (next.(after) - k))));
      if rank.(k) <> max_int then keys := Keys.add (key k) !keys
    in
    for k = 0 to n - 1 do look k done;
    let parts = ref n in
    let rec join () =
      match Keys.min_elt_opt !keys with
      | None -> ()
      | Some least ->
          let k = least mod (n + 1) in
          let after = next.(k) in
          if rank.(after) <> max_int then (keys := Keys.remove (key after) !keys; rank.(after) <- max_int);
          next.(k) <- next.(after);
          if next.(k) < n then before.(next.(k)) <- k;
          decr parts;
          look k;
          if before.(k) >= 0 then look before.(k);
          join ()
    in
    join ();
    !parts

let count ranks text =
  let n = String.length text in
  let rec go i total = if i >= n then total else let e = piece text i in go e (total + merged ranks (String.sub text i (e - i))) in
  go 0 0

(* What a session sent: sent.jsonl, one assistant message per line. *)

let categories =
  [ "implementation code"; "test code"; "interface signatures"; "build files"; "recorded test output";
    "documentation comments of interfaces"; "other comments"; "paths"; "argument names and JSON structure";
    "JSON escaping of file text"; "JSON escaping of commands"; "text to find, in edits";
    "shell commands without their paths"; "messages to the user"; "reasoning"; "not accounted" ]

let ends path suffixes = List.exists (fun suffix -> Filename.check_suffix path suffix) suffixes

let index_from text from sub =
  let n = String.length sub and m = String.length text in
  let rec at i = if i + n > m then None else if String.sub text i n = sub then Some i else at (i + 1) in
  at from

let contains text sub = index_from text 0 sub <> None

(* The kind of file a path names. A test is a file in a directory whose name
   begins with test or ends with _test, or a file named so. *)
let file_kind path =
  let base = Filename.basename path in
  let parts = String.split_on_char '/' path in
  let directories = List.filteri (fun i _ -> i < List.length parts - 1) parts in
  let test_directory name =
    String.starts_with ~prefix:"test" name || String.ends_with ~suffix:"_test" name || String.ends_with ~suffix:"-test" name
  in
  if base = "dune" || base = "dune-project" then `Build
  else if ends path [ ".expected" ] then `Recorded
  else if List.exists test_directory directories || contains base "_test." || contains base "Test." then `Test
  else if ends path [ ".mli"; ".rei" ] then `Interface
  else `Implementation

(* The text inside comments, not nested. *)
let comments path text =
  let opening, closing = if ends path [ ".re"; ".rei" ] then ("/*", "*/") else ("(*", "*)") in
  let rec spans from found =
    match index_from text from opening with
    | None -> found
    | Some start -> (
        match index_from text (start + 2) closing with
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

(* The lines of a command, with those given to ./ocai put sorted into what
   they are: the address of a change, text to find, the line between it and
   its replacement, or text for a file. Text that the shell writes to a file,
   as in cat > FILE <<'EOF', is text for that file too. *)
type line = Shell of string | Address of string | Find of string | Between of string | Fresh of string * string

let put_lines command =
  let is_name c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c = '_' in
  (* The word that ends a text that begins on this line, and where the text
     goes: to ./ocai put, to a file, or to another program. *)
  let ending line =
    match index_from line 0 "<<" with
    | Some here when here + 2 < String.length line && line.[here + 2] <> '<' ->
        let n = String.length line in
        let i = here + 2 in
        let i = if i < n && line.[i] = '-' then i + 1 else i in
        let i = if i < n && (line.[i] = '\'' || line.[i] = '"') then i + 1 else i in
        let rec stop k = if k < n && is_name line.[k] then stop (k + 1) else k in
        if stop i = i then None
        else
          let word = String.sub line i (stop i - i) in
          if contains line "ocai put" then Some (word, `Put)
          else
            (* The file a redirection or tee names. *)
            let words = List.filter (( <> ) "") (String.split_on_char ' ' line) in
            let rec target = function
              | (">" | ">>" | "tee") :: path :: _ when path <> "-a" && not (String.starts_with ~prefix:"<<" path) -> Some path
              | "tee" :: "-a" :: path :: _ -> Some path
              | word :: rest ->
                  let n = String.length word in
                  if n > 2 && String.sub word 0 2 = ">>" then Some (String.sub word 2 (n - 2))
                  else if n > 1 && word.[0] = '>' && word.[1] <> '&' then Some (String.sub word 1 (n - 1))
                  else target rest
              | [] -> None
            in
            Some (word, match target words with Some path -> `File path | None -> `Other)
    | _ -> None
  in
  let expand variables raw =
    let n = String.length raw and out = Buffer.create 64 in
    let rec go i =
      if i < n then
        if raw.[i] = '$' then (
          let braces = i + 1 < n && raw.[i + 1] = '{' in
          let start = if braces then i + 2 else i + 1 in
          let rec stop k = if k < n && is_name raw.[k] then stop (k + 1) else k in
          let e = stop start in
          Buffer.add_string out (Option.value ~default:"" (List.assoc_opt (String.sub raw start (e - start)) variables));
          go (if braces && e < n then e + 1 else e))
        else (Buffer.add_char out raw.[i]; go (i + 1))
    in
    go 0;
    Buffer.contents out
  in
  let rec outside found = function
    | [] -> List.rev found
    | line :: rest -> (
        match ending line with
        | Some (word, `Put) -> inside word [] None (Shell line :: found) rest
        | Some (word, `File path) -> written word path (Shell line :: found) rest
        | Some (word, `Other) -> passed word (Shell line :: found) rest
        | None -> outside (Shell line :: found) rest)
  and written word path found = function
    | [] -> List.rev found
    | line :: rest when String.trim line = word -> outside (Shell line :: found) rest
    | line :: rest -> written word path (Fresh (path, line) :: found) rest
  and passed word found = function
    | [] -> List.rev found
    | line :: rest when String.trim line = word -> outside (Shell line :: found) rest
    | line :: rest -> passed word (Shell line :: found) rest
  and inside word variables section found = function
    | [] -> List.rev found
    | line :: rest when String.trim line = word -> outside (Shell line :: found) rest
    | line :: rest when String.starts_with ~prefix:"== " line ->
        let words = List.filter (( <> ) "") (String.split_on_char ' ' (String.sub line 3 (String.length line - 3))) in
        let path = match words with raw :: _ -> expand variables raw | [] -> "" in
        let finding = match words with [ _; "~" ] -> true | _ -> false in
        inside word variables (Some (path, finding)) (Address line :: found) rest
    | line :: rest -> (
        match section with
        | None ->
            let variables =
              match String.index_opt line '=' with
              | Some at ->
                  (String.trim (String.sub line 0 at), String.trim (String.sub line (at + 1) (String.length line - at - 1)))
                  :: variables
              | None -> variables
            in
            inside word variables section (Address line :: found) rest
        | Some (path, true) when line = "==>" -> inside word variables (Some (path, false)) (Between line :: found) rest
        | Some (_, true) -> inside word variables section (Find line :: found) rest
        | Some (path, false) -> inside word variables section (Fresh (path, line) :: found) rest)
  in
  outside [] (String.split_on_char '\n' command)

(* A place in the arguments of a call. *)
type step = Key of string | Index of int

let rec text_at (json : Yojson.Safe.t) steps =
  match (json, steps) with
  | `String text, [] -> text
  | `Assoc fields, Key key :: rest -> (match List.assoc_opt key fields with Some value -> text_at value rest | None -> "")
  | `List items, Index i :: rest -> (match List.nth_opt items i with Some value -> text_at value rest | None -> "")
  | _ -> ""

let rec blank (json : Yojson.Safe.t) steps : Yojson.Safe.t =
  match (json, steps) with
  | `String _, [] -> `String ""
  | `Assoc fields, Key key :: rest -> `Assoc (List.map (fun (name, value) -> (name, if name = key then blank value rest else value)) fields)
  | `List items, Index i :: rest -> `List (List.mapi (fun j value -> if j = i then blank value rest else value) items)
  | other, _ -> other

let budget ranks path =
  let tally = Hashtbl.create 16 in
  let add key n = Hashtbl.replace tally key (n + Option.value ~default:0 (Hashtbl.find_opt tally key)) in
  let tokens = count ranks in
  let reported = ref 0 and calls = ref 0 in
  (* The tokens of the text of a file, [body] of them once the JSON escaping is taken off. *)
  let file_text target text body =
    let inside = min body (List.fold_left (fun sum comment -> sum + tokens comment) 0 (comments target text)) in
    let kind = file_kind target in
    add (match kind with `Interface -> "documentation comments of interfaces" | _ -> "other comments") inside;
    add
      (match kind with
       | `Build -> "build files"
       | `Recorded -> "recorded test output"
       | `Test -> "test code"
       | `Interface -> "interface signatures"
       | `Implementation -> "implementation code")
      (body - inside)
  in
  let call name (arguments : Yojson.Safe.t) =
    let whole = tokens (Yojson.Safe.to_string arguments) in
    (* What a text of the arguments costs as sent: the tokens of the
       arguments less their tokens without it. The texts are taken out one
       after another, so what they cost and what is left add up to the whole. *)
    let left = ref arguments and at = ref whole in
    let take steps =
      let text = text_at !left steps in
      left := blank !left steps;
      let now = min !at (tokens (Yojson.Safe.to_string !left)) in
      let cost = !at - now in
      at := now;
      (text, cost)
    in
    let path_field () =
      let target, cost = take [ Key "path" ] in
      add "paths" cost;
      target
    in
    (* The text of a file in a call: as sent it costs [cost], escaping included. *)
    let sent_text target steps =
      let text, cost = take steps in
      let body = min cost (tokens text) in
      add "JSON escaping of file text" (cost - body);
      file_text target text body
    in
    (match name with
     | "write" ->
         let target = text_at arguments [ Key "path" ] in
         sent_text target [ Key "content" ];
         ignore (path_field ())
     | "edit" ->
         let target = text_at arguments [ Key "path" ] in
         let edits = match arguments with `Assoc fields -> (match List.assoc_opt "edits" fields with Some (`List edits) -> List.length edits | _ -> 0) | _ -> 0 in
         for i = 0 to edits - 1 do
           let old, cost = take [ Key "edits"; Index i; Key "oldText" ] in
           let body = min cost (tokens old) in
           add "JSON escaping of file text" (cost - body);
           add "text to find, in edits" body;
           sent_text target [ Key "edits"; Index i; Key "newText" ]
         done;
         ignore (path_field ())
     | "read" -> ignore (path_field ())
     | "bash" | "put" ->
         (* The tool put of the pi extension takes as its argument the text
            that a shell command gives to ./ocai put. It is sorted the same
            way: as the lines between the two that such a command adds. *)
         let tool = name = "put" in
         let command, cost = take [ Key (if tool then "changes" else "command") ] in
         let body = min cost (tokens command) in
         let lines =
           if not tool then put_lines command
           else
             match put_lines ("./ocai put <<'OCAI_PUT_ENDS'\n" ^ command ^ "\nOCAI_PUT_ENDS") with
             | Shell _ :: rest -> (
                 match List.rev rest with Shell "OCAI_PUT_ENDS" :: inside -> List.rev inside | _ -> rest)
             | lines -> lines
         in
         (* The escaping of a command that carries the text of files is mostly of that text. *)
         let puts = List.exists (function Shell _ -> false | _ -> true) lines in
         add (if puts then "JSON escaping of file text" else "JSON escaping of commands") (cost - body);
         (* Each line by what it is. Lines are counted apart, which a line break allows. *)
         let shell = Buffer.create 256 and find = Buffer.create 64 and counted = ref 0 in
         let count_as key text = let n = tokens text in add key n; counted := !counted + n in
         let fresh = ref None in
         let close () =
           match !fresh with
           | Some (target, text) ->
               let text = Buffer.contents text in
               let n = tokens text in
               file_text target text n;
               counted := !counted + n;
               fresh := None
           | None -> ()
         in
         List.iter (fun line ->
             (match (line, !fresh) with
              | Fresh (target, _), Some (current, _) when target = current -> ()
              | _ -> close ());
             match line with
             | Shell text -> Buffer.add_string shell text; Buffer.add_char shell '\n'
             | Address text -> count_as "paths" (text ^ "\n")
             | Between text -> count_as "argument names and JSON structure" (text ^ "\n")
             | Find text -> Buffer.add_string find text; Buffer.add_char find '\n'
             | Fresh (target, text) ->
                 let buffer = match !fresh with Some (_, buffer) -> buffer | None -> let b = Buffer.create 256 in fresh := Some (target, b); b in
                 Buffer.add_string buffer text;
                 Buffer.add_char buffer '\n')
           lines;
         close ();
         if Buffer.length find > 0 then count_as "text to find, in edits" (Buffer.contents find);
         let shell = Buffer.contents shell in
         let in_paths = List.fold_left (fun sum word -> sum + tokens word) 0 (paths shell) in
         (* What is left of the command is the shell's. *)
         let rest = max 0 (body - !counted) in
         let in_paths = min in_paths rest in
         add "paths" in_paths;
         add "shell commands without their paths" (rest - in_paths)
     | _ -> ());
    add "argument names and JSON structure" !at
  in
  In_channel.with_open_bin path (fun channel ->
      let rec read () =
        match In_channel.input_line channel with
        | None -> ()
        | Some "" -> read ()
        | Some line ->
            (match Yojson.Safe.from_string line with
             | `Assoc message ->
                 (match List.assoc_opt "output" message with Some (`Int n) -> reported := !reported + n | _ -> ());
                 (* Reasoning is reported as a number of tokens, shown as text, or
                    both, and the text may be a summary. It counts once: the larger. *)
                 let shown = ref 0 in
                 (match List.assoc_opt "parts" message with
                  | Some (`List parts) ->
                      List.iter (fun (part : Yojson.Safe.t) ->
                          match part with
                          | `Assoc fields when List.mem_assoc "call" fields ->
                              incr calls;
                              call (text_at part [ Key "call" ])
                                (match List.assoc_opt "arguments" fields with Some (`Assoc _ as arguments) -> arguments | _ -> `Assoc [])
                          | `Assoc _ ->
                              add "messages to the user" (tokens (text_at part [ Key "text" ]));
                              shown := !shown + tokens (text_at part [ Key "thinking" ])
                          | _ -> ())
                        parts
                  | _ -> ());
                 add "reasoning" (max !shown (match List.assoc_opt "reasoning" message with Some (`Int n) -> n | _ -> 0))
             | _ -> ());
            read ()
      in
      read ());
  let counted = Hashtbl.fold (fun _ n sum -> sum + n) tally 0 in
  add "not accounted" (!reported - counted);
  (!reported, !calls, List.map (fun key -> (key, Option.value ~default:0 (Hashtbl.find_opt tally key))) categories)

(* What the shell commands of a session were for: each simple command of a
   call by the program it runs. The text given to ./ocai put is not a
   command and is left out. *)
let purposes =
  [ "looking at files"; "./ocai lookups"; "./ocai put"; "dune"; "formatters"; "git"; "names for paths"; "other" ]

let purpose text =
  let words =
    String.map (fun c -> if c = '\t' || c = '\n' then ' ' else c) text |> String.split_on_char ' ' |> List.filter (( <> ) "")
  in
  let assignment word =
    match String.index_opt word '=' with
    | Some at when at > 0 -> String.for_all (fun c -> (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c = '_') (String.sub word 0 at)
    | _ -> false
  in
  let rec program = function word :: rest when assignment word -> program rest | rest -> rest in
  match program words with
  | [] -> if words = [] then "other" else "names for paths"
  | ("./ocai" | "ocai") :: "put" :: _ -> "./ocai put"
  | ("./ocai" | "ocai") :: _ -> "./ocai lookups"
  | "dune" :: _ -> "dune"
  | ("refmt" | "ocamlformat") :: _ -> "formatters"
  | "git" :: _ -> "git"
  | word :: _
    when List.mem word
           [ "rg"; "grep"; "head"; "tail"; "sed"; "awk"; "cat"; "ls"; "find"; "wc"; "cut"; "sort"; "uniq"; "tr"; "nl"; "tree";
             "ocamlfind"; "opam"; "xargs"; "file"; "stat"; "diff"; "cmp"; "od" ] ->
      "looking at files"
  | _ -> "other"

(* The simple commands of a shell command: split at ; | & and line breaks
   that are not inside quotes or a command substitution. *)
let simple_commands command =
  let n = String.length command in
  let found = ref [] and current = Buffer.create 64 and quote = ref None and depth = ref 0 in
  let flush () =
    if String.trim (Buffer.contents current) <> "" then found := Buffer.contents current :: !found;
    Buffer.clear current
  in
  for i = 0 to n - 1 do
    let c = command.[i] in
    match !quote with
    | Some q ->
        Buffer.add_char current c;
        if c = q then quote := None
    | None ->
        if c = '\'' || c = '"' then (quote := Some c; Buffer.add_char current c)
        else if c = '(' && i > 0 && command.[i - 1] = '$' then (incr depth; Buffer.add_char current c)
        else if c = ')' && !depth > 0 then (decr depth; Buffer.add_char current c)
        else if c = '&' && ((i > 0 && command.[i - 1] = '>') || (i + 1 < n && command.[i + 1] = '>')) then
          (* A redirection such as 2>&1, not the end of a command. *)
          Buffer.add_char current c
        else if !depth = 0 && (c = ';' || c = '|' || c = '&' || c = '\n') then flush ()
        else Buffer.add_char current c
  done;
  flush ();
  List.rev !found

let commands ranks path =
  let tally = Hashtbl.create 8 in
  let add key n = Hashtbl.replace tally key (n + Option.value ~default:0 (Hashtbl.find_opt tally key)) in
  let reported = ref 0 and calls = ref 0 in
  In_channel.with_open_bin path (fun channel ->
      let rec read () =
        match In_channel.input_line channel with
        | None -> ()
        | Some "" -> read ()
        | Some line ->
            (match Yojson.Safe.from_string line with
             | `Assoc message as json ->
                 (match List.assoc_opt "output" message with Some (`Int n) -> reported := !reported + n | _ -> ());
                 (match List.assoc_opt "parts" message with
                  | Some (`List parts) ->
                      List.iter (fun (part : Yojson.Safe.t) ->
                          if text_at part [ Key "call" ] = "bash" then (
                            incr calls;
                            let shell =
                              put_lines (text_at part [ Key "arguments"; Key "command" ])
                              |> List.filter_map (function Shell text -> Some text | _ -> None)
                              |> String.concat "\n"
                            in
                            List.iter (fun simple -> add (purpose simple) (count ranks simple)) (simple_commands shell)))
                        parts
                  | _ -> ());
                 ignore json
             | _ -> ());
            read ()
      in
      read ());
  (!reported, !calls, List.map (fun key -> (key, Option.value ~default:0 (Hashtbl.find_opt tally key))) purposes)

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
      ("nested application", "f(g(x), h(y))", "f (g x) (h y)");
      ("inference", "let add (x : int) (y : int) : int = x + y", "let add x y = x + y");
      ("include, which passes on the rest of the module too",
       "let create = Hashtbl.create\nlet find_opt = Hashtbl.find_opt\nlet replace = Hashtbl.replace", "include Hashtbl");
      ("polymorphic variant",
       "type status = Active | Suspended\nlet show = function Active -> \"active\" | Suspended -> \"suspended\"",
       "let show = function `Active -> \"active\" | `Suspended -> \"suspended\"");
      ("pattern in the parameter", "let label user = let { id; role } = user in id ^ \":\" ^ role",
       "let label { id; role } = id ^ \":\" ^ role");
      ("function as a value", "List.map (fun user -> Some user) users", "List.map Option.some users");
      ("operator as a function", "List.map (fun x -> x * 2) xs", "List.map (( * ) 2) xs");
      ("pipeline", "to_string (to_json (of_json (of_string text)))", "text |> of_string |> of_json |> to_json |> to_string");
      ("guard", "| Some user -> if user.role = role then handler user else forbidden",
       "| Some user when user.role = role -> handler user | Some _ -> forbidden");
      ("quoted string, in a JSON argument", "\\\"{\\\\\\\"id\\\\\\\":1}\\\"", "{|{\\\"id\\\":1}|}") ]

(* What a shorthand could save in the sources of a project: the module
   prefixes they write, with what opening each module would save, and the
   lines they write most often. A shorthand earns its definition only where
   something is written many times, and this says where that is. *)

(* The text with the inside of comments and strings made blank, so that only
   code is counted: OCaml comments, or Reason ones in a Reason source,
   strings, and quoted strings with their tags, as in {sql|...|sql}. Comments
   nest in both, and in an OCaml comment a string is a string, so that the
   end of a comment inside it does not end the comment. *)
let code_only ~reason text =
  let n = String.length text in
  let out = Bytes.of_string text in
  let blank i = if Bytes.get out i <> '\n' then Bytes.set out i ' ' in
  let starts i sub = i + String.length sub <= n && String.sub text i (String.length sub) = sub in
  (* The tag of a quoted string that begins at [i]: the letters between its
     brace and its bar. *)
  let tag i =
    if text.[i] <> '{' then None
    else
      let rec stop k = if k < n && ((text.[k] >= 'a' && text.[k] <= 'z') || text.[k] = '_') then stop (k + 1) else k in
      let k = stop (i + 1) in
      if k < n && text.[k] = '|' then Some (String.sub text (i + 1) (k - i - 1)) else None
  in
  let rec code i =
    if i < n then
      if (not reason) && starts i "(*" && not (starts i "(*)") then (blank i; blank (i + 1); comment 1 (i + 2))
      else if reason && starts i "/*" then (blank i; blank (i + 1); block 1 (i + 2))
      else if reason && starts i "//" then line i
      else if text.[i] = '"' then string (i + 1)
      else
        match tag i with
        | Some id -> quoted ("|" ^ id ^ "}") (i + String.length id + 2)
        | None ->
            if text.[i] = '\'' && i + 2 < n && text.[i + 2] = '\'' then code (i + 3)
            else if text.[i] = '\'' && i + 3 < n && text.[i + 1] = '\\' && text.[i + 3] = '\'' then code (i + 4)
            else code (i + 1)
  and comment depth i =
    if i < n then
      if starts i "(*" then (blank i; blank (i + 1); comment (depth + 1) (i + 2))
      else if starts i "*)" then (
        blank i;
        blank (i + 1);
        if depth = 1 then code (i + 2) else comment (depth - 1) (i + 2))
      else if text.[i] = '"' then (blank i; comment depth (within (i + 1) "\""))
      else
        match tag i with
        | Some id ->
            let close = "|" ^ id ^ "}" in
            for k = i to i + String.length id + 1 do blank k done;
            comment depth (within (i + String.length id + 2) close)
        | None -> blank i; comment depth (i + 1)
  (* Blank a string or a quoted string inside a comment, up to and with what
     closes it, and say where the comment goes on. *)
  and within i close =
    if i >= n then n
    else if close = "\"" && text.[i] = '\\' && i + 1 < n then (blank i; blank (i + 1); within (i + 2) close)
    else if starts i close then (
      for k = i to i + String.length close - 1 do blank k done;
      i + String.length close)
    else (blank i; within (i + 1) close)
  and block depth i =
    if i < n then
      if starts i "/*" then (blank i; blank (i + 1); block (depth + 1) (i + 2))
      else if starts i "*/" then (
        blank i;
        blank (i + 1);
        if depth = 1 then code (i + 2) else block (depth - 1) (i + 2))
      else (blank i; block depth (i + 1))
  and line i = if i < n && text.[i] <> '\n' then (blank i; line (i + 1)) else code i
  and string i =
    if i < n then
      if text.[i] = '\\' && i + 1 < n then (blank i; blank (i + 1); string (i + 2))
      else if text.[i] = '"' then code (i + 1)
      else (blank i; string (i + 1))
  and quoted close i =
    if i < n then
      if starts i close then code (i + String.length close) else (blank i; quoted close (i + 1))
  in
  code 0;
  Bytes.to_string out

let mine ranks ~top dirs =
  let tokens = count ranks in
  let rec walk found path =
    match (Unix.lstat path).st_kind with
    | Unix.S_DIR ->
        let entries = Sys.readdir path in
        Array.sort compare entries;
        Array.fold_left (fun found entry ->
            if entry = "_build" || entry = "_opam" || entry = "node_modules" || String.starts_with ~prefix:"." entry
            then found
            else walk found (Filename.concat path entry))
          found entries
    | Unix.S_REG when ends path [ ".ml"; ".mli"; ".re"; ".rei" ] -> path :: found
    | _ -> found
    | exception Unix.Unix_error _ -> found
  in
  let files = List.rev (List.fold_left walk [] dirs) in
  if files = [] then fail "no OCaml or Reason sources under %s" (String.concat " " dirs);
  let upper c = c >= 'A' && c <= 'Z' and lower c = (c >= 'a' && c <= 'z') || c = '_' in
  let inside c = upper c || lower c || (c >= '0' && c <= '9') || c = '\'' in
  let prefixes = Hashtbl.create 64 (* prefix -> uses, tokens, files, saved, files where opening pays *)
  and lines = Hashtbl.create 1024 in
  let total = ref 0 in
  List.iter (fun file ->
      let reason = ends file [ ".re"; ".rei" ] in
      let text = code_only ~reason (In_channel.with_open_bin file In_channel.input_all) in
      let whole = tokens text in
      total := !total + whole;
      let n = String.length text in
      (* Where each prefix is written in this source: a qualified name counts
         for the whole path of modules before it. *)
      let here = Hashtbl.create 16 in
      let word_end i = let rec go k = if k < n && inside text.[k] then go (k + 1) else k in go i in
      (* The dot before [i] follows a value and not a module, as in
         user.Auth.role: the word before it begins with a small letter, or a
         bracket closes there. *)
      let after_value i =
        i >= 2
        &&
        let rec start k = if k >= 0 && inside text.[k] then start (k - 1) else k + 1 in
        let k = start (i - 2) in
        if k <= i - 2 then lower text.[k] else text.[i - 2] = ')' || text.[i - 2] = ']' || text.[i - 2] = '}'
      in
      let rec scan i previous =
        if i < n then
          if upper text.[i] && (i = 0 || not (inside text.[i - 1]) && (text.[i - 1] <> '.' || after_value i)) then (
            (* A path of module names, then a value, a type or a constructor. *)
            let rec path stop parts =
              if stop + 1 < n && text.[stop] = '.' && (upper text.[stop + 1] || lower text.[stop + 1]) then
                let next = word_end (stop + 1) in
                let part = String.sub text (stop + 1) (next - stop - 1) in
                if upper text.[stop + 1] then path next (part :: parts) else (next, part :: parts)
              else (stop, parts)
            in
            let first = word_end i in
            let stop, parts = path first [ String.sub text i (first - i) ] in
            (match parts with
             | _ :: (_ :: _ as modules) when previous <> "open" && previous <> "include" && previous <> "module" ->
                 let prefix = String.concat "." (List.rev modules) in
                 Hashtbl.replace here prefix (i :: Option.value ~default:[] (Hashtbl.find_opt here prefix))
             | _ -> ());
            scan stop "")
          else if lower text.[i] && (i = 0 || not (inside text.[i - 1])) then
            let stop = word_end i in
            scan stop (String.sub text i (stop - i))
          else
            (* White space keeps the word before it, and so does the ! of open! and include!. *)
            let keeps =
              text.[i] = ' ' || text.[i] = '\n' || text.[i] = '\t'
              || (text.[i] = '!' && (previous = "open" || previous = "include"))
            in
            scan (i + 1) (if keeps then previous else "")
      in
      scan 0 "";
      Hashtbl.iter (fun prefix places ->
          (* The source counted again with the module opened at its top and
             the prefix left out. What the open would shadow is not checked. *)
          let opening = "open " ^ prefix ^ if reason then ";\n" else "\n" in
          let cut = String.length prefix + 1 in
          let buffer = Buffer.create (n + 64) in
          Buffer.add_string buffer opening;
          let rest =
            List.fold_left (fun from place ->
                Buffer.add_substring buffer text from (place - from);
                place + cut)
              0 (List.rev places)
          in
          Buffer.add_substring buffer text rest (n - rest);
          let gain = whole - tokens (Buffer.contents buffer) in
          let u, c, f, saved, paying = Option.value ~default:(0, 0, 0, 0, 0) (Hashtbl.find_opt prefixes prefix) in
          Hashtbl.replace prefixes prefix
            ( u + List.length places, c + gain + tokens opening, f + 1,
              (saved + if gain > 0 then gain else 0), (paying + if gain > 0 then 1 else 0) ))
        here;
      String.split_on_char '\n' text
      |> List.iter (fun line ->
             let words = String.split_on_char ' ' (String.map (fun c -> if c = '\t' then ' ' else c) line) |> List.filter (( <> ) "") in
             let line = String.concat " " words in
             if String.exists (fun c -> upper c || lower c) line then
               Hashtbl.replace lines line (1 + Option.value ~default:0 (Hashtbl.find_opt lines line))))
    files;
  let first k rows = List.filteri (fun i _ -> i < k) rows in
  Printf.printf "%d sources, %d tokens of code.\n\n" (List.length files) !total;
  print_endline "Module prefixes, by what opening the module would save in the sources where that pays.";
  print_endline "An estimate for each prefix on its own: the source is counted again with that prefix left";
  print_endline "out, and what an open would shadow is not checked.";
  Printf.printf "%7s %6s %7s %7s  %s\n" "uses" "files" "tokens" "saved" "prefix";
  Hashtbl.fold (fun prefix row rows -> (prefix, row) :: rows) prefixes []
  |> List.sort (fun (p, (_, c, _, s, _)) (q, (_, d, _, t, _)) -> compare (t, d, p) (s, c, q))
  |> first top
  |> List.iter (fun (prefix, (uses, cost, files, saved, paying)) ->
         Printf.printf "%7d %6d %7d %7d  %s%s\n" uses files cost saved prefix
           (if paying = files then "" else Printf.sprintf " (pays in %d)" paying));
  print_newline ();
  print_endline "Lines with a name in them that are written three times or more, by what they cost in all:";
  Printf.printf "%7s %7s %7s  %s\n" "times" "tokens" "total" "line";
  Hashtbl.fold (fun line times rows -> if times >= 3 then (line, times, tokens line) :: rows else rows) lines []
  |> List.filter (fun (_, _, each) -> each >= 3)
  |> List.sort (fun (a, m, x) (b, n, y) -> compare (n * y, b) (m * x, a))
  |> first top
  |> List.iter (fun (line, times, each) -> Printf.printf "%7d %7d %7d  %s\n" times each (times * each) line)

let usage =
  {|Usage: ocai tokens [FILE...]
       ocai tokens --pieces [FILE]
       ocai tokens --session [--json] SENT.jsonl...
       ocai tokens --commands [--json] SENT.jsonl...
       ocai tokens --dictionary
       ocai tokens --mine [--top N] DIR...
       ocai tokens --fetch

Counts the tokens of files, or of standard input without a file or with -.
--session prints where the output tokens of a session went, from the sent.jsonl
that the trial archive keeps: code by kind, comments, paths, the JSON around
tool arguments, text to find, commands.
--commands prints what the shell commands of a session were for, by the
program each one runs: looking at files, ./ocai, dune, formatters, git.
--pieces prints the pieces the text is split into before bytes are merged.
--dictionary prints which operators are one token and what OCaml forms cost.
--mine reads the OCaml and Reason sources under DIR and prints what a
shorthand could save there: the module prefixes they write, with the tokens
that opening each module would save, and the lines with a name in them that
they write most often. Comments and the text of strings are left out. The
saving is an estimate for each prefix on its own: the source is counted again
with that prefix left out, and what an open would shadow is not checked.
--top sets how many (12).
--fetch downloads the vocabulary (o200k_base) to the cache; OCAI_VOCABULARY
names another file in the same format.|}

let () =
  match List.tl (Array.to_list Sys.argv) with
  | [ ("-h" | "--help" | "help") ] -> print_endline usage
  | [ "--fetch" ] -> fetch ()
  | [ "--dictionary" ] -> dictionary (load (vocabulary_path ()))
  | "--mine" :: rest ->
      let top, dirs =
        match rest with
        | "--top" :: n :: dirs -> ((match int_of_string_opt n with Some n when n > 0 -> n | _ -> (prerr_endline usage; exit 2)), dirs)
        | dirs -> (12, dirs)
      in
      if dirs = [] || List.exists (fun a -> String.length a > 1 && a.[0] = '-') dirs then (prerr_endline usage; exit 2);
      mine (load (vocabulary_path ())) ~top dirs
  | [ "--classes"; file ] -> print_classes file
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
  | (("--session" | "--commands") as mode) :: rest ->
      let as_json = List.mem "--json" rest in
      let files = List.filter (fun a -> a <> "--json") rest in
      if files = [] then (prerr_endline usage; exit 2);
      let ranks = load (vocabulary_path ()) in
      List.iter (fun file ->
          let reported, calls, rows = if mode = "--session" then budget ranks file else commands ranks file in
          if as_json then
            print_endline
              (Yojson.Safe.to_string
                 (`Assoc
                    [ ("file", `String file); ("reported", `Int reported); ("calls", `Int calls);
                      ("tokens", `Assoc (List.map (fun (key, n) -> (key, `Int n)) rows)) ]))
          else (
            Printf.printf "%s: %d output tokens reported, %d %s\n" file reported calls
              (if mode = "--session" then "tool calls" else "shell calls");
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
