type outstanding = {
  invoice : Feed.invoice;
  mutable balance : Money.t;
}

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n"
    kind tx number currency (Money.format amount)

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
  let by_number = Hashtbl.create 64 in
  let by_customer = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in

  List.iter
    (fun entry ->
      let inv = entry.invoice in
      Hashtbl.add by_number inv.number entry;
      let key = (inv.customer, inv.currency) in
      let entries =
        match Hashtbl.find_opt by_customer key with
        | Some entries -> entries
        | None -> []
      in
      Hashtbl.replace by_customer key (entry :: entries))
    (List.rev (List.sort compare_due invoices));

  print_endline "kind,transaction,invoice,currency,amount";

  List.iter
    (fun (payment : Feed.payment) ->
      let tx = payment.tx in
      let currency = payment.currency in
      if Hashtbl.mem seen tx then
        emit "DUPLICATE" tx "" currency payment.amount
      else begin
        Hashtbl.add seen tx ();
        let remaining = ref payment.amount in
        let apply entry =
          let amount = min !remaining entry.balance in
          if amount > 0 then begin
            entry.balance <- entry.balance - amount;
            remaining := !remaining - amount;
            emit "APPLY" tx entry.invoice.number currency amount
          end
        in
        (match payment.reference with
         | Some number ->
             (match Hashtbl.find_opt by_number number with
              | Some entry
                when entry.invoice.customer = payment.payer
                     && entry.invoice.currency = currency ->
                  apply entry
              | _ -> ())
         | None ->
             let key = (payment.payer, currency) in
             let rec allocate entries =
               match entries with
               | [] -> []
               | entry :: rest ->
                   if entry.balance = 0 then allocate rest
                   else if !remaining = 0 then entries
                   else begin
                     apply entry;
                     if entry.balance = 0 then allocate rest
                     else entries
                   end
             in
             (match Hashtbl.find_opt by_customer key with
              | None -> ()
              | Some entries ->
                  Hashtbl.replace by_customer key (allocate entries)));
        if !remaining > 0 then
          emit "UNAPPLIED" tx "" currency !remaining
      end)
    payments;

  List.iter
    (fun entry ->
      if entry.balance > 0 then
        emit "OPEN" "" entry.invoice.number entry.invoice.currency
          entry.balance)
    invoices
