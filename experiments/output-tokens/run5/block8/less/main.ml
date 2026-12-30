open Feed

let emit kind tx number currency amount =
  Printf.printf "%s,%s,%s,%s,%s\n" kind tx number currency (Money.format amount)

let () =
  let rows =
    invoices Sys.argv.(1)
    |> List.map (fun (invoice : invoice) -> invoice, ref invoice.amount)
  in
  let numbers = Hashtbl.create 64 in
  let groups = Hashtbl.create 64 in
  let seen = Hashtbl.create 64 in
  let group key =
    Option.value (Hashtbl.find_opt groups key) ~default:[]
  in
  rows
  |> List.sort (fun (a, _) (b, _) ->
       compare (b.due, b.number) (a.due, a.number))
  |> List.iter (fun ((invoice, _) as row) ->
       Hashtbl.add numbers invoice.number row;
       let key = invoice.customer, invoice.currency in
       Hashtbl.replace groups key (row :: group key));
  print_endline "kind,transaction,invoice,currency,amount";
  payments Sys.argv.(2)
  |> List.iter (fun { tx; payer; currency; reference; amount } ->
       if Hashtbl.mem seen tx then emit "DUPLICATE" tx "" currency amount
       else begin
         Hashtbl.add seen tx ();
         let remaining = ref amount in
         let apply (invoice, balance) =
           let paid = min !remaining !balance in
           if paid > 0 then begin
             balance := !balance - paid;
             remaining := !remaining - paid;
             emit "APPLY" tx invoice.number currency paid
           end
         in
         let key = payer, currency in
         (match reference with
          | Some number ->
              (match Hashtbl.find_opt numbers number with
               | Some ((invoice, _) as row)
                 when invoice.customer = payer && invoice.currency = currency ->
                   apply row
               | _ -> ())
          | None ->
              let rec allocate = function
                | ((_, balance) as row) :: rest when !remaining > 0 ->
                    apply row;
                    if !balance = 0 then allocate rest else row :: rest
                | pending -> pending
              in
              Hashtbl.replace groups key (allocate (group key)));
         if !remaining > 0 then emit "UNAPPLIED" tx "" currency !remaining
       end);
  List.iter (fun (invoice, balance) ->
    if !balance > 0 then emit "OPEN" "" invoice.number invoice.currency !balance)
    rows
