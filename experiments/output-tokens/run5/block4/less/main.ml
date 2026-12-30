open Feed

type balance = { invoice : invoice; mutable remaining : Money.t }

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n" kind tx number currency (Money.format amount)

let () =
  let balances =
    invoices Sys.argv.(1)
    |> List.map (fun (invoice : invoice) ->
           { invoice; remaining = invoice.amount })
  in
  let payments = payments Sys.argv.(2) in
  let numbers = Hashtbl.create 64 in
  let groups = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in
  balances
  |> List.sort (fun a b ->
         let order = String.compare a.invoice.due b.invoice.due in
         if order <> 0 then order
         else String.compare a.invoice.number b.invoice.number)
  |> List.iter (fun balance ->
         let { number; customer; currency; _ } = balance.invoice in
         Hashtbl.add numbers number balance;
         let key = customer, currency in
         let queue =
           match Hashtbl.find_opt groups key with
           | Some queue -> queue
           | None ->
               let queue = Queue.create () in
               Hashtbl.add groups key queue;
               queue
         in
         Queue.add balance queue);
  print_endline "kind,transaction,invoice,currency,amount";
  List.iter
    (fun { tx; payer; currency; reference; amount } ->
      if Hashtbl.mem seen tx then emit "DUPLICATE" tx "" currency amount
      else (
        Hashtbl.add seen tx ();
        let left = ref amount in
        let apply balance =
          let paid = min !left balance.remaining in
          if paid > 0 then (
            balance.remaining <- balance.remaining - paid;
            left := !left - paid;
            emit "APPLY" tx balance.invoice.number currency paid)
        in
        (match reference with
        | Some number ->
            (match Hashtbl.find_opt numbers number with
            | Some balance
              when balance.invoice.customer = payer
                   && balance.invoice.currency = currency ->
                apply balance
            | _ -> ())
        | None ->
            (match Hashtbl.find_opt groups (payer, currency) with
            | None -> ()
            | Some queue ->
                while !left > 0 && not (Queue.is_empty queue) do
                  let balance = Queue.peek queue in
                  apply balance;
                  if balance.remaining = 0 then ignore (Queue.take queue)
                done));
        if !left > 0 then emit "UNAPPLIED" tx "" currency !left))
    payments;
  List.iter
    (fun { invoice; remaining } ->
      if remaining > 0 then emit "OPEN" "" invoice.number invoice.currency remaining)
    balances
