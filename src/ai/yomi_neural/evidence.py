from __future__ import annotations

from collections import Counter
from collections.abc import Iterable
from typing import Any


def summarize_smoke_events(events: Iterable[dict[str, Any]]) -> dict[str, Any]:
    decisions = 0
    applied = 0
    simulated: list[int] = []
    thinking: list[int] = []
    apply_paths: Counter[str] = Counter()
    apply_errors: Counter[str] = Counter()
    simulation_errors: Counter[str] = Counter()
    matches = 0

    for event in events:
        event_type = str(event.get("type", "decision"))
        if event_type == "simulation_unavailable":
            simulation_errors[str(event.get("reason", "unknown"))] += 1
        elif event_type == "match_end":
            matches += 1
        elif event_type == "decision":
            decisions += 1
            if int(event.get("simulations", 0)) > 0:
                simulated.append(int(event["simulations"]))
                thinking.append(int(event.get("thinking_msec", 0)))
            if bool(event.get("applied", False)):
                applied += 1
                apply_paths[str(event.get("apply_path", "unknown"))] += 1
            else:
                apply_errors[str(event.get("error", "unknown"))] += 1

    simulation_ok = bool(simulated) and not simulation_errors
    action_loop_ok = applied > 0 and not apply_errors
    match_complete = matches > 0
    return {
        "decisions": decisions,
        "applied_decisions": applied,
        "apply_paths": dict(apply_paths),
        "apply_errors": dict(apply_errors),
        "simulation": {
            "decisions": len(simulated),
            "average_simulations": _average(simulated),
            "average_thinking_msec": _average(thinking),
            "slowest_thinking_msec": max(thinking, default=0),
            "errors": dict(simulation_errors),
        },
        "completed_matches": matches,
        "acceptance": {
            "simulation": simulation_ok,
            "action_loop": action_loop_ok,
            "match_complete": match_complete,
            "local_core_smoke_pass": simulation_ok and action_loop_ok and match_complete,
        },
    }


def _average(values: list[int]) -> float:
    return round(sum(values) / len(values), 1) if values else 0.0
