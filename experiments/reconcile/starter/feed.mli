(** Read the two exported CSV files, preserving data row order. *)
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

val invoices : string -> invoice list
val payments : string -> payment list
