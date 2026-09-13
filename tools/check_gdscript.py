#!/usr/bin/env python3
from __future__ import annotations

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
    ],
    "core/SafetyGate.gd": ["NETWORK_CONTROL_COMPILED_IN := false", "tree.network_peer"],
    "core/ActionApplier.gd": ["on_action_selected", "action_selected"],
    "core/ActionEnumerator.gd": ["P1ActionButtons", "P2ActionButtons"],
    "core/NativeSimulationAdapter.gd": [
        "res://Game.tscn",
        "tree.network_peer == null",
        "source_game.copy_to(ghost)",
        "copy verification failed",
        "live source mutated during ghost simulation",
        "ghost.simulate_one_tick()",
        "ghost.free()",
    ],
    "controllers/SimulationProbe.gd": [
        "simulation_capability",
        "simulation_adapter.capability",
        "safety_gate.evaluate",
        "set_simulation_capability",
    ],
    "controllers/AiController.gd": [
        "safety_gate.evaluate",
        "player_actionable",
        'controlled_player == "both"',
        "last_decision_signature",
        "_on_fighter_action_selected",
        "opponent_prediction",
        "match_end",
        "_on_game_won",
        "runtime_game_started",
        "set_process(false)",
    ],
}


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
        if "NETWORK_CONTROL_COMPILED_IN := true" in text:
            errors.append(f"{path.relative_to(ROOT)} enables network control")
        if "\r" in text:
            errors.append(f"{path.relative_to(ROOT)} uses CR line endings")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("GDScript integration checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
