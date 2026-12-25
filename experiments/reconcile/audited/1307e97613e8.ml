type balance = {
  invoice : Feed.invoice;
  mutable outstanding : Money.t;
}

let emit kind transaction invoice currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n"
    kind transaction invoice currency (Money.format amount)

let compare_balances a b =
  let c = String.compare a.invoice.due b.invoice.due in
  if c <> 0 then c
  else String.compare a.invoice.number b.invoice.number

let () =
  let invoices = Feed.invoices Sys.argv.(1) in
  let payments = Feed.payments Sys.argv.(2) in
  let balances =
    List.map
      (fun (invoice : Feed.invoice) ->
        { invoice; outstanding = invoice.amount })
      invoices
  in
  let by_number = Hashtbl.create 128 in
  let by_account = Hashtbl.create 128 in
  let seen = Hashtbl.create 128 in

  List.iter
    (fun balance ->
      let invoice = balance.invoice in
      Hashtbl.add by_number invoice.number balance;
      let key = (invoice.customer, invoice.currency) in
      let queue =
        match Hashtbl.find_opt by_account key with
        | Some queue -> queue
        | None ->
            let queue = Queue.create () in
            Hashtbl.add by_account key queue;
            queue
      in
      Queue.add balance queue)
    (List.sort compare_balances balances);

  print_endline "kind,transaction,invoice,currency,amount";

  List.iter
    (fun (payment : Feed.payment) ->
      if Hashtbl.mem seen payment.tx then
        emit "DUPLICATE" payment.tx "" payment.currency payment.amount
      else begin
        Hashtbl.add seen payment.tx ();
        let remaining = ref payment.amount in
        let apply balance =
          let amount = min !remaining balance.outstanding in
          if amount > 0 then begin
            balance.outstanding <- balance.outstanding - amount;
            remaining := !remaining - amount;
            emit "APPLY" payment.tx balance.invoice.number
              payment.currency amount
          end
        in
        (match payment.reference with
         | Some number ->
             (match Hashtbl.find_opt by_number number with
              | Some balance
                when balance.invoice.customer = payment.payer
                  && balance.invoice.currency = payment.currency ->
                  apply balance
              | _ -> ())
         | None ->
             let key = (payment.payer, payment.currency) in
             (match Hashtbl.find_opt by_account key with
              | None -> ()
              | Some queue ->
                  while !remaining > 0 && not (Queue.is_empty queue) do
                    let balance = Queue.peek queue in
                    apply balance;
                    if balance.outstanding = 0 then
                      ignore (Queue.take queue)
                  done));
        if !remaining > 0 then
          emit "UNAPPLIED" payment.tx "" payment.currency !remaining
      end)
    payments;

  List.iter
    (fun balance ->
      if balance.outstanding > 0 then
        emit "OPEN" "" balance.invoice.number
          balance.invoice.currency balance.outstanding)
    balances
