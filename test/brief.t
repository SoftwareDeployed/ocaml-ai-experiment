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

Summarize what does not fit: an interface by its symbols, other files by a
count, since their names and sizes are already listed. Smaller files after it
are still printed.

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
    1 other file

Above 200 sources, give totals two directory levels down, what the tree is
built from and its interfaces by symbol. The caller narrows from there.

  $ mkdir -p many/x/y/z many/js many/native
  $ for i in $(seq 201); do echo "let x = $i" > many/m$i.ml; done
  $ echo '(lang dune 3.12)' > many/dune-project
  $ echo 'let q = 1' > many/x/y/z/q.ml
  $ cat > many/dune <<'EOF'
  > (library
  >  (name a)
  >  (libraries yojson lwt.unix (select s.ml from (unix -> s.unix.ml)))
  >  (preprocess (pps ppx_deriving.show -- -flag)))
  > EOF
  $ echo '(library (name j) (libraries yojson) (preprocess (pps ppx_deriving.show melange.ppx)))' > many/js/dune
  $ echo '(library (name n) (libraries "yojson" %{read:libs}))' > many/native/dune
  $ printf '%s\n' 'type t' 'val make : unit -> t' | tee many/js/auth.mli > many/native/auth.mli
  $ echo 'val get : string -> string' > many/x/store.mli
  $ ../bin/ocai.exe brief many/
  Sources in bytes (hidden and build directories skipped):
    many/  203 files, 2456 bytes
    many/js/  2 files, 115 bytes
    many/native/  2 files, 81 bytes
    many/x/  1 file, 27 bytes
    many/x/y/  1 file, 10 bytes
  209 sources, 3 of them interfaces: too many to print. Run ./ocai brief DIR on the directory you will change.
  Libraries, with the number of Dune stanzas using each: yojson 3, lwt.unix 1
  Preprocessors: ppx_deriving.show 2, melange.ppx 1
  Interfaces (./ocai show MODULE DIR prints one in full):
    Auth (many/js/auth.mli, many/native/auth.mli)  type t  val make
    Store (many/x/store.mli)  val get
  Build files here:  many/dune 135  many/dune-project 17

Twins with different symbols keep their own lines, and the interface list stops
at half the budget.

  $ echo 'val drop : t -> unit' >> many/native/auth.mli
  $ for i in $(seq 500); do echo "val v$i : int"; done > many/x/big.mli
  $ ../bin/ocai.exe brief many | sed -n '/^Interfaces/,$p'
  Interfaces (./ocai show MODULE DIR prints one in full):
    Auth (many/js/auth.mli)  type t  val make
    Auth (many/native/auth.mli)  type t  val make  val drop
    2 more interfaces (./ocai map DIR)
  Build files here:  many/dune 135  many/dune-project 17

Directories that Dune ignores are ignored here too, unless one is asked for.

  $ mkdir -p ws/lib/fixtures ws/vendor ws/tools
  $ printf '%s\n' '; only the library is built' '(dirs lib)' > ws/dune
  $ printf '%s\n' '(library (name l))' '(data_only_dirs "fixtures")' > ws/lib/dune
  $ echo 'let a = 1' > ws/lib/a.ml
  $ echo 'let sample = 1' > ws/lib/fixtures/sample.ml
  $ echo 'let v = 1' > ws/vendor/v.ml
  $ echo 'let t = 1' > ws/tools/t.ml
  $ ../bin/ocai.exe brief ws | head -n 4
  Sources in bytes (hidden and build directories skipped):
    ws/  dune 39
    ws/lib/  a.ml 10  dune 47
  In full below, up to 8000 bytes: Dune files, interfaces, modules without an interface. Other implementations are listed only.
  $ ../bin/ocai.exe brief ws/vendor | sed -n '2p'
    ws/vendor/  v.ml 10

Fail clearly on a tree without sources or a wrong directory.

  $ mkdir none
  $ ../bin/ocai.exe brief none
  ocai: no Dune or OCaml sources under none
  [1]
  $ ../bin/ocai.exe brief missing
  ocai: missing: No such file or directory
  [1]
