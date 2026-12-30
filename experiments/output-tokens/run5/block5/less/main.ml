open Feed

type entry = { invoice : invoice; mutable balance : Money.t }

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n" kind tx number currency (Money.format amount)

let () =
  let entries =
    invoices Sys.argv.(1)
    |> List.map (fun (invoice : invoice) -> { invoice; balance = invoice.amount })
  in
  let payments = payments Sys.argv.(2) in
  let numbers = Hashtbl.create 128 in
  let groups = Hashtbl.create 128 in
  let seen = Hashtbl.create 128 in
  let group key =
    match Hashtbl.find_opt groups key with
    | Some queue -> queue
    | None ->
        let queue = Queue.create () in
        Hashtbl.add groups key queue;
        queue
  in
  let order { invoice = a; _ } { invoice = b; _ } =
    compare (a.due, a.number) (b.due, b.number)
  in
  List.sort order entries
  |> List.iter (fun ({ invoice; _ } as entry) ->
         Hashtbl.add numbers invoice.number entry;
         Queue.add entry (group (invoice.customer, invoice.currency)));
  print_endline "kind,transaction,invoice,currency,amount";
  List.iter
    (fun { tx; payer; currency; reference; amount } ->
      if Hashtbl.mem seen tx then emit "DUPLICATE" tx "" currency amount
      else (
        Hashtbl.add seen tx ();
        let apply remaining entry =
          let paid = min remaining entry.balance in
          if paid > 0 then (
            entry.balance <- entry.balance - paid;
            emit "APPLY" tx entry.invoice.number currency paid);
          remaining - paid
        in
        let remaining =
          match reference with
          | Some number -> (
              match Hashtbl.find_opt numbers number with
              | Some entry
                when entry.invoice.customer = payer
                     && entry.invoice.currency = currency ->
                  apply amount entry
              | _ -> amount)
          | None ->
              let queue = group (payer, currency) in
              let rec allocate remaining =
                if remaining = 0 || Queue.is_empty queue then remaining
                else
                  let entry = Queue.peek queue in
                  let remaining = apply remaining entry in
                  if entry.balance = 0 then ignore (Queue.take queue);
                  allocate remaining
              in
              allocate amount
        in
        if remaining > 0 then emit "UNAPPLIED" tx "" currency remaining))
    payments;
  List.iter
    (fun { invoice; balance } ->
      if balance > 0 then emit "OPEN" "" invoice.number invoice.currency balance)
    entries
