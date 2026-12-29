A deriver needs helpers in scope, and a project has its own way of providing
them. The brief names the derivers the sources use, the number of files using
each, and what at least half of those files open, so the first build of new
code does not fail on an unbound value.

  $ mkdir -p app/lib
  $ echo '(lang dune 3.12)' > app/dune-project
  $ echo '(library (name shop) (preprocess (pps ppx_yojson_conv ppx_deriving.show)))' > app/lib/dune
  $ printf '%s\n' 'open Ppx_yojson_conv_lib.Yojson_conv.Primitives' 'type t = { id : string } [@@deriving yojson]' > app/lib/order.ml
  $ printf '%s\n' 'open! Ppx_yojson_conv_lib.Yojson_conv.Primitives' 'open Printf' 'type t = { name : string } [@@deriving yojson { strict = false }, show ~with_path]' > app/lib/item.ml
  $ printf '%s\n' 'type t = int [@@deriving yojson]' > app/lib/count.ml
  $ printf '%s\n' 'type t [@@deriving eq]' > app/lib/key.mli
  $ ../bin/ocai.exe brief app | sed -n '1,5p'
  Sources in bytes (hidden and build directories skipped):
    app/  dune-project 17
    app/lib/  count.ml 33  dune 75  item.ml 144  key.mli 23  order.ml 93
  Derivers in use: yojson in 3 files, 2 of which open Ppx_yojson_conv_lib.Yojson_conv.Primitives; eq in 1 file; show in 1 file. A file that derives usually needs the same open. To see how a deriver encodes a type, build and run ./ocai expand FILE TYPE: it prints the generated code.
  In full below, up to 8000 bytes: Dune files, interfaces, modules without an interface. Other implementations are listed only.

Options in braces and arguments after a tilde are not derivers, and neither is
a word outside an attribute. An open that fewer than half of the files share
is not named, and one file is not a convention.

  $ mkdir -p one/lib
  $ echo '(lang dune 3.12)' > one/dune-project
  $ printf '%s\n' 'open Lwt.Syntax' '(* deriving is not always an attribute *)' 'type t = A [@@deriving show { with_path = false }]' > one/lib/a.ml
  $ ../bin/ocai.exe brief one | grep Derivers
  Derivers in use: show in 1 file. To see how a deriver encodes a type, build and run ./ocai expand FILE TYPE: it prints the generated code.

The inline forms of the attribute name the same derivers.

  $ mkdir -p inline/lib
  $ echo '(lang dune 3.12)' > inline/dune-project
  $ printf '%s\n' 'type t = int [@@deriving_inline sexp]' '[@@@end]' > inline/lib/a.ml
  $ printf '%s\n' 'type u = int [@@deriving.inline sexp, compare]' > inline/lib/b.ml
  $ ../bin/ocai.exe brief inline | grep Derivers
  Derivers in use: sexp in 2 files; compare in 1 file. To see how a deriver encodes a type, build and run ./ocai expand FILE TYPE: it prints the generated code.

Reason writes one at sign before a type, and several derivers in parentheses.

  $ mkdir -p web/src
  $ echo '(lang dune 3.12)' > web/dune-project
  $ printf '%s\n' 'open Melange_json.Primitives;' '[@deriving (json, show)]' 'type user = {id: string};' > web/src/User.re
  $ printf '%s\n' 'open Melange_json.Primitives;' '[@deriving json]' 'type page = {title: string};' > web/src/Page.re
  $ ../bin/ocai.exe brief web | grep Derivers
  Derivers in use: json in 2 files, 2 of which open Melange_json.Primitives; show in 1 file. A file that derives usually needs the same open. To see how a deriver encodes a type, build and run ./ocai expand FILE TYPE: it prints the generated code.

A tree without derivers has no such line, and a large tree has it after its
preprocessors.

  $ mkdir -p plain && echo 'let x = 1' > plain/x.ml && ../bin/ocai.exe brief plain | grep -c Derivers
  0
  [1]
  $ for i in $(seq 201); do echo "let x = $i" > app/m$i.ml; done
  $ ../bin/ocai.exe brief app | sed -n '/^Preprocessors/,/^Derivers/p'
  Preprocessors: ppx_deriving.show 1, ppx_yojson_conv 1
  Derivers in use: yojson in 3 files, 2 of which open Ppx_yojson_conv_lib.Yojson_conv.Primitives; eq in 1 file; show in 1 file. A file that derives usually needs the same open. To see how a deriver encodes a type, build and run ./ocai expand FILE TYPE: it prints the generated code.
