"""Operator-only black-box checks. No project code is imported into this process."""

import random
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

HEADER = "kind,transaction,invoice,currency,amount"
INVOICES = "number,customer,currency,due,amount"
PAYMENTS = "tx,payer,currency,reference,amount"


def money(cents):
    return f"{cents // 100}.{cents % 100:02}"


def report(invoices, payments):
    """Reference allocation in integer cents, independent of the submitted code."""
    output = [HEADER]
    balance = {number: amount for number, _, _, _, amount in invoices}
    ordered = sorted(invoices, key=lambda row: (row[3], row[0]))
    seen = set()
    for tx, payer, currency, reference, amount in payments:
        if tx in seen:
            output.append(f"DUPLICATE,{tx},,{currency},{money(amount)}")
            continue
        seen.add(tx)
        for number, customer, unit, _, _ in ordered:
            if (customer, unit) != (payer, currency) or reference not in ("", number):
                continue
            paid = min(amount, balance[number])
            if paid:
                output.append(f"APPLY,{tx},{number},{unit},{money(paid)}")
                balance[number] -= paid
                amount -= paid
        if amount:
            output.append(f"UNAPPLIED,{tx},,{currency},{money(amount)}")
    for number, _, unit, _, _ in invoices:
        if balance[number]:
            output.append(f"OPEN,,{number},{unit},{money(balance[number])}")
    return "\n".join(output) + "\n"


def cases():
    bills = [("B", "Acme", "USD", "2026-05-31", 4500),
             ("A", "Acme", "USD", "2026-04-01", 2050)]
    deposits = [("T1", "Acme", "USD", "", 3000), ("T2", "Acme", "USD", "A", 100)]
    yield bills, deposits
    yield [], []
    yield bills, []
    yield [], deposits + deposits
    yield bills, [("A", "Acme", "USD", "B", 4501), ("A", "other", "EUR", "", 8)]
    yield bills, [("P", "acme", "USD", "A", 1), ("P", "Acme", "USD", "", 2),
                  ("p", "Acme", "EUR", "B", 3), ("Q", "Acme", "USD", "BAD", 4)]
    yield [(n, "X", "EUR", "2027-01-01", 1) for n in ("2", "10", "1")], [
        ("P", "X", "EUR", "", 2)]
    yield [("big", "X", "GBP", "2026-10-11", 9007199254740993)], [
        ("P", "X", "GBP", "", 1), ("Q", "X", "GBP", "", 9999999999999999)]

    rng = random.Random(614)
    for _ in range(40):
        bills = [(f"I-{i}", rng.choice("ABC"), rng.choice(["USD", "EUR"]),
                  f"2026-05-0{rng.randint(1, 4)}", rng.randint(1, 10000))
                 for i in range(rng.randint(4, 32))]
        rng.shuffle(bills)
        deposits = []
        for i in range(40):
            number, customer, unit, _, _ = rng.choice(bills)
            tx = f"T-{i}" if i < 30 else f"T-{rng.randrange(30)}"
            ref = rng.choice(["", "", number, "missing", rng.choice(bills)[0]])
            deposits.append((tx, customer, unit, ref, rng.randint(1, 15000)))
        yield bills, deposits


def csv(header, rows):
    return header + "\n" + "".join(
        ",".join([*row[:-1], money(row[-1])]) + "\n" for row in rows)


def check(exe):
    # Pin the oracle to the prompt's example, not just its own generated data.
    example = Path(__file__).with_name("prompt.md").read_text().split("\nstdout\n")[1]
    assert report(*next(cases())) == example
    with TemporaryDirectory() as tmp:
        for n, (bills, deposits) in enumerate(cases(), start=1):
            a = Path(tmp, "billing.csv")
            b = Path(tmp, "bank.csv")
            a.write_text(csv(INVOICES, bills))
            b.write_text(csv(PAYMENTS, deposits))
            p = subprocess.run([exe, a, b], cwd=tmp, capture_output=True, timeout=3, env={})
            if p.returncode or p.stderr or p.stdout != report(bills, deposits).encode():
                raise SystemExit(f"case {n} failed (exit {p.returncode})")
    print(f"{n}/{n} reports passed")


if __name__ == "__main__":
    import sys

    check(Path(sys.argv[1]).resolve())
