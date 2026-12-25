"""Merlin single-query adapter. ./ocai checks the command and argument count."""

import json
import os
import re
import subprocess
import sys
from pathlib import Path


def fail(message, status=1):
    print(f"ocai: {message}", file=sys.stderr)
    sys.exit(status)


def query(command, path, position=None):
    source = path.read_bytes()
    if position is not None:
        if not re.fullmatch(r"[0-9]+:[0-9]+", position):
            fail("expected LINE:COL (1-based line, 0-based byte column)", 2)
        line, col = map(int, position.split(":"))
        lines = source.split(b"\n")
        if not 1 <= line <= len(lines) or col > len(lines[line - 1].rstrip(b"\r")):
            fail(f"{path}:{position}: position outside file", 2)

    if command == "refs":
        subprocess.run(["dune", "build", "@ocaml-index"], check=True)

    args = {
        "type": ["type-enclosing", "-position", position],
        "definition": ["locate", "-look-for", "ml", "-position", position],
        "refs": ["occurrences", "-identifier-at", position, "-scope", "project"],
        "holes": ["holes"],
    }[command]
    result = subprocess.run(
        ["ocamlmerlin", "single", *args, "-filename", str(path.absolute())],
        input=source, stdout=subprocess.PIPE, check=True,
    )
    reply = json.loads(result.stdout)
    if reply["class"] != "return":
        fail(reply["value"])
    return reply["value"]


def display(command, path, value):
    if command == "type":
        if not value:
            fail("no enclosing type")
        print(value[0]["type"])
        return
    if command == "definition":
        if isinstance(value, str):
            fail(value)
        value = [value]
    if command == "refs" and not value:
        fail("no occurrences found")

    for item in value:
        file = os.path.relpath(item.get("file", path))
        pos = item["pos" if command == "definition" else "start"]
        location = f"{file}:{pos['line']}:{pos['col']}"
        if command == "holes":
            print(f"{location}: {item['type']}")
        else:
            print(location + (" (stale)" if item.get("stale") else ""))


if __name__ == "__main__":
    command, filename, *args = sys.argv[1:]
    path = Path(filename)
    try:
        display(command, path, query(command, path, *args))
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except OSError as error:
        fail(error)
    except (KeyError, TypeError, ValueError) as error:
        fail(f"invalid Merlin response: {error}")
