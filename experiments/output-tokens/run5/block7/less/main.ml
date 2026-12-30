open Feed

type balance = { invoice : invoice; mutable outstanding : Money.t }

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n" kind tx number currency (Money.format amount)

let () =
  let bills =
    invoices Sys.argv.(1)
    |> List.map (fun (invoice : invoice) ->
           { invoice; outstanding = invoice.amount })
  in
  let by_number = Hashtbl.create 32 in
  let seen = Hashtbl.create 32 in
  List.iter (fun bill -> Hashtbl.add by_number bill.invoice.number bill) bills;
  let ordered =
    List.sort
      (fun a b ->
        let a, b = a.invoice, b.invoice in
        let order = String.compare a.due b.due in
        if order = 0 then String.compare a.number b.number else order)
      bills
  in
  print_endline "kind,transaction,invoice,currency,amount";
  payments Sys.argv.(2)
  |> List.iter (fun { tx; payer; currency; reference; amount } ->
         if Hashtbl.mem seen tx then emit "DUPLICATE" tx "" currency amount
         else (
           Hashtbl.add seen tx ();
           let remaining = ref amount in
           let apply bill =
             let { number; customer; currency = unit; _ } = bill.invoice in
             if customer = payer && unit = currency then (
               let paid = min !remaining bill.outstanding in
               if paid > 0 then (
                 bill.outstanding <- bill.outstanding - paid;
                 remaining := !remaining - paid;
                 emit "APPLY" tx number currency paid))
           in
           (match reference with
           | Some number -> Option.iter apply (Hashtbl.find_opt by_number number)
           | None ->
               let rec allocate = function
                 | bill :: rest when !remaining > 0 ->
                     apply bill;
                     allocate rest
                 | _ -> ()
               in
               allocate ordered);
           if !remaining > 0 then emit "UNAPPLIED" tx "" currency !remaining));
  List.iter
    (fun { invoice; outstanding } ->
      if outstanding > 0 then
        emit "OPEN" "" invoice.number invoice.currency outstanding)
    bills
