# Native simulation research

YOMI already contains a prediction system built around a second `Game.tscn` instance. The live game exposes `copy_to(other_game)`, while the ghost game can advance through `simulate_one_tick()` / `simulate_until_ready()` without intentionally ticking the source match.

`NativeSimulationAdapter.gd` wraps those primitives but remains experimental. Before a simulation it now performs a fail-closed runtime contract check:

- the scene tree must have no active network peer;
- the source game must be started and expose `copy_to`, `get_player`, `simulate_one_tick`, and `is_waiting_on_player`;
- `match_data` must be a dictionary with `selected_characters` and `seed`;
- both fighters must expose HP and queued-action fields;
- `res://Game.tscn` must be loadable.

For each candidate pair the adapter snapshots the live tick, fighter HP/positions and active-object count, initializes a ghost, calls `source_game.copy_to(ghost)`, and verifies that the ghost snapshot exactly matches the source snapshot **before** any candidate action is simulated. After the ghost run it verifies the live snapshot is unchanged. A mismatch returns a structured error instead of silently trusting a bad clone.

## Remaining timing question

The stock prediction UI uses `game.call_deferred("copy_to", ghost_game)`. YOMI Neural currently calls `copy_to` synchronously because search needs a result inside one decision operation. The new snapshot check makes this assumption observable: if synchronous copying is too early in a real 1.10.x runtime, the adapter will return `copy verification failed` and search must stay disabled.

This must be tested in-game before `NativeSimulationAdapter` becomes a backend for `SearchPolicy`, `ComboOptimizer`, or `DiOptimizer`.

## Smoke-test evidence to capture

For a vanilla local match, record:

1. `capability()` output and all contract checks;
2. a no-op / low-impact action pair whose pre-simulation ghost signature equals the live signature;
3. the returned tick count and post-simulation normalized state;
4. the live signature before and after simulation, which must be identical;
5. at least one projectile state to exercise object cloning;
6. a failure sample if any character or mod violates the contract.

Only after these checks pass should search be wired into live action selection.
