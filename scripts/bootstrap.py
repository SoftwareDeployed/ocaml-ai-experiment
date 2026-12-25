"""Install just the project-facing commands and skill in an existing directory."""

import os
import sys
from pathlib import Path


def install(root):
    if root.is_symlink() or not root.is_dir():
        sys.exit(f"ocai: expected a project directory, not a link: {root}")

    repo = Path(__file__).resolve().parents[1]
    skill = root / ".agents" / "skills" / "ocai"
    files = {
        skill / "SKILL.md": (repo / "consumer/SKILL.md").read_bytes(),
        skill / "merlin_query.py": (repo / "scripts/merlin_query.py").read_bytes(),
        skill / "dune-project": b"(lang dune 3.12)\n",
        skill / ".gitignore": b"/_build/\n",
        skill / "bin/dune": (repo / "bin/dune").read_bytes(),
        skill / "bin/ocai.ml": (repo / "bin/ocai.ml").read_bytes(),
        root / "ocai": (repo / "consumer/ocai").read_bytes(),
    }

    # Check every destination before creating even the first directory.
    for directory in (skill.parent.parent, skill.parent, skill, skill / "bin"):
        if directory.is_symlink() or (directory.exists() and not directory.is_dir()):
            sys.exit(f"ocai: unsafe installation directory: {directory}")
    for path, data in files.items():
        if path.is_symlink() or (path.exists() and (
            not path.is_file() or path.read_bytes() != data
            or (path == root / "ocai" and not os.access(path, os.X_OK))
        )):
            sys.exit(f"ocai: refusing to replace {path}")

    (skill / "bin").mkdir(parents=True, exist_ok=True)
    for path, data in files.items():
        if not path.exists():
            with path.open("xb") as output:
                output.write(data)
                if path == root / "ocai":
                    os.fchmod(output.fileno(), 0o755)


if __name__ == "__main__":
    try:
        install(Path(sys.argv[1]))
    except OSError as error:
        sys.exit(f"ocai: {error}")
