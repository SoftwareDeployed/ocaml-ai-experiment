source prints the definition of a name as it is written: what show is for an
interface, this is for an implementation. It answers what an interface leaves
out without a search and a read around the hit.

  $ mkdir -p lib/store
  $ cat > lib/session.ml <<'END'
  > let lifetime = 60.
  > (* Fails when the middleware did not run. *)
  > let getter request =
  >   match request with
  >   | Some session -> session
  >   | None -> failwith "Missing session middleware"
  > module Memory = struct
  >   let invalidate table id = Hashtbl.remove table id
  >   let rec load table id = find table id
  >   and find table id = Hashtbl.find_opt table id
  > end
  > module Cookie = struct
  >   let invalidate session = session := None
  > end
  > external now : unit -> float = "caml_sys_time"
  > END
  $ printf '%s\n' 'let scope prefix middlewares routes =' '  (prefix, middlewares, routes)' > lib/router.ml
  $ ../bin/ocai.exe source getter lib
  (* getter: lib/session.ml:3 *)
  let getter request =
    match request with
    | Some session -> session
    | None -> failwith "Missing session middleware"

Several names in one call, each where it is bound. A name bound in several
modules is printed for each, and one of a group of bindings alone.

  $ ../bin/ocai.exe source invalidate,scope,find,now lib
  (* invalidate: lib/session.ml:8 *)
    let invalidate table id = Hashtbl.remove table id
  (* invalidate: lib/session.ml:13 *)
    let invalidate session = session := None
  (* scope: lib/router.ml:1 *)
  let scope prefix middlewares routes =
    (prefix, middlewares, routes)
  (* find: lib/session.ml:10 *)
    and find table id = Hashtbl.find_opt table id
  (* now: lib/session.ml:15 *)
  external now : unit -> float = "caml_sys_time"

A module name limits the search to that file.

  $ printf '%s\n' 'let scope = 1' > lib/store/other.ml
  $ ../bin/ocai.exe source Router.scope lib
  (* Router.scope: lib/router.ml:1 *)
  let scope prefix middlewares routes =
    (prefix, middlewares, routes)

A name that is not defined is said first, the rest is answered, and the
command fails. A file that does not parse is skipped.

  $ echo 'let broken = (' > lib/broken.ml
  $ ../bin/ocai.exe source lifetime,nowhere,broken lib
  ocai: no definition of nowhere under lib
  ocai: no definition of broken under lib
  (* lifetime: lib/session.ml:1 *)
  let lifetime = 60.
  [1]

More than six definitions of one name are listed, not printed.

  $ mkdir many && for i in 1 2 3 4 5 6 7 8; do echo "let same = $i" > many/m$i.ml; done
  $ ../bin/ocai.exe source same many | tail -n 3
  (* same: many/m6.ml:1 *)
  let same = 6
  (* same: 2 more at many/m7.ml:1, many/m8.ml:1 *)
  $ for i in 10 11 12 13 14 15 16 17; do echo "let same = $i" > many/m$i.ml; done
  $ ../bin/ocai.exe source same many | tail -n 1
  (* same: 10 more at many/m15.ml:1, many/m16.ml:1, many/m17.ml:1, many/m2.ml:1, many/m3.ml:1, many/m4.ml:1, many/m5.ml:1, many/m6.ml:1, ... Give Module.name or a narrower directory. *)

An installed library often comes as several directories. A name that is not
under the one given is looked up in those next to it whose names begin alike,
and the answer says so. This is for installed libraries only, given by an
absolute path.

  $ mkdir -p libs/dream-pure libs/dream/server libs/other
  $ echo 'let status = 200' > libs/dream-pure/status.ml
  $ echo 'let getter request = request' > libs/dream/server/session.ml
  $ echo 'let getter = 0' > libs/other/o.ml
  $ ../bin/ocai.exe source getter,status "$PWD/libs/dream-pure" | sed "s#$PWD#ROOT#"
  (* getter is not defined under ROOT/libs/dream-pure. In a library next to it: *)
  (* getter: ROOT/libs/dream/server/session.ml:1 *)
  let getter request = request
  (* status: ROOT/libs/dream-pure/status.ml:1 *)
  let status = 200
  $ ../bin/ocai.exe source getter,nowhere "$PWD/libs/dream-pure/" 2>&1 >/dev/null | sed "s#$PWD#ROOT#"
  ocai: no definition of nowhere under ROOT/libs/dream-pure/ or the libraries next to it
  $ ../bin/ocai.exe source getter libs/dream-pure
  ocai: no definition of getter under libs/dream-pure
  [1]
