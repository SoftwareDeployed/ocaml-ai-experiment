Orient in one call: list the sources, then print build files, interfaces and
modules without an interface. Never follow links or enter hidden directories,
build output or installed packages.

  $ mkdir -p app/lib app/_build app/_opam app/.hidden
  $ echo '(lang dune 3.12)' > app/dune-project
  $ echo '(executable (name main) (libraries counters))' > app/dune
  $ echo '(library (name counters))' > app/lib/dune
  $ printf '%s\n' '(** Next integer. *)' 'val next : int -> int' > app/lib/counter.mli
  $ echo 'let next n = n + 1' > app/lib/counter.ml
  $ printf 'let () = print_int (Counters.Counter.next 1)' > app/main.ml
  $ touch app/_build/x.ml app/_opam/z.ml app/.hidden/y.ml app/notes.txt app/lib/empty.ml
  $ ln -s lib/counter.ml app/link.ml
  $ ../bin/ocai.exe brief app
  Sources in bytes (hidden and build directories skipped):
    app/  dune 46  dune-project 17  main.ml 44
    app/lib/  counter.ml 19  counter.mli 43  dune 26  empty.ml 0
  In full below, up to 8000 bytes: Dune files, interfaces, modules without an interface. Other implementations are listed only.
  == app/dune
  (executable (name main) (libraries counters))
  == app/dune-project
  (lang dune 3.12)
  == app/lib/dune
  (library (name counters))
  == app/lib/counter.mli
  (** Next integer. *)
  val next : int -> int
  == app/main.ml
  let () = print_int (Counters.Counter.next 1)

The default directory is the current one.

  $ (cd app/lib && ../../../bin/ocai.exe brief)
  Sources in bytes (hidden and build directories skipped):
    ./  counter.ml 19  counter.mli 43  dune 26  empty.ml 0
  In full below, up to 8000 bytes: Dune files, interfaces, modules without an interface. Other implementations are listed only.
  == dune
  (library (name counters))
  == counter.mli
  (** Next integer. *)
  val next : int -> int

Summarize what does not fit: an interface by its symbols, other files by size.
Smaller files after it are still printed.

  $ { printf '(* '; head -c 8000 /dev/zero | tr '\0' x; printf ' *)\nval big : int\n'; } > app/lib/big.mli
  $ head -c 9000 /dev/zero | tr '\0' ' ' > app/tool.ml
  $ ../bin/ocai.exe brief app
  Sources in bytes (hidden and build directories skipped):
    app/  dune 46  dune-project 17  main.ml 44  tool.ml 9000
    app/lib/  big.mli 8021  counter.ml 19  counter.mli 43  dune 26  empty.ml 0
  In full below, up to 8000 bytes: Dune files, interfaces, modules without an interface. Other implementations are listed only.
  == app/dune
  (executable (name main) (libraries counters))
  == app/dune-project
  (lang dune 3.12)
  == app/lib/dune
  (library (name counters))
  == app/lib/counter.mli
  (** Next integer. *)
  val next : int -> int
  == app/main.ml
  let () = print_int (Counters.Counter.next 1)
  Not shown, over the budget. Use ./ocai show MODULE or ./ocai brief DIR:
    Big (app/lib/big.mli)  val big
    app/tool.ml 9000

Above 200 sources, give per-directory totals instead of every name.

  $ mkdir many && for i in $(seq 201); do echo "let x = $i" > many/m$i.ml; done
  $ ../bin/ocai.exe brief many | head -n 3
  Sources in bytes (hidden and build directories skipped):
    many/  201 files, 2304 bytes
  In full below, up to 8000 bytes: Dune files, interfaces, modules without an interface. Other implementations are listed only.

Fail clearly on a tree without sources or a wrong directory.

  $ mkdir none
  $ ../bin/ocai.exe brief none
  ocai: no Dune or OCaml sources under none
  [1]
  $ ../bin/ocai.exe brief missing
  ocai: missing: No such file or directory
  [1]
