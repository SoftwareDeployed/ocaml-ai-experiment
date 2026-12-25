type outstanding = {
  invoice : Feed.invoice;
  mutable balance : Money.t;
}

let emit kind transaction invoice currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n"
    kind transaction invoice currency (Money.format amount)

let compare_invoices a b =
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
  let by_account = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in

  List.iter
    (fun entry ->
      let inv = entry.invoice in
      Hashtbl.add by_number inv.number entry;
      let key = (inv.customer, inv.currency) in
      let entries =
        match Hashtbl.find_opt by_account key with
        | Some entries -> entries
        | None -> []
      in
      Hashtbl.replace by_account key (entry :: entries))
    invoices;

  Hashtbl.filter_map_inplace
    (fun _ entries -> Some (List.sort compare_invoices entries))
    by_account;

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

        (match payment.reference with
         | Some number ->
             (match Hashtbl.find_opt by_number number with
              | Some entry
                when entry.invoice.customer = payment.payer
                  && entry.invoice.currency = payment.currency ->
                  apply entry
              | _ -> ())
         | None ->
             let key = (payment.payer, payment.currency) in
             let rec allocate entries =
               match entries with
               | [] -> []
               | entry :: rest ->
                   if !remaining = 0 then entries
                   else begin
                     apply entry;
                     if entry.balance = 0 then allocate rest
                     else entries
                   end
             in
             (match Hashtbl.find_opt by_account key with
              | None -> ()
              | Some entries ->
                  Hashtbl.replace by_account key (allocate entries)));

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
