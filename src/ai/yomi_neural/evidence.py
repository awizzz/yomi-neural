from __future__ import annotations

from collections import Counter
from collections.abc import Iterable
from typing import Any


def summarize_smoke_events(events: Iterable[dict[str, Any]]) -> dict[str, Any]:
    latest_probe: dict[str, Any] | None = None
    decisions = 0
    applied_decisions = 0
    apply_paths: Counter[str] = Counter()
    matches = 0

    for event in events:
        event_type = str(event.get("type", "decision"))
        if event_type == "simulation_capability":
            latest_probe = event
            continue
        if event_type == "match_end":
            matches += 1
            continue
        if event_type != "decision":
            continue
        decisions += 1
        if bool(event.get("applied", False)):
            applied_decisions += 1
            path = str(event.get("apply_path", "unknown"))
            apply_paths[path] += 1

    probe_supported = bool(latest_probe and latest_probe.get("supported", False))
    action_loop_ok = applied_decisions > 0
    match_complete = matches > 0
    return {
        "runtime_probe": {
            "seen": latest_probe is not None,
            "supported": probe_supported,
            "reason": "" if latest_probe is None else str(latest_probe.get("reason", "")),
            "checks": [] if latest_probe is None else latest_probe.get("checks", []),
        },
        "decisions": decisions,
        "applied_decisions": applied_decisions,
        "apply_paths": dict(apply_paths),
        "completed_matches": matches,
        "acceptance": {
            "runtime_contract": probe_supported,
            "action_loop": action_loop_ok,
            "match_complete": match_complete,
            "local_core_smoke_pass": probe_supported and action_loop_ok and match_complete,
        },
    }
