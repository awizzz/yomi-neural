#!/usr/bin/env python3
"""Measure the AI in real matches, with the game's own engine.

Needs Linux or WSL, Godot 3.5.3 and your own checkout of the game's source. The
game is copied to a working folder outside this repository, once; nothing of it
ends up here.

    python tools/arena.py --game ~/src/hustle --godot ~/godot/godot3
    python tools/arena.py ... --a level:monster --b level:strong --matches 10
    python tools/arena.py ... --a search:60 --b habit:zone
    python tools/arena.py ... --check-prediction
    python tools/arena.py ... --setups Wizard:Orb,Robot:LOIC

Players: search:<lines per turn>, level:<difficulty>, heuristic:<difficulty>,
random, habit:<grab|block|zone|idle>.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "tools" / "arena"
BENCH = "yomi_neural_arena"
DEFAULT_WORK = Path.home() / ".cache" / "yomi-neural-arena"
REPORTS = ("RESULT", "PREDICTION", "DIFFERENT", "ERROR ", "SETUP ", "tick ")
SCENE = """[gd_scene load_steps=2 format=2]

[ext_resource path="res://{bench}/{name}.gd" type="Script" id=1]

[node name="{name}" type="Node"]
script = ExtResource( 1 )
"""


def environment(work: Path) -> dict[str, str]:
    # The game keeps its saves in the user folder: point it somewhere else.
    home = work / "home"
    user = home / "data" / "YourOnlyMoveIsHUSTLE"
    user.mkdir(parents=True, exist_ok=True)
    # A zip in the mods folder next to Godot would replace the code under test.
    (user / "modded.json").write_text('{"modsEnabled": false, "lastLaunchOk": true}')
    return {
        **os.environ,
        "HOME": str(home),
        "XDG_DATA_HOME": str(home / "data"),
        "APPDATA": str(home),
    }


def prepare(game: Path, godot: str, work: Path, refresh: bool) -> Path:
    project = work / "game"
    ready = work / "ready"
    if refresh and project.exists():
        shutil.rmtree(project)
    if refresh or not ready.exists():
        if not (game / "project.godot").is_file() or not (game / "Game.tscn").is_file():
            raise SystemExit(f"{game} is not a checkout of the game's source")
        ready.unlink(missing_ok=True)
        print(f"Copying the game to {project} ...")
        shutil.copytree(
            game,
            project,
            ignore=shutil.ignore_patterns(".git", ".import"),
            ignore_dangling_symlinks=True,
            dirs_exist_ok=True,
        )
        allow_headless(project / "lib" / "lib.tres")
        import_assets(project, godot, work)
        ready.touch()
    for source, target in ((ROOT / "src/mod/YomiNeural", "YomiNeural"), (SCRIPTS, BENCH)):
        shutil.rmtree(project / target, ignore_errors=True)
        shutil.copytree(source, project / target)
    for name in ("arena", "prediction", "setups"):
        scene = SCENE.format(bench=BENCH, name=name)
        (project / BENCH / f"{name}.tscn").write_text(scene, encoding="utf-8")
    return project


def allow_headless(library: Path) -> None:
    """The headless Linux build only loads libraries listed for the Server platform."""
    lines = library.read_text(encoding="utf-8").splitlines()
    linux = next((line for line in lines if line.startswith("entry/X11.64")), None)
    if linux and not any(line.startswith("entry/Server.64") for line in lines):
        lines.insert(lines.index(linux) + 1, linux.replace("X11.64", "Server.64"))
        library.write_text("\n".join(lines) + "\n", encoding="utf-8")


def import_assets(project: Path, godot: str, work: Path) -> None:
    """Let the editor import everything. It has no "import and quit" that finishes."""
    print("Importing the game's assets, this takes a few minutes ...")
    editor = subprocess.Popen(
        [godot, "--no-window", "--path", str(project), "--editor"],
        env=environment(work),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    imported = project / ".import"
    count, quiet_since = -1, time.monotonic()
    try:
        while editor.poll() is None and time.monotonic() - quiet_since < 30:
            time.sleep(2)
            now = sum(1 for _ in imported.iterdir()) if imported.is_dir() else 0
            if now != count:
                count, quiet_since = now, time.monotonic()
    finally:
        editor.terminate()
        editor.wait(timeout=30)
    if count <= 0:
        raise SystemExit("the editor imported nothing")


def run(project: Path, godot: str, work: Path, scene: str, options: dict[str, object]) -> list[str]:
    command = [godot, "--no-window", "--path", str(project), f"res://{BENCH}/{scene}.tscn"]
    command += [f"--{key}={value}" for key, value in options.items()]
    lines = []
    problem = ""
    reported = set()
    process = subprocess.Popen(
        command,
        env=environment(work),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        errors="replace",
    )
    assert process.stdout is not None
    for line in process.stdout:
        # Everything else is the game talking to itself.
        if line.startswith(REPORTS):
            print(line.rstrip(), flush=True)
            lines.append(line.rstrip())
        elif line.startswith("SCRIPT ERROR"):
            problem = line.strip()
        elif "res://YomiNeural" in line or f"res://{BENCH}" in line:
            if (problem, line) not in reported:
                reported.add((problem, line))
                print(f"{problem}\n    {line.strip()}", file=sys.stderr, flush=True)
            # The scene would wait forever for a script that gave up.
            if "Parse Error" in problem or f"res://{BENCH}" in line:
                process.kill()
    process.wait()
    return lines


def summarize(lines: list[str], a: str, b: str) -> None:
    results = [json.loads(line[7:]) for line in lines if line.startswith("RESULT ")]
    if not results:
        raise SystemExit("no match was finished")
    wins = sum(result["a_hp"] > result["b_hp"] for result in results)
    losses = sum(result["a_hp"] < result["b_hp"] for result in results)
    print(
        f"\n{a} vs {b}: {wins} won, {losses} lost, {len(results) - wins - losses} drawn"
        f"\nhealth left: {mean(results, 'a_hp'):.0f} vs {mean(results, 'b_hp'):.0f}"
        f"\nthinking per turn: {mean(results, 'a_msec_per_turn'):.0f} ms"
        f" vs {mean(results, 'b_msec_per_turn'):.0f} ms"
    )


def mean(results: list[dict], key: str) -> float:
    return sum(result[key] for result in results) / len(results)


def main() -> None:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("--game", type=Path, required=True, help="checkout of the game's source")
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot3"))
    parser.add_argument("--work", type=Path, default=DEFAULT_WORK)
    parser.add_argument("--refresh", action="store_true", help="copy the game again")
    parser.add_argument("--a", default="level:strong")
    parser.add_argument("--b", default="heuristic:no-mercy")
    parser.add_argument("--matches", type=int, default=5)
    parser.add_argument("--first", type=int, default=0, help="skip this many pairings")
    parser.add_argument("--trace", action="store_true", help="print every turn")
    parser.add_argument("--check-prediction", action="store_true")
    parser.add_argument("--setups", help="what these are worth: Wizard:Orb,Robot:LOIC...")
    parser.add_argument("--trials", type=int, default=80, help="scraps played for each setup")
    parser.add_argument("--bars", type=int, default=3, help="super bars at the start of a scrap")
    args = parser.parse_args()
    godot = shutil.which(args.godot)
    if godot is None:
        parser.error(f"Godot not found: {args.godot}")
    work = args.work.expanduser().resolve()
    if ROOT == work or ROOT in work.parents:
        parser.error("--work must stay outside this repository")

    project = prepare(args.game.expanduser().resolve(), godot, work, args.refresh)
    options: dict[str, object] = {"matches": args.matches, "first": args.first}
    if args.check_prediction:
        run(project, godot, work, "prediction", options)
        return
    if args.setups:
        scraps = {"setups": args.setups, "trials": args.trials, "bars": args.bars}
        run(project, godot, work, "setups", scraps)
        return
    options.update(a=args.a, b=args.b)
    if args.trace:
        options["trace"] = 1
    summarize(run(project, godot, work, "arena", options), args.a, args.b)


if __name__ == "__main__":
    main()
