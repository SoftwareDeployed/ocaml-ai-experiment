open Feed

let () =
  let invoices = invoices Sys.argv.(1) in
  let payments = payments Sys.argv.(2) in
  let balances = Hashtbl.create 64 in
  let groups = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in
  let emit kind tx number currency amount =
    Printf.printf "%s,%s,%s,%s,%s\n" kind tx number currency
      (Money.format amount)
  in
  let order a b =
    match String.compare a.due b.due with
    | 0 -> String.compare a.number b.number
    | n -> n
  in
  List.sort order invoices
  |> List.iter (fun invoice ->
       let key = invoice.customer, invoice.currency in
       let queue =
         match Hashtbl.find_opt groups key with
         | Some queue -> queue
         | None ->
             let queue = Queue.create () in
             Hashtbl.add groups key queue;
             queue
       in
       let entry = invoice, ref invoice.amount in
       Hashtbl.add balances invoice.number entry;
       Queue.add entry queue);
  print_endline "kind,transaction,invoice,currency,amount";
  List.iter (fun { tx; payer; currency; reference; amount } ->
    if Hashtbl.mem seen tx then
      emit "DUPLICATE" tx "" currency amount
    else begin
      Hashtbl.add seen tx ();
      let remaining = ref amount in
      let apply (invoice, balance) =
        let paid = min !remaining !balance in
        if paid > 0 then begin
          balance := !balance - paid;
          remaining := !remaining - paid;
          emit "APPLY" tx invoice.number currency paid
        end
      in
      (match reference with
       | Some number ->
           (match Hashtbl.find_opt balances number with
            | Some ((invoice, _) as entry)
              when invoice.customer = payer && invoice.currency = currency ->
                apply entry
            | _ -> ())
       | None ->
           Hashtbl.find_opt groups (payer, currency)
           |> Option.iter (fun queue ->
                while !remaining > 0 && not (Queue.is_empty queue) do
                  let entry = Queue.peek queue in
                  apply entry;
                  if !(snd entry) = 0 then ignore (Queue.take queue)
                done));
      if !remaining > 0 then
        emit "UNAPPLIED" tx "" currency !remaining
    end) payments;
  List.iter (fun invoice ->
    let _, balance = Hashtbl.find balances invoice.number in
    if !balance > 0 then
      emit "OPEN" "" invoice.number invoice.currency !balance
  ) invoices
