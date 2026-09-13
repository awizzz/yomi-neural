from __future__ import annotations

import json
from collections import Counter, defaultdict
from collections.abc import Iterable
from pathlib import Path
from typing import Any


def load_jsonl(path: str | Path) -> list[dict[str, Any]]:
    events: list[dict[str, Any]] = []
    with Path(path).open(encoding="utf-8") as handle:
        for line_number, raw in enumerate(handle, 1):
            line = raw.strip()
            if not line:
                continue
            try:
                event = json.loads(line)
            except json.JSONDecodeError as exc:
                raise ValueError(f"invalid JSONL at line {line_number}: {exc.msg}") from exc
            if not isinstance(event, dict):
                raise ValueError(f"JSONL line {line_number} is not an object")
            events.append(event)
    return events


def analyze_events(events: Iterable[dict[str, Any]]) -> dict[str, Any]:
    winners: Counter[str] = Counter()
    actions: Counter[str] = Counter()
    decisions_by_player: Counter[str] = Counter()
    match_decisions: list[int] = []
    match_ticks: list[int] = []
    match_count = 0
    decision_count = 0
    difficulty_matches: Counter[str] = Counter()
    difficulty_wins: dict[str, Counter[str]] = defaultdict(Counter)

    for event in events:
        event_type = str(event.get("type", "decision"))
        if event_type == "match_end":
            match_count += 1
            winner = str(event.get("winner", "draw"))
            difficulty = str(event.get("difficulty", "unknown"))
            winners[winner] += 1
            difficulty_matches[difficulty] += 1
            difficulty_wins[difficulty][winner] += 1
            counts = event.get("decision_counts", {})
            if isinstance(counts, dict):
                match_decisions.append(sum(int(value) for value in counts.values()))
            match_ticks.append(int(event.get("end_tick", 0)))
            continue
        if event_type != "decision":
            continue
        decision_count += 1
        player = str(event.get("player", "unknown"))
        action = str(event.get("selected", ""))
        decisions_by_player[player] += 1
        if action:
            actions[action] += 1

    win_rates = {
        side: winners[side] / match_count if match_count else 0.0
        for side in ("p1", "p2", "draw")
    }
    by_difficulty = {}
    for difficulty, matches in sorted(difficulty_matches.items()):
        difficulty_win_counts = difficulty_wins[difficulty]
        by_difficulty[difficulty] = {
            "matches": matches,
            "wins": dict(difficulty_win_counts),
            "win_rates": {
                side: difficulty_win_counts[side] / matches
                for side in ("p1", "p2", "draw")
            },
        }
    return {
        "matches": match_count,
        "decisions": decision_count,
        "wins": dict(winners),
        "win_rates": win_rates,
        "by_difficulty": by_difficulty,
        "decisions_by_player": dict(decisions_by_player),
        "action_frequency": dict(actions.most_common()),
        "average_decisions_per_match": (
            sum(match_decisions) / len(match_decisions) if match_decisions else 0.0
        ),
        "average_end_tick": sum(match_ticks) / len(match_ticks) if match_ticks else 0.0,
    }


def analyze_jsonl(path: str | Path) -> dict[str, Any]:
    return analyze_events(load_jsonl(path))
