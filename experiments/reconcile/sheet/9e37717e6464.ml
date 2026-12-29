type outstanding = {
  invoice : Feed.invoice;
  mutable balance : Money.t;
}

let emit kind transaction invoice currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n"
    kind transaction invoice currency (Money.format amount)

let compare_due a b =
  let c = String.compare a.invoice.due b.invoice.due in
  if c <> 0 then c
  else String.compare a.invoice.number b.invoice.number

let () =
  let invoices =
    Feed.invoices Sys.argv.(1)
    |> List.map (fun (invoice : Feed.invoice) ->
           { invoice; balance = invoice.amount })
  in
  let payments = Feed.payments Sys.argv.(2) in
  let by_number = Hashtbl.create 128 in
  let by_customer = Hashtbl.create 128 in
  let seen = Hashtbl.create 128 in

  List.iter
    (fun entry ->
      Hashtbl.add by_number entry.invoice.number entry)
    invoices;

  List.iter
    (fun entry ->
      let key = (entry.invoice.customer, entry.invoice.currency) in
      let queue =
        match Hashtbl.find_opt by_customer key with
        | Some queue -> queue
        | None ->
            let queue = Queue.create () in
            Hashtbl.add by_customer key queue;
            queue
      in
      Queue.add entry queue)
    (List.sort compare_due invoices);

  print_endline "kind,transaction,invoice,currency,amount";

  List.iter
    (fun (payment : Feed.payment) ->
      if Hashtbl.mem seen payment.tx then
        emit "DUPLICATE" payment.tx "" payment.currency payment.amount
      else begin
        Hashtbl.add seen payment.tx ();
        let remaining = ref payment.amount in
        let apply entry =
          let amount = min !remaining entry.balance in
          if amount > 0 then begin
            entry.balance <- entry.balance - amount;
            remaining := !remaining - amount;
            emit "APPLY" payment.tx entry.invoice.number
              payment.currency amount
          end
        in
        let key = (payment.payer, payment.currency) in
        (match payment.reference with
         | Some number ->
             (match Hashtbl.find_opt by_number number with
              | Some entry
                when entry.invoice.customer = payment.payer
                     && entry.invoice.currency = payment.currency ->
                  apply entry
              | _ -> ())
         | None ->
             (match Hashtbl.find_opt by_customer key with
              | None -> ()
              | Some queue ->
                  while !remaining > 0 && not (Queue.is_empty queue) do
                    let entry = Queue.peek queue in
                    apply entry;
                    if entry.balance = 0 then
                      ignore (Queue.take queue)
                  done));
        if !remaining > 0 then
          emit "UNAPPLIED" payment.tx "" payment.currency !remaining
      end)
    payments;

  List.iter
    (fun entry ->
      if entry.balance > 0 then
        emit "OPEN" "" entry.invoice.number
          entry.invoice.currency entry.balance)
    invoices
