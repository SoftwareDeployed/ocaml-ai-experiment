"""Time a pair of one-shot CLI agents, then grade their frozen OCaml programs."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import random
import re
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ARMS = ("plain", "ocai")
PROTOCOL = """
Return only the complete main.ml in one fenced ocaml block. Work in the current
project only. No network, outside files, project edits or additional packages.
Read-only inspection and Dune builds are allowed. The operator compiles your
answer and checks the example immediately; there is no second submission.
"""
ACCESS = {
    "plain": "Use only ordinary file, shell, OCaml and Dune tools. No skills.",
    "ocai": ("Use the same ordinary tools plus the local ./ocai CLI. First read "
             ".agents/skills/ocai/SKILL.md and use ./ocai map and ./ocai show "
             "to inspect the supplied APIs. No other skills."),
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def snapshot(folder):
    return {p.relative_to(folder).as_posix(): digest(p.read_bytes())
            for p in sorted(folder.rglob("*"))
            if "_build" not in p.relative_to(folder).parts and p.is_file()}


def prepare(project, arm):
    shutil.copytree(HERE / "starter", project, ignore=shutil.ignore_patterns("_build"))
    if arm == "ocai":
        subprocess.run([ROOT / "ocai", "bootstrap", project], check=True, cwd=ROOT)
    return snapshot(project)


def execute(command, cwd, deadline, stdin=b"", *, env=None):
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        raise TimeoutError
    with subprocess.Popen(command, cwd=cwd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, start_new_session=True, env=env) as child:
        try:
            out, err = child.communicate(stdin, timeout=remaining)
        except (subprocess.TimeoutExpired, KeyboardInterrupt) as ex:
            os.killpg(child.pid, signal.SIGKILL)
            child.communicate()
            if isinstance(ex, KeyboardInterrupt):
                raise
            raise TimeoutError from ex
    if time.monotonic() > deadline:
        raise TimeoutError
    return child.returncode, out, err


PI_TOOLS = "read,bash,ls"


def pi_command(model, tools=PI_TOOLS):
    return ["pi", "--print", "--mode", "json", "--no-session", "--no-context-files",
            "--no-skills", "--no-mcp", "--no-extensions", "--offline",
            "--tools", tools, "--model", model, "--thinking", "medium"]


def child_env(env):
    # Do not advertise the operator's session file, checkout or editor socket.
    return {k: v for k, v in env.items()
            if not k.startswith(("PI_SESSION_", "PI_IDE_", "PI_NVIM_", "NVIM"))
            and k not in {"PWD", "OLDPWD", "PI_TERMINAL_MUX", "VIM", "VIMRUNTIME"}}


def audit_session(events, project, request, sessions, tools=PI_TOOLS):
    """Check the JSON event stream before accepting a Pi submission."""
    headers = [e for e in events if e["type"] == "session"]
    if len(headers) != 1 or headers[0] is not events[0]:
        raise ValueError("expected one initial session header")
    header = headers[0]
    if not header.get("id") or header.get("parentSession") or header.get("cwd") != str(project.resolve()):
        raise ValueError("invalid or parented session")
    key = digest(header["id"].encode())
    if key in sessions:
        raise ValueError("reused session")
    sessions.add(key)
    messages = [e["message"] for e in events if e["type"] == "message_end"]
    roles = [msg["role"] for msg in messages]
    if roles[:3] != ["system", "user", "assistant"] or any(
            role not in ("assistant", "toolResult") for role in roles[3:]):
        raise ValueError("unexpected session history or follow-up")
    system = messages[0]
    sections = dict(system.get("sections", {}))
    # Pi 1.11: custom instructions, automatic skills and project context would
    # replace the standard sections or add to them. Only cwd should vary.
    if system.get("content") or set(sections) != {"preamble", "tools", "rules", "docs", "model", "cwd"}:
        raise ValueError("unexpected system context")
    del sections["cwd"]
    available = sorted(t["name"] for t in system.get("toolsAdded", []))
    if available != sorted(tools.split(",")):
        raise ValueError("unexpected session tools")
    content = messages[1]["content"]
    if isinstance(content, list) and len(content) == 1 and content[0].get("type") == "text":
        content = content[0]["text"]
    expected = request.decode().strip()
    if content != expected:
        raise ValueError("unexpected user prompt")
    return {"session_sha256": key, "request_sha256": digest(expected.encode()),
            "system_sha256": digest(json.dumps(sections, sort_keys=True).encode())}


def pi_answer(events, arm, result):
    """Keep only the final answer and counters, not transcripts or tool output."""
    calls, used, tokens = {}, set(), {"input": 0, "output": 0, "cacheRead": 0}
    final = None
    settled = False
    for event in events:
        if event["type"] == "tool_execution_start":
            calls[event["toolCallId"]] = event["args"]
        elif event["type"] == "tool_execution_end" and not event["isError"]:
            args = calls[event["toolCallId"]]
            if args.get("path", "").endswith(".agents/skills/ocai/SKILL.md"):
                used.add("skill")
            used.update(re.findall(r"\./ocai\s+(map|show)\b", args.get("command", "")))
        elif event["type"] == "message_end" and event["message"]["role"] == "assistant":
            msg = event["message"]
            result["model"] = msg["provider"] + "/" + msg["model"]
            for key in tokens:
                tokens[key] += msg.get("usage", {}).get(key, 0)
            if msg.get("stopReason") == "stop":
                final = "".join(x["text"] for x in msg["content"] if x["type"] == "text")
        elif event["type"] == "agent_settled":
            settled = not event["aborted"]
    result.update(calls=len(calls), tokens=tokens, workflow=sorted(used))
    if not settled or not final:
        raise ValueError("no final agent answer")
    if used != ({"skill", "map", "show"} if arm == "ocai" else set()):
        raise ValueError("workflow not followed")
    return final.encode()


def answer(stdout):
    text = stdout.decode().strip()
    block = re.fullmatch(r"```ocaml\s*\n(.*?)\n```", text, flags=re.DOTALL)
    if block:
        text = block[1]
    if not text or "```" in text:
        raise ValueError("missing or malformed submission")
    return (text + "\n").encode()


def sample(prompt):
    invoices, rest = prompt.split("\ninvoices.csv\n", 1)[1].split("\npayments.csv\n")
    payments, expected = rest.split("\nstdout\n")
    return invoices.encode(), payments.encode(), expected.encode()


def compile_source(project, source, deadline):
    # Never trust the agent's build products, Dune rules or other edits.
    shutil.copytree(HERE / "starter", project, ignore=shutil.ignore_patterns("_build"))
    (project / "main.ml").write_bytes(source)
    code, _, _ = execute(["dune", "build", "--root", ".", "main.exe"], project, deadline)
    if code:
        raise ValueError("build failed")
    return project / "_build/default/main.exe"


def request_for(prompt, arm):
    return (prompt + PROTOCOL + ACCESS[arm] + "\n").encode()


def run_one(command, arm, prompt, budget, scratch, artifact, pi, sessions):
    project = scratch / "project"
    original = prepare(project, arm)
    request = request_for(prompt, arm)
    invoices, payments, expected = sample(prompt)
    result = {"id": artifact.name, "pass": False, "status": "agent failed"}
    start = time.monotonic()
    deadline = start + budget
    try:
        code, stdout, _ = execute(command, project, deadline, request,
                                  env=child_env(os.environ) if pi else None)
        result["handoff_s"] = round(time.monotonic() - start, 3)
        if code:
            result["status"] = f"agent exit {code}"
            return result
        if pi:
            events = [json.loads(line) for line in stdout.split(b"\n") if line.strip()]
            result.update(audit_session(events, project, request, sessions))
            stdout = pi_answer(events, arm, result)
            if result["model"] != pi:
                raise ValueError("model mismatch")
        source = answer(stdout)
        result["source_sha256"] = digest(source)
        artifact.write_bytes(source)
        if snapshot(project) != original:
            raise ValueError("starter changed")
        build = scratch / "sample"
        exe = compile_source(build, source, deadline)
        (build / "invoices.csv").write_bytes(invoices)
        (build / "payments.csv").write_bytes(payments)
        code, out, err = execute([exe, "invoices.csv", "payments.csv"], build, deadline, env={})
        if code or err or out != expected:
            raise ValueError("example failed")
        result["status"] = "built"
    except TimeoutError:
        result["status"] = "timeout"
    except (ValueError, OSError) as e:
        result["status"] = str(e)
    finally:
        result["elapsed_s"] = round(time.monotonic() - start, 3)
    return result


def grade(result, artifact):
    if result["status"] != "built":
        return
    with tempfile.TemporaryDirectory() as tmp:
        deadline = time.monotonic() + 60
        try:
            source = artifact.read_bytes()
            if digest(source) != result["source_sha256"]:
                raise ValueError("submission changed")
            exe = compile_source(Path(tmp) / "check", source, deadline)
            code, out, _ = execute([sys.executable, HERE / "grade.py", exe], tmp, deadline)
            if code:
                result["status"] = "acceptance failed"
                return
            result["status"] = out.decode().strip()
            result["pass"] = True
        except (ValueError, OSError, TimeoutError):
            result["status"] = "grading error"


def summarize(pairs):
    ratios = []
    for pair in pairs:
        plain, enhanced = (pair[arm] for arm in ARMS)
        if plain["pass"] and enhanced["pass"]:
            a, b = plain["elapsed_s"], enhanced["elapsed_s"]
            pair["saved_s"] = round(a - b, 3)
            pair["speedup"] = round(a / b, 4)
            ratios.append(a / b)
    return {"passes": {arm: sum(p[arm]["pass"] for p in pairs) for arm in ARMS},
            "comparable_pairs": len(ratios),
            "median_speedup": round(statistics.median(ratios), 4) if ratios else None}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="new results directory")
    parser.add_argument("--pairs", type=int, default=1)
    parser.add_argument("--timeout", type=int, default=240, help="seconds per submission")
    parser.add_argument("--seed", type=int, default=0, help="randomize the first arm")
    parser.add_argument("--pi", metavar="PROVIDER/MODEL", help="use a fresh Pi session and audit tool use")
    parser.add_argument("agent", nargs=argparse.REMAINDER, help="alternatively: -- AGENT [ARG ...]")
    args = parser.parse_args()
    command = args.agent[1:] if args.agent[:1] == ["--"] else args.agent
    if bool(command) == bool(args.pi) or min(args.pairs, args.timeout) <= 0:
        parser.error("provide either --pi PROVIDER/MODEL or -- AGENT ... and positive limits")
    if args.pi:
        command = pi_command(args.pi)
    if not shutil.which(command[0]):
        parser.error("agent executable not found")
    os.environ.update(DUNE_CACHE="disabled", DUNE_PROFILE="dev")
    out = args.out.resolve()
    if HERE / "starter" in out.parents:
        parser.error("results cannot be stored in the starter")
    out.mkdir(mode=0o700, parents=True, exist_ok=False)
    prompt = (HERE / "prompt.md").read_text()
    pairs = []
    run = {"prompt_sha256": digest(prompt.encode()), "starter": snapshot(HERE / "starter"),
           "runner_sha256": digest(Path(__file__).read_bytes()),
           "pi": args.pi,
           "grader_sha256": digest((HERE / "grade.py").read_bytes()),
           "ocaml": subprocess.check_output(["ocamlc", "-version"], text=True).strip(),
           "dune": subprocess.check_output(["dune", "--version"], text=True).strip(),
           "seed": args.seed, "timeout_s": args.timeout, "pairs": pairs}
    sessions = set()
    first = random.Random(args.seed).randrange(2)
    for i in range(args.pairs):
        order = ARMS if (first + i) % 2 == 0 else ARMS[::-1]
        pair = {"order": list(order)}
        for arm in order:
            artifact = out / (os.urandom(6).hex() + ".ml")
            with tempfile.TemporaryDirectory() as tmp:
                pair[arm] = run_one(command, arm, prompt, args.timeout, Path(tmp), artifact,
                                    args.pi, sessions)
                row = pair[arm]
                if "system_sha256" in row:
                    expected = run.setdefault("system_sha256", row["system_sha256"])
                    if row["system_sha256"] != expected:
                        row["status"] = "system context changed"
        # Neither the other agent nor the grader receives a previous verdict.
        for submission in sorted((pair[a] for a in ARMS), key=lambda r: r["id"]):
            grade(submission, out / submission["id"])
        pairs.append(pair)
        run["summary"] = summarize(pairs)
        (out / "results.json").write_text(json.dumps(run, indent=2) + "\n")
        print(json.dumps(pair), flush=True)
    print(json.dumps(run["summary"]))
    return 0 if run["summary"]["comparable_pairs"] == args.pairs else 1


if __name__ == "__main__":
    sys.exit(main())
