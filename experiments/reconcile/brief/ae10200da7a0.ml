type balance = {
  invoice : Feed.invoice;
  mutable remaining : Money.t;
}

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n"
    kind tx number currency (Money.format amount)

let compare_balance a b =
  let c = String.compare a.invoice.due b.invoice.due in
  if c <> 0 then c
  else String.compare a.invoice.number b.invoice.number

let () =
  let invoices = Feed.invoices Sys.argv.(1) in
  let payments = Feed.payments Sys.argv.(2) in
  let balances =
    List.map
      (fun (invoice : Feed.invoice) ->
        { invoice; remaining = invoice.amount })
      invoices
  in
  let by_number = Hashtbl.create 128 in
  let by_customer = Hashtbl.create 128 in
  let seen = Hashtbl.create 128 in

  List.iter
    (fun b ->
      let inv = b.invoice in
      Hashtbl.add by_number inv.number b;
      let key = (inv.customer, inv.currency) in
      let group =
        match Hashtbl.find_opt by_customer key with
        | Some group -> group
        | None -> []
      in
      Hashtbl.replace by_customer key (b :: group))
    (List.rev (List.sort compare_balance balances));

  print_endline "kind,transaction,invoice,currency,amount";

  List.iter
    (fun (p : Feed.payment) ->
      if Hashtbl.mem seen p.tx then
        emit "DUPLICATE" p.tx "" p.currency p.amount
      else begin
        Hashtbl.add seen p.tx ();
        let left = ref p.amount in
        let apply b =
          let amount = min !left b.remaining in
          if amount > 0 then begin
            b.remaining <- b.remaining - amount;
            left := !left - amount;
            emit "APPLY" p.tx b.invoice.number p.currency amount
          end
        in
        (match p.reference with
         | Some number ->
             (match Hashtbl.find_opt by_number number with
              | Some b
                when b.invoice.customer = p.payer
                  && b.invoice.currency = p.currency ->
                  apply b
              | _ -> ())
         | None ->
             let key = (p.payer, p.currency) in
             let rec allocate = function
               | [] -> []
               | (b :: rest as group) ->
                   if !left = 0 then group
                   else begin
                     apply b;
                     if b.remaining = 0 then allocate rest
                     else group
                   end
             in
             (match Hashtbl.find_opt by_customer key with
              | None -> ()
              | Some group ->
                  Hashtbl.replace by_customer key (allocate group)));
        if !left > 0 then
          emit "UNAPPLIED" p.tx "" p.currency !left
      end)
    payments;

  List.iter
    (fun b ->
      if b.remaining > 0 then
        emit "OPEN" "" b.invoice.number b.invoice.currency b.remaining)
    balances
