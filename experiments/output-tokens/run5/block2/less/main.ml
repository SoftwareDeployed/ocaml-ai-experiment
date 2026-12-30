open Feed

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n" kind tx number currency (Money.format amount)

let () =
  let bills = invoices Sys.argv.(1) in
  let transfers = payments Sys.argv.(2) in
  let balances = Hashtbl.create 64 in
  let groups = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in
  let compare_due a b =
    match String.compare a.due b.due with
    | 0 -> String.compare a.number b.number
    | n -> n
  in
  bills |> List.sort compare_due |> List.rev |> List.iter (fun bill ->
    let key = bill.customer, bill.currency in
    let balance = ref bill.amount in
    Hashtbl.add balances bill.number (key, balance);
    let group = Option.value (Hashtbl.find_opt groups key) ~default:[] in
    Hashtbl.replace groups key ((bill.number, balance) :: group));
  print_endline "kind,transaction,invoice,currency,amount";
  List.iter (fun { tx; payer; currency; reference; amount } ->
    if Hashtbl.mem seen tx then
      emit "DUPLICATE" tx "" currency amount
    else begin
      Hashtbl.add seen tx ();
      let key = payer, currency in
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
            | Some (owner, balance) when owner = key -> apply number balance
            | _ -> ())
       | None ->
           let rec allocate = function
             | (number, balance) :: rest as group when !remaining > 0 ->
                 apply number balance;
                 if !balance = 0 then allocate rest else group
             | group -> group
           in
           Option.iter (fun group ->
             Hashtbl.replace groups key (allocate group))
             (Hashtbl.find_opt groups key));
      if !remaining > 0 then emit "UNAPPLIED" tx "" currency !remaining
    end) transfers;
  List.iter (fun bill ->
    let _, balance = Hashtbl.find balances bill.number in
    if !balance > 0 then emit "OPEN" "" bill.number bill.currency !balance)
    bills
