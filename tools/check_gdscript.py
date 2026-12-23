#!/usr/bin/env python3
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "src" / "mod" / "YomiNeural"
REQUIRED_MARKERS = {
    "ModMain.gd": [
        "installScriptExtension",
        "YomiNeuralGameHooks.gd",
        "yomi_neural_runtime",
    ],
    "hooks/YomiNeuralGameHooks.gd": [
        'extends "res://GameHooks.gd"',
        "func game_started",
        "func player_actionable",
        "func player_acted",
        "func game_ended",
        "call_deferred",
        "game.is_ghost",
    ],
    "core/SafetyGate.gd": [
        "NETWORK_CONTROL_COMPILED_IN := false", "tree.network_peer", "multiplayer_active",
    ],
    "core/ActionApplier.gd": ["on_action_submitted", "locked_in"],
    "core/ActionEnumerator.gd": ["P1ActionButtons", "P2ActionButtons"],
    "core/GhostSimulator.gd": [
        "res://Game.tscn",
        "copy_to(",
        "ghost.is_ghost = true",
        "ghost.free()",
        "func turn_is_current",
    ],
    "controllers/AiController.gd": [
        "safety_gate.evaluate",
        "func on_player_actionable",
        'controlled_player == "both"',
        "opponent_prediction",
        "match_end",
        "runtime_game_started",
        "set_process(false)",
    ],
}
PRELOAD = re.compile(r'\bpreload\("([^"]+)"\)')
LOAD = re.compile(r'\bload\(_base_dir\(\) \+ "/([^"]+)"\)')


def missing_scripts(path: Path, text: str) -> list[str]:
    targets = PRELOAD.findall(text) + LOAD.findall(text)
    return [
        target
        for target in targets
        if not target.startswith("res://") and not (path.parent / target).resolve().is_file()
    ]


def main() -> int:
    errors: list[str] = []
    for relative, markers in REQUIRED_MARKERS.items():
        path = MOD / relative
        if not path.exists():
            errors.append(f"missing {relative}")
            continue
        text = path.read_text(encoding="utf-8")
        for marker in markers:
            if marker not in text:
                errors.append(f"{relative}: missing required marker {marker!r}")
    for path in MOD.rglob("*.gd"):
        text = path.read_text(encoding="utf-8")
        relative = path.relative_to(ROOT)
        if "NETWORK_CONTROL_COMPILED_IN := true" in text:
            errors.append(f"{relative} enables network control")
        if "\r" in text:
            errors.append(f"{relative} uses CR line endings")
        for target in missing_scripts(path, text):
            errors.append(f"{relative} loads {target}, which does not exist")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("GDScript integration checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
