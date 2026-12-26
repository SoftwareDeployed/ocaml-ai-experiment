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
  let by_customer = Hashtbl.create 128 in
  let seen = Hashtbl.create 128 in

  List.iter
    (fun b ->
      let inv = b.invoice in
      Hashtbl.add by_number inv.number b;
      let key = (inv.customer, inv.currency) in
      let queue =
        match Hashtbl.find_opt by_customer key with
        | Some q -> q
        | None ->
            let q = Queue.create () in
            Hashtbl.add by_customer key q;
            q
      in
      Queue.add b queue)
    (List.sort compare_balances balances);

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
             (match Hashtbl.find_opt by_customer (p.payer, p.currency) with
              | None -> ()
              | Some queue ->
                  while !remaining > 0 && not (Queue.is_empty queue) do
                    let b = Queue.peek queue in
                    apply b;
                    if b.outstanding = 0 then
                      ignore (Queue.take queue)
                  done));
        if !remaining > 0 then
          emit "UNAPPLIED" p.tx "" p.currency !remaining
      end)
    payments;

  List.iter
    (fun b ->
      if b.outstanding > 0 then
        emit "OPEN" "" b.invoice.number b.invoice.currency b.outstanding)
    balances
