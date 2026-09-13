# Debugging

Enable `debug.overlay` to show the controller state, selected move and top candidate scores. The header reads `YOMI NEURAL — LOCAL AI ACTIVE` when the overlay is present.

Decision telemetry is appended to:

```text
user://yomi_neural/telemetry/decisions.jsonl
```

Each line records the Unix timestamp, game tick, controlled player, selected action, candidate scores, current opponent-behavior probabilities and whether the native action hook accepted the decision.

Useful failure states:

- `waiting_for_game`: `Global.current_game` is not available yet;
- `blocked`: the safety gate detected a network peer or missing runtime context;
- `incompatible`: expected game signal is missing;
- `no_actions`: action-button nodes were not found or no buttons were enabled;
- `apply_failed`: the fighter exposed neither supported native application path.

When a YOMI update breaks integration, verify the current game's signal names and action-button nodes before changing policy code.

## Analyze matches

When the game emits `game_won` / `game_ended`, the controller appends a `match_end` event containing winner, final HP, end tick, decision counts and per-player action counts. Analyze a telemetry file with:

```bash
PYTHONPATH=src/ai python tools/analyze_telemetry.py /path/to/decisions.jsonl
```

The report contains match count, P1/P2/draw win rates, decisions per player, action frequencies, average decisions per match, average end tick, and a breakdown by difficulty profile.

## Simulation capability probe

`debug.simulation_probe` defaults to `true`. On a local match attach, YOMI Neural runs only the native simulation adapter's contract checks; it does **not** simulate a candidate or mutate the match. The overlay shows `Ghost sim: ready` when the runtime contract is present, otherwise it shows the blocking reason. The same result is written as a `simulation_capability` JSONL event with the individual checks.

This is the first piece of evidence to collect for issue #1/#2 during the real YOMI 1.10.x smoke test.
