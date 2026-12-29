(* The one module that reads the file system. *)
[@@@ocai.edge]

type invoice = {
  number : string;
  customer : string;
  currency : string;
  due : string;
  amount : Money.t;
}

type payment = {
  tx : string;
  payer : string;
  currency : string;
  reference : string option;
  amount : Money.t;
}

let rows path parse =
  In_channel.with_open_bin path (fun ic ->
    ignore (In_channel.input_line ic);
    In_channel.fold_lines
      (fun acc row -> parse (String.split_on_char ',' (String.trim row)) :: acc)
      [] ic
    |> List.rev)

let invoices path =
  rows path (function
    | [number; customer; currency; due; amount] ->
        { number; customer; currency; due; amount = Money.parse amount }
    | _ -> invalid_arg "invoice row")

let payments path =
  rows path (function
    | [tx; payer; currency; ref_text; amount] ->
        let reference = if ref_text = "" then None else Some ref_text in
        { tx; payer; currency; reference; amount = Money.parse amount }
    | _ -> invalid_arg "payment row")
