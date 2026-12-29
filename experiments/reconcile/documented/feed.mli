(** Read the two exported CSV files. *)

type invoice = {
  number : string;
  customer : string;
  currency : string;
  due : string;
  amount : Money.t;
}
(** One data row of the invoice export. [due] is the date text as written. *)

type payment = {
  tx : string;
  payer : string;
  currency : string;
  reference : string option;
  amount : Money.t;
}
(** One data row of the payment export. [reference] is [None] when the field
    is empty. *)

val invoices : string -> invoice list
(** [invoices path] reads the invoice export at [path]. The first line is the
    header and is skipped. Each later line becomes one invoice, in file order.
    Fields are split on commas and are not unquoted. Surrounding spaces and a
    trailing carriage return are removed from each line. A file with only a
    header, or an empty file, gives [[]].

    Raises [Sys_error] if the file cannot be read, [Invalid_argument] if a
    line does not have exactly five fields or its amount lacks two decimal
    places, and [Failure] if an amount is not a number. *)

val payments : string -> payment list
(** [payments path] reads the payment export at [path] with the same rules as
    {!invoices}. An empty reference field becomes [None]. Raises the same
    exceptions as {!invoices}. *)
