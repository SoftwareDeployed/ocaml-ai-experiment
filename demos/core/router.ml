open Network

(* Bellman-Ford: a shortest simple path has at most size - 1 legs. *)
let shortest origin destination ~step_free =
  if not (valid origin && valid destination) then None
  else
    let distance = Array.make size max_int in
    let routes = Array.make size [] in
    distance.(origin) <- 0;
    let relax leg =
      let before = distance.(leg.src) in
      if (not step_free || leg.step_free) && before <> max_int then
        let total = before + leg.minutes in
        if total < distance.(leg.dst) then (
          distance.(leg.dst) <- total;
          routes.(leg.dst) <- leg :: routes.(leg.src))
    in
    for _ = 1 to size - 1 do
      List.iter relax legs
    done;
    if distance.(destination) = max_int then None
    else Some (List.rev routes.(destination))
