open Feed

type account = {
  invoice : invoice;
  mutable balance : Money.t;
}

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n" kind tx number currency (Money.format amount)

let () =
  let accounts =
    invoices Sys.argv.(1)
    |> List.map (fun (invoice : invoice) ->
         { invoice; balance = invoice.amount })
  in
  let payments = payments Sys.argv.(2) in
  let numbers = Hashtbl.create 64 in
  let groups = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in
  let compare_accounts a b =
    let a = a.invoice and b = b.invoice in
    let order = String.compare a.due b.due in
    if order <> 0 then order else String.compare a.number b.number
  in
  accounts
  |> List.sort compare_accounts
  |> List.rev
  |> List.iter (fun account ->
       let { number; customer; currency; _ } = account.invoice in
       Hashtbl.add numbers number account;
       let key = customer, currency in
       let group = Option.value (Hashtbl.find_opt groups key) ~default:[] in
       Hashtbl.replace groups key (account :: group));
  print_endline "kind,transaction,invoice,currency,amount";
  List.iter (fun { tx; payer; currency; reference; amount } ->
    if Hashtbl.mem seen tx then
      emit "DUPLICATE" tx "" currency amount
    else begin
      Hashtbl.add seen tx ();
      let remaining = ref amount in
      let apply account =
        let paid = min !remaining account.balance in
        if paid > 0 then begin
          account.balance <- account.balance - paid;
          remaining := !remaining - paid;
          emit "APPLY" tx account.invoice.number currency paid
        end
      in
      (match reference with
       | Some number ->
           (match Hashtbl.find_opt numbers number with
            | Some account when account.invoice.customer = payer
                             && account.invoice.currency = currency ->
                apply account
            | _ -> ())
       | None ->
           let key = payer, currency in
           let rec allocate = function
             | account :: rest when !remaining > 0 ->
                 apply account;
                 if account.balance = 0 then allocate rest
                 else account :: rest
             | rest -> rest
           in
           Option.iter (fun group ->
             Hashtbl.replace groups key (allocate group))
             (Hashtbl.find_opt groups key));
      if !remaining > 0 then emit "UNAPPLIED" tx "" currency !remaining
    end) payments;
  List.iter (fun { invoice; balance } ->
    if balance > 0 then emit "OPEN" "" invoice.number invoice.currency balance)
    accounts
