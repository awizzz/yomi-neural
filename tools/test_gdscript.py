#!/usr/bin/env python3
"""Compile the mod with Godot 3.5 and run tests/godot/run.gd. No game files needed."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--godot",
        default=os.environ.get("GODOT", "godot3"),
        help="Godot 3.5.x executable (default: $GODOT, then godot3)",
    )
    args = parser.parse_args()
    godot = shutil.which(args.godot)
    if godot is None:
        parser.error(f"Godot not found: {args.godot}")

    with tempfile.TemporaryDirectory(prefix="yomi-neural-tests-") as folder:
        project = Path(folder) / "project"
        shutil.copytree(ROOT / "tests" / "godot", project)
        shutil.move(project / "stubs" / "GameHooks.gd", project / "GameHooks.gd")
        shutil.copytree(ROOT / "src" / "mod" / "YomiNeural", project / "YomiNeural")
        home = Path(folder) / "home"
        home.mkdir()
        environment = {**os.environ, "HOME": str(home), "APPDATA": str(home)}
        result = subprocess.run(
            [godot, "--no-window", "--path", str(project), "-s", "run.gd"],
            env=environment,
            capture_output=True,
            text=True,
            timeout=120,
        )
    output = result.stdout + result.stderr
    print(output.strip())
    # Godot keeps going after a script error, so the exit code is not enough.
    if result.returncode != 0 or "SCRIPT ERROR" in output or "failure(s)" not in output:
        print("GDScript tests failed", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
