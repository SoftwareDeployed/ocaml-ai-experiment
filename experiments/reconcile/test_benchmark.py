"""Offline regression checks, without an agent subscription or network."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

import grade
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
        def output():
            return "\n".join(json.dumps(m) for m in messages).encode()
        self.assertEqual(run.pi_answer(output(), "plain", {}), b"abc")
        with self.assertRaises(ValueError):
            run.pi_answer(output(), "ocai", {})
        for i, args in enumerate([{"path": ".agents/skills/ocai/SKILL.md"},
                                  {"command": "./ocai map && ./ocai show Feed"}]):
            messages[0:0] = [{"type": "tool_execution_start", "toolCallId": i, "args": args},
                             {"type": "tool_execution_end", "toolCallId": i, "isError": False}]
        self.assertEqual(run.pi_answer(output(), "ocai", {}), b"abc")
        with self.assertRaises(ValueError):
            run.pi_answer(output(), "plain", {})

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
        p = subprocess.run([sys.executable, run.__file__, "--out", out, "--", *agent],
                           capture_output=True, text=True)
        self.assertEqual(p.returncode, 1, p.stderr)
        data = json.loads((out / "results.json").read_text())
        for arm in run.ARMS:
            row = data["pairs"][0][arm]
            self.assertEqual(row["status"], "acceptance failed")
            self.assertGreater(row["elapsed_s"], row["handoff_s"])
        self.assertEqual(data["summary"]["comparable_pairs"], 0)

    def test_recorded_implementations(self):
        # Replay the two original pair-2 submissions, outside the agent project.
        pilot = run.HERE / "pilot"
        data = json.loads((pilot / "results.json").read_text())
        self.assertEqual(run.snapshot(run.HERE / "starter"), data["starter"])
        self.assertEqual(run.digest((run.HERE / "prompt.md").read_bytes()), data["prompt_sha256"])
        for arm in run.ARMS:
            with self.subTest(arm=arm):
                row = data["pairs"][1][arm]
                artifact = pilot / row["id"]
                self.assertEqual(run.digest(artifact.read_bytes()), row["source_sha256"])
                result = {"status": "built", "source_sha256": row["source_sha256"]}
                run.grade(result, artifact)
                self.assertEqual(result["status"], "48/48 reports passed")
                self.assertTrue(result["pass"])

    def test_deadline(self):
        with self.assertRaises(TimeoutError):
            run.execute([sys.executable, "-c", "while True: pass"], self.work,
                        time.monotonic() + 0.1)


if __name__ == "__main__":
    unittest.main()
