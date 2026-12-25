(* Single-threaded POSIX runner. A single monotonic deadline covers the agent,
   compilation and example; graders supply their own independent deadlines. *)
exception Timeout

let now () = Int64.to_float (Mtime_clock.elapsed_ns ()) *. 1e-9
let remaining deadline =
  let left = deadline -. now () in
  if left <= 0. then raise Timeout;
  left

type result = { status : int; out : string; err : string }

(* Unlinked files let a child write either stream without filling a pipe. No
   transcript is named on disk, even if a child dies or the clock expires. *)
let with_fd f =
  let path, oc = Filename.open_temp_file "ocai-io-" "" in
  let fd =
    Fun.protect ~finally:(fun () -> close_out_noerr oc; Unix.unlink path)
      (fun () -> Unix.openfile path [ Unix.O_RDWR; Unix.O_CLOEXEC ] 0)
  in
  Fun.protect ~finally:(fun () -> Unix.close fd) (fun () -> f fd)

let rewind fd = ignore (Unix.lseek fd 0 Unix.SEEK_SET)

let contents fd =
  rewind fd;
  let ic = Unix.in_channel_of_descr (Unix.dup ~cloexec:true fd) in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> In_channel.input_all ic)

let rec wait pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let wait_until pid deadline =
  let alarm = Sys.signal Sys.sigalrm (Sys.Signal_handle (fun _ -> raise Timeout)) in
  let timer value = ignore (Unix.setitimer Unix.ITIMER_REAL {it_value=value; it_interval=0.}) in
  Fun.protect
    ~finally:(fun () -> timer 0.; Sys.set_signal Sys.sigalrm alarm)
    (fun () ->
       try
         timer (max 0.000001 (remaining deadline));
         wait pid
       with exn ->
         timer 0.;
         (* Kill the whole session's process group; a very early timeout may
            precede setsid, in which case only the direct child exists. *)
         let kill p = try Unix.kill p Sys.sigkill with Unix.Unix_error (Unix.ESRCH,_,_) -> () in
         kill (-pid); kill pid;
         (try ignore (wait pid) with Unix.Unix_error (Unix.ECHILD,_,_) -> ());
         raise exn)

let execute ?(input="") ?(env=Unix.environment ()) ~cwd ~deadline command =
  ignore (remaining deadline);
  let argv = Array.of_list command in
  let ( let* ) use f = use f in
  let* stdin = with_fd in
  let* stdout = with_fd in
  let* stderr = with_fd in
  let oc = Unix.out_channel_of_descr (Unix.dup ~cloexec:true stdin) in
  Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () -> output_string oc input; flush oc);
  rewind stdin;
  match Unix.fork () with
  | 0 ->
      (try
         ignore (Unix.setsid ());
         Unix.chdir cwd;
         Unix.dup2 stdin Unix.stdin;
         Unix.dup2 stdout Unix.stdout;
         Unix.dup2 stderr Unix.stderr;
         Unix.execvpe argv.(0) argv env
       with _ -> Unix._exit 127)
  | pid ->
      let status = match wait_until pid deadline with
        | Unix.WEXITED code -> code
        | Unix.WSIGNALED _ | Unix.WSTOPPED _ -> -1 in
      let out = contents stdout and err = contents stderr in
      ignore (remaining deadline);
      { status; out; err }
