Build an OCaml command-line tool to reconcile a small business's invoices against a bank export. Implement main.ml using the supplied Feed and Money modules and the OCaml standard library. No other files or packages.

Run as: ./main.exe invoices.csv payments.csv
Both files have headers. Data is valid, unquoted CSV. IDs are nonempty, case-sensitive ASCII letters, digits or hyphens. Invoice numbers are unique. Dates use YYYY-MM-DD. Amounts are positive, fit in OCaml int cents and have exactly two decimal places. Either file may have no data rows.

Print exactly one CSV report to stdout, starting with:
kind,transaction,invoice,currency,amount

Process payments in file order, starting with every invoice fully outstanding:
- Only the first occurrence of a transaction ID counts, even if unmatched. For each repeat emit DUPLICATE with that row's transaction, currency and full amount; leave invoice blank and do not apply it.
- A payment may only pay invoices for the same customer and currency. A nonempty reference restricts it to that invoice number. Never fall back to other invoices for a bad reference, an already paid invoice or a surplus.
- For a blank reference, pay eligible outstanding invoices in ascending due date, breaking ties by ascending invoice number (string order).
- Apply as much as possible to each eligible invoice, never below zero. Emit APPLY with transaction, invoice, currency and amount for each nonzero allocation, in allocation order. Then emit UNAPPLIED for any remainder, with invoice blank.
- After all payments, emit OPEN for each positive outstanding balance in original invoice file order, with transaction blank.

Every row has five fields. Use exactly two decimal places, no extra text or blank lines. For example:

invoices.csv
number,customer,currency,due,amount
B,Acme,USD,2026-05-31,45.00
A,Acme,USD,2026-04-01,20.50

payments.csv
tx,payer,currency,reference,amount
T1,Acme,USD,,30.00
T2,Acme,USD,A,1.00

stdout
kind,transaction,invoice,currency,amount
APPLY,T1,A,USD,20.50
APPLY,T1,B,USD,9.50
UNAPPLIED,T2,,USD,1.00
OPEN,,B,USD,35.50
