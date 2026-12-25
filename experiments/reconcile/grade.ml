(* Independent of the starter and of the candidate under test. *)
let money n = Printf.sprintf "%d.%02d" (n / 100) (n mod 100)

let csv header rows =
  let out = Buffer.create 1024 in
  Buffer.add_string out (header ^ "\n");
  List.iter (fun (a,b,c,d,n) ->
    Printf.bprintf out "%s,%s,%s,%s,%s\n" a b c d (money n)) rows;
  Buffer.contents out

let report invoices payments =
  let out = Buffer.create 1024 in
  Buffer.add_string out "kind,transaction,invoice,currency,amount\n";
  let emit kind tx number currency n =
    Printf.bprintf out "%s,%s,%s,%s,%s\n" kind tx number currency (money n)
  in
  let balances = List.map (fun (number,customer,unit,due,n) ->
      (due,number), customer, unit, ref n) invoices in
  let ordered = List.sort (fun (a,_,_,_) (b,_,_,_) -> compare a b) balances in
  let seen = Hashtbl.create 32 in
  List.iter (fun (tx,payer,currency,reference,amount) ->
    if Hashtbl.mem seen tx then emit "DUPLICATE" tx "" currency amount
    else begin
      Hashtbl.add seen tx ();
      let left = ref amount in
      List.iter (fun ((_,number),customer,unit,balance) ->
        if customer = payer && unit = currency &&
           (reference = "" || reference = number) then begin
          let paid = min !left !balance in
          if paid > 0 then emit "APPLY" tx number unit paid;
          balance := !balance - paid;
          left := !left - paid
        end) ordered;
      if !left > 0 then emit "UNAPPLIED" tx "" currency !left
    end) payments;
  List.iter (fun ((_,number),_,unit,balance) ->
    if !balance > 0 then emit "OPEN" "" number unit !balance) balances;
  Buffer.contents out

let edge_cases =
  let bills = ["B","Acme","USD","2026-05-31",4500;
               "A","Acme","USD","2026-04-01",2050] in
  let deposits = ["T1","Acme","USD","",3000; "T2","Acme","USD","A",100] in
  [ bills, deposits;
    [], [];
    bills, [];
    [], deposits @ deposits;
    bills, ["A","Acme","USD","B",4501; "A","other","EUR","",8];
    bills, ["P","acme","USD","A",1; "P","Acme","USD","",2;
            "p","Acme","EUR","B",3; "Q","Acme","USD","BAD",4];
    List.map (fun n -> n,"X","EUR","2027-01-01",1) ["2";"10";"1"],
      ["P","X","EUR","",2];
    ["big","X","GBP","2026-10-11",9007199254740993],
      ["P","X","GBP","",1; "Q","X","GBP","",9999999999999999] ]

(* Frozen inputs only: 40 historical batches from the original seed 614.
   Each row is the four text fields followed by integer cents. *)
let cases () =
  let row = function
    | `List [`String a; `String b; `String c; `String d; `Int n] -> a,b,c,d,n
    | _ -> failwith "invalid corpus row"
  in
  let batch = function
    | `List [`List bills; `List deposits] -> List.map row bills, List.map row deposits
    | _ -> failwith "invalid corpus batch"
  in
  match Yojson.Basic.from_file "experiments/reconcile/cases/batches.json" with
  | `List batches when List.length batches = 40 -> edge_cases @ List.map batch batches
  | _ -> failwith "expected 40 historical batches"

let inputs (bills,deposits) =
  csv "number,customer,currency,due,amount" bills,
  csv "tx,payer,currency,reference,amount" deposits

let check ~prompt run =
  let cases = cases () in
  let example = "\nstdout\n" ^ (let a,b = List.hd cases in report a b) in
  if not (String.ends_with ~suffix:example prompt) then
    failwith "case 1 failed: oracle disagrees with prompt";
  List.iteri (fun i ((bills,deposits) as case) ->
    let invoices,payments = inputs case in
    try
      if run ~invoices ~payments <> report bills deposits then
        failwith "stdout mismatch"
    with Failure reason ->
      failwith (Printf.sprintf "case %d failed: %s" (i + 1) reason)) cases;
  "48/48 reports passed"
