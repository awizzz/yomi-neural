# Native simulation adapter

YOMI already has a prediction path; YOMI Neural should reuse it instead of reimplementing combat physics.

At the current public source revision, `main.gd` creates a second `Game.tscn`, marks it `is_ghost`, starts it with the current `match_data`, then copies the live match into it with `game.copy_to(ghost_game)`. `game.gd` exposes `simulate_one_tick()` and `simulate_until_ready()`. `copy_to()` copies both fighters, HP, active spawned objects, spawn counters and camera limits.

`NativeSimulationAdapter.gd` is the first integration layer around those primitives. It:

1. checks that the current game exposes the required native methods;
2. creates a detached ghost `Game.tscn` under the mod controller;
3. calls `start_game()` with a duplicate of the current match data;
4. copies the live state with `copy_to()`;
5. queues one own action and, when supplied, one opponent action;
6. advances only the ghost with `simulate_one_tick()` until the game becomes actionable again or a hard tick budget is reached;
7. extracts the resulting normalized state and destroys the ghost.

The adapter is **not selected by the default AI policy yet**. It has not been executed inside YOMI 1.10.x from this environment. In particular, the direct synchronous `copy_to()` call must be compared against the game's UI prediction path, which currently schedules its copy with `call_deferred()`.

That distinction matters: if a modded character finishes initialization a frame later than the vanilla scene, synchronous copying could be incomplete. The first in-game smoke test must verify vanilla and representative modded characters before this adapter becomes part of the decision loop.

## Runtime checks required before enabling a simulation policy

- the source match is never ticked by the adapter;
- ghost HP/position/state immediately after `copy_to()` match the source match;
- one queued action pair produces the same next actionable state as the normal game prediction;
- repeated simulations from the same state/action pair are deterministic;
- ghost nodes and projectiles are freed after every candidate;
- a tick-budget exhaustion is reported and never treated as a valid result;
- network safety remains checked before simulation and before applying the final action.
