"""Offline regression checks, without an agent subscription or network."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

import grade
import replay
import run


class Benchmark(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name)

    def test_matching_starts(self):
        plain = run.prepare(self.work / "a", "plain")
        ocai = run.prepare(self.work / "b", "ocai")
        self.assertEqual(plain, {k: v for k, v in ocai.items()
                                 if k != "ocai" and not k.startswith(".agents/")})
        self.assertTrue({"ocai", ".agents/skills/ocai/SKILL.md"} <= ocai.keys())
        self.assertEqual(set(plain), {"dune-project", "dune", "main.ml", "money.ml",
                                      "money.mli", "feed.ml", "feed.mli"})
        self.assertFalse(any(self.work.rglob("_build")))

    def test_release_of_answer(self):
        self.assertEqual(run.answer(b"```ocaml\nlet () = ()\n```"), b"let () = ()\n")
        with self.assertRaises(ValueError):
            run.answer(b"```ocaml\na\n```\n```ocaml\nb\n```")

    def test_access_check(self):
        messages = [
            {"type": "message_end", "message": {"role": "assistant", "provider": "demo",
             "model": "model", "stopReason": "stop", "content": [{"type": "text", "text": "abc"}]}},
            {"type": "agent_settled", "aborted": False},
        ]
        self.assertEqual(run.pi_answer(messages, "plain", {}), b"abc")
        with self.assertRaises(ValueError):
            run.pi_answer(messages, "ocai", {})
        for i, args in enumerate([{"path": ".agents/skills/ocai/SKILL.md"},
                                  {"command": "./ocai map && ./ocai show Feed"}]):
            messages[0:0] = [{"type": "tool_execution_start", "toolCallId": i, "args": args},
                             {"type": "tool_execution_end", "toolCallId": i, "isError": False}]
        self.assertEqual(run.pi_answer(messages, "ocai", {}), b"abc")
        with self.assertRaises(ValueError):
            run.pi_answer(messages, "plain", {})

    def test_clean_pi_sessions(self):
        # A single ephemeral header and exactly the task sent to this child.
        header = {"type": "session", "id": "abc", "cwd": str(self.work)}
        sections = dict.fromkeys(("preamble", "rules", "docs", "tools", "model", "cwd"), "test")
        system = {"type": "message_end", "message": {"role": "system", "sections": sections,
                  "toolsAdded": [{"name": name} for name in ("bash", "ls", "read")]}}
        user = {"type": "message_end", "message": {"role": "user",
                "content": [{"type": "text", "text": "task"}]}}
        assistant = {"type": "message_end", "message": {"role": "assistant"}}
        events = [header, system, user, assistant]
        sessions = set()

        def audit(stream):
            return run.audit_session(stream, self.work, b"task\n", sessions)

        evidence = audit(events)
        self.assertEqual(evidence["session_sha256"], run.digest(b"abc"))
        self.assertEqual(evidence["request_sha256"], run.digest(b"task"))
        with self.assertRaisesRegex(ValueError, "reused"):
            audit(events)
        for corrupt in [events[1:], [dict(header, parentSession="outer"), *events[1:]],
                        [dict(header, cwd="/"), *events[1:]], [header, *events],
                        [header, system, assistant, user], events + [user],
                        [header, system, {"type": "message_end", "message":
                         {"role": "user", "content": "task and previous solution"}}, assistant],
                        [header, {"type": "message_end", "message":
                         dict(system["message"], toolsAdded=[])}, user, assistant],
                        [header, {"type": "message_end", "message":
                         dict(system["message"], sections=dict(sections, skills="foo"))},
                         user, assistant]]:
            sessions.clear()
            with self.assertRaises(ValueError):
                audit(corrupt)

    def test_child_process_isolation(self):
        command = run.pi_command("demo/model")
        for option in ("--no-session", "--no-context-files", "--no-skills",
                       "--no-extensions", "--no-mcp", "--offline"):
            self.assertIn(option, command)
        self.assertEqual(command[command.index("--tools") + 1], "read,bash,ls")
        inherited = {"PI_SESSION_ID": "parent", "PI_SESSION_FILE": "parent.jsonl",
                     "PI_IDE_LOCK_DIR": "lock", "PI_NVIM_PLUGIN": "1", "NVIM": "socket",
                     "OLDPWD": "/parent", "PWD": "/parent", "PATH": "/bin"}
        self.assertEqual(run.child_env(inherited), {"PATH": "/bin"})

    def test_summary_excludes_incomplete(self):
        def row(t, ok=True):
            return {"pass": ok, "elapsed_s": t}
        pairs = [{"plain": row(10), "ocai": row(5)},
                 {"plain": row(9), "ocai": row(1, False)},
                 {"plain": row(4), "ocai": row(8)}]
        self.assertEqual(run.summarize(pairs),
                         {"passes": {"plain": 3, "ocai": 2}, "comparable_pairs": 2,
                          "median_speedup": 1.25})
        self.assertNotIn("speedup", pairs[1])
        self.assertEqual(pairs[2]["saved_s"], -4)
        self.assertIsNone(run.summarize([pairs[1]])["median_speedup"])

    def test_sample_is_not_acceptance(self):
        prompt = (run.HERE / "prompt.md").read_text()
        expected = grade.report(*next(grade.cases()))
        self.assertEqual(expected.encode(), run.sample(prompt)[2])
        self.assertEqual(len(list(grade.cases())), 48)
        # A constant report passes the example but must never earn a speedup.
        source = "let () = print_string {|" + expected + "|}"
        out = self.work / "results"
        agent = [sys.executable, "-c", f"print({source!r})"]
        p = subprocess.run([run.ROOT / "ocai", "benchmark", "run", "--out", out, "--", *agent],
                           cwd=run.ROOT, capture_output=True, text=True)
        self.assertEqual(p.returncode, 1, p.stderr)
        data = json.loads((out / "results.json").read_text())
        for arm in run.ARMS:
            row = data["pairs"][0][arm]
            self.assertEqual(row["status"], "acceptance failed")
            self.assertGreater(row["elapsed_s"], row["handoff_s"])
        self.assertEqual(data["summary"]["comparable_pairs"], 0)

    def test_recorded_implementations(self):
        for name, ratio, delta in [("pilot", "0.8755x", "3.35 s"),
                                   ("batched", "0.8830x", "3.34 s"),
                                   ("no-ide", "0.9469x", "1.32 s"),
                                   ("audited", "0.8802x", "3.24 s")]:
            with self.subTest(archive=name):
                folder = run.HERE / name
                before = run.snapshot(folder)
                command = [run.ROOT / "ocai", "benchmark", "replay"]
                if name != "pilot":  # The original run remains the default.
                    command.append(folder)
                p = subprocess.run(command, cwd=run.ROOT, capture_output=True, text=True)
                self.assertEqual(p.returncode, 0, p.stderr)
                self.assertEqual(p.stdout.count("48/48 reports passed"), 8)
                self.assertIn("4/4 comparable pairs", p.stdout)
                self.assertIn(ratio, p.stdout)
                self.assertIn(delta + " longer", p.stdout)
                self.assertEqual("8 distinct session fingerprints" in p.stdout, name == "audited")
                self.assertEqual(before, run.snapshot(folder))

    def test_replay_checks_session_evidence(self):
        folder = run.HERE / "audited"
        original = json.loads((folder / "results.json").read_text())
        self.assertEqual(original["runner_sha256"], run.digest((run.HERE / "run.py").read_bytes()))
        first = original["pairs"][0]["plain"]
        for field, value in [("session_sha256", first["session_sha256"]),
                             ("system_sha256", "0" * 64),
                             ("request_sha256", first["request_sha256"])]:
            with self.subTest(field=field):
                data = json.loads((folder / "results.json").read_text())
                data["pairs"][0]["ocai"][field] = value
                with self.assertRaisesRegex(ValueError, "reused session|context mismatch"):
                    replay.validate(folder, data)
        original["runner_sha256"] = replay.LEGACY_RUNNER
        with self.assertRaisesRegex(ValueError, "unexpected context audit"):
            replay.validate(folder, original)

    def test_same_benchmark_conditions(self):
        def conditions(name):
            record = json.loads((run.HERE / name / "results.json").read_text())
            del record["summary"]
            record["order"] = [pair["order"] for pair in record.pop("pairs")]
            return record

        original = conditions("pilot")
        self.assertEqual(original, conditions("batched"))
        self.assertEqual(original, conditions("no-ide"))
        audited = conditions("audited")
        # Only the new runner records the common system context.
        self.assertTrue(audited.pop("system_sha256"))
        self.assertNotEqual(original.pop("runner_sha256"), audited.pop("runner_sha256"))
        self.assertEqual(original, audited)

    def test_replay_rejects_bad_evidence(self):
        pilot = run.HERE / "pilot"
        data = json.loads((pilot / "results.json").read_text())
        row = data["pairs"][0]["plain"]
        source = (pilot / row["id"]).read_bytes()
        target = self.work / row["id"]

        def reject(reason):
            (self.work / "results.json").write_text(json.dumps(data))
            p = subprocess.run([run.ROOT / "ocai", "benchmark", "replay", self.work],
                               cwd=run.ROOT, capture_output=True, text=True)
            self.assertNotEqual(p.returncode, 0)
            self.assertIn(reason, p.stderr)
            self.assertNotIn("median speedup", p.stdout)

        data["pairs"][1]["order"].reverse()
        reject("invalid run order")
        data["pairs"][1]["order"].reverse()
        row["pass"] = False
        reject("incomplete run")
        row["pass"] = True
        reject("missing submission")
        target.write_bytes(source + b"(* edited *)")
        reject("source hash mismatch")
        target.write_bytes(source)
        row["id"] = "../outside.ml"
        reject("invalid submission ID")
        row["id"] = target.name
        data["pairs"][0]["speedup"] = 8.0
        reject("pair statistics mismatch")
        data["prompt_sha256"] = "0" * 64
        reject("prompt hash mismatch")

    def test_invoice_demo(self):
        # Both demo executables must use the archived answers, not a new solution.
        pilot = run.HERE / "pilot"
        pair = json.loads((pilot / "results.json").read_text())["pairs"][1]
        bills, deposits, sample = run.sample((run.HERE / "prompt.md").read_text())
        self.assertEqual((run.HERE / "sample/invoices.csv").read_bytes(), bills)
        self.assertEqual((run.HERE / "sample/payments.csv").read_bytes(), deposits)

        def demo(*args):
            return subprocess.run([run.ROOT / "ocai", "demo", "reconcile", *args],
                                  cwd=run.ROOT, capture_output=True, timeout=30)

        example = demo()
        self.assertEqual(example.returncode, 0, example.stderr)
        self.assertEqual(example.stdout, sample)
        for arm, target in (("plain", "plain"), ("ocai", "with_ocai")):
            built = run.ROOT / "_build/default/experiments/reconcile" / (target + ".ml")
            self.assertEqual(built.read_bytes(), (pilot / pair[arm]["id"]).read_bytes())

        invoices = self.work / "unpaid bills.csv"
        payments = self.work / "bank transactions.csv"
        invoices.write_text(grade.INVOICES + "\nA,C,EUR,2026-06-01,7.50\n")
        payments.write_text(grade.PAYMENTS + "\nP,C,EUR,,2.20\nP,C,EUR,,2.20\n")
        expected = (grade.HEADER + "\nAPPLY,P,A,EUR,2.20\nDUPLICATE,P,,EUR,2.20\n"
                    "OPEN,,A,EUR,5.30\n").encode()
        before = run.snapshot(self.work)
        for mode in ("plain", "ocai", "both"):
            result = demo(mode, invoices, payments)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, expected)
        self.assertEqual(before, run.snapshot(self.work))
        for args in [("unknown",), ("both", invoices), ("ocai", invoices, "missing.csv")]:
            result = demo(*args)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, b"")

    def test_deadline(self):
        with self.assertRaises(TimeoutError):
            run.execute([sys.executable, "-c", "while True: pass"], self.work,
                        time.monotonic() + 0.1)


if __name__ == "__main__":
    unittest.main()
