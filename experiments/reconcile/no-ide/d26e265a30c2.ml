type balance = {
  invoice : Feed.invoice;
  mutable outstanding : Money.t;
}

let emit kind transaction invoice currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n"
    kind transaction invoice currency (Money.format amount)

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
        { invoice; outstanding = invoice.amount })
      invoices
  in
  let by_number = Hashtbl.create 64 in
  let by_account = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in

  List.iter
    (fun b ->
      let i = b.invoice in
      Hashtbl.add by_number i.number b;
      let key = (i.customer, i.currency) in
      let previous =
        match Hashtbl.find_opt by_account key with
        | Some xs -> xs
        | None -> []
      in
      Hashtbl.replace by_account key (b :: previous))
    (List.sort (fun a b -> compare_balance b a) balances);

  print_endline "kind,transaction,invoice,currency,amount";

  List.iter
    (fun (p : Feed.payment) ->
      if Hashtbl.mem seen p.tx then
        emit "DUPLICATE" p.tx "" p.currency p.amount
      else begin
        Hashtbl.add seen p.tx ();
        let remaining = ref p.amount in
        let apply b =
          let amount = min !remaining b.outstanding in
          if amount > 0 then begin
            b.outstanding <- b.outstanding - amount;
            remaining := !remaining - amount;
            emit "APPLY" p.tx b.invoice.number p.currency amount
          end
        in
        (match p.reference with
         | Some number ->
             (match Hashtbl.find_opt by_number number with
              | Some b when b.invoice.customer = p.payer
                            && b.invoice.currency = p.currency ->
                  apply b
              | _ -> ())
         | None ->
             let key = (p.payer, p.currency) in
             let rec allocate = function
               | [] -> []
               | b :: rest as pending ->
                   if !remaining = 0 then pending
                   else begin
                     apply b;
                     if b.outstanding = 0 then allocate rest
                     else pending
                   end
             in
             (match Hashtbl.find_opt by_account key with
              | Some pending ->
                  Hashtbl.replace by_account key (allocate pending)
              | None -> ()));
        if !remaining > 0 then
          emit "UNAPPLIED" p.tx "" p.currency !remaining
      end)
    payments;

  List.iter
    (fun b ->
      if b.outstanding > 0 then
        emit "OPEN" "" b.invoice.number b.invoice.currency b.outstanding)
    balances
