open Feed

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n" kind tx number currency (Money.format amount)

let () =
  let invoices = invoices Sys.argv.(1) in
  let payments = payments Sys.argv.(2) in
  let balances = Hashtbl.create 64 in
  let groups = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in
  List.iter (fun invoice ->
    Hashtbl.add balances invoice.number (invoice, ref invoice.amount);
    let key = invoice.customer, invoice.currency in
    let group = match Hashtbl.find_opt groups key with
      | Some group -> group
      | None ->
          let group = ref [] in
          Hashtbl.add groups key group;
          group
    in
    group := invoice :: !group
  ) invoices;
  Hashtbl.iter (fun _ group ->
    group := List.sort (fun a b ->
      let order = String.compare a.due b.due in
      if order <> 0 then order else String.compare a.number b.number
    ) !group
  ) groups;
  print_endline "kind,transaction,invoice,currency,amount";
  List.iter (fun { tx; payer; currency; reference; amount } ->
    if Hashtbl.mem seen tx then
      emit "DUPLICATE" tx "" currency amount
    else begin
      Hashtbl.add seen tx ();
      let remaining = ref amount in
      let apply number balance =
        let paid = min !remaining !balance in
        if paid > 0 then begin
          balance := !balance - paid;
          remaining := !remaining - paid;
          emit "APPLY" tx number currency paid
        end
      in
      (match reference with
       | Some number ->
           (match Hashtbl.find_opt balances number with
            | Some (invoice, balance)
              when invoice.customer = payer && invoice.currency = currency ->
                apply number balance
            | _ -> ())
       | None ->
           match Hashtbl.find_opt groups (payer, currency) with
           | None -> ()
           | Some group ->
               let rec allocate () =
                 match !group with
                 | invoice :: rest when !remaining > 0 ->
                     let _, balance = Hashtbl.find balances invoice.number in
                     apply invoice.number balance;
                     if !balance = 0 then begin
                       group := rest;
                       allocate ()
                     end
                 | _ -> ()
               in
               allocate ());
      if !remaining > 0 then emit "UNAPPLIED" tx "" currency !remaining
    end
  ) payments;
  List.iter (fun invoice ->
    let _, balance = Hashtbl.find balances invoice.number in
    if !balance > 0 then
      emit "OPEN" "" invoice.number invoice.currency !balance
  ) invoices
