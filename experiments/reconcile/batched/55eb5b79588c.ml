type balance = {
  invoice : Feed.invoice;
  mutable outstanding : Money.t;
}

let emit kind transaction invoice currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n"
    kind transaction invoice currency (Money.format amount)

let compare_due a b =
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
  let by_customer = Hashtbl.create 128 in
  let seen = Hashtbl.create 128 in

  List.iter
    (fun b ->
      let i = b.invoice in
      Hashtbl.add by_number i.number b;
      let key = (i.customer, i.currency) in
      let group =
        match Hashtbl.find_opt by_customer key with
        | Some group -> group
        | None -> []
      in
      Hashtbl.replace by_customer key (b :: group))
    balances;
  Hashtbl.filter_map_inplace
    (fun _ group -> Some (List.sort compare_due group))
    by_customer;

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
              | Some b
                when b.invoice.customer = p.payer
                  && b.invoice.currency = p.currency ->
                  apply b
              | _ -> ())
         | None ->
             let key = (p.payer, p.currency) in
             let rec allocate = function
               | [] -> []
               | group when !remaining = 0 -> group
               | (b :: rest as group) ->
                   apply b;
                   if b.outstanding = 0 then allocate rest
                   else group
             in
             (match Hashtbl.find_opt by_customer key with
              | Some group ->
                  Hashtbl.replace by_customer key (allocate group)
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
