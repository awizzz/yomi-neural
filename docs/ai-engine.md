# AI engine

## Policies

`RandomPolicy` exists as an integration baseline. `HeuristicPolicy` scores only legal actions and currently uses damage, estimated reach, startup, recovery, meter cost, a kill bonus and a few category-specific adjustments.

The score is deliberately small and inspectable. It is not presented as frame-perfect play. Missing move metadata falls back to conservative defaults rather than fabricated values.

## Opponent model

`OpponentModel` uses Laplace-smoothed counts for broad behavior buckets: block, attack, movement, grab, jump, burst and other. Both the Python and GDScript implementations condition on coarse distance bands after enough observations exist.

The live controller subscribes to each fighter's `action_selected` signal. It maintains one model from each player's point of view, so `controlled_player=both` does not mix the two histories. The resulting probabilities are added to telemetry/debug output and provide a small heuristic adjustment: repeated blocking increases grab preference, repeated attacks increase defensive preference, and movement changes attack pressure slightly.

This is match behavior only. It does not store names, Steam IDs or profile data.

## Search

`ExpectimaxSearch` is implemented against a simulator protocol. `SearchPolicy` adds iterative deepening, heuristic beam ordering, node/time budgets, a small transposition cache and search metrics. It keeps the best fully completed shallower iteration if the next depth runs out of budget.

The search layer remains detached from the live game. `NativeSimulationAdapter.gd` now exposes the intended YOMI ghost-clone path, but it is not connected to `SearchPolicy` until the clone timing is validated in-game.

Next research order:

1. deterministic one-step state cloning;
2. compare predicted state against the game's own preview result;
3. bounded one-ply expectimax;
4. beam search only if branching cost requires it;
5. deeper search after profiling.

MCTS is not a default. It only becomes useful if the simulator and branching characteristics justify it.

## Combo and DI optimization

`ComboOptimizer` performs a bounded beam search over a combo-specific simulator. It scores confirmed damage first, then meter gain, continuation potential, kill confirmation and corner pressure. A shorter route wins ties. This is intentionally separate from neutral search because the opponent normally has no independent action choice during confirmed hitstun.

`DiOptimizer` evaluates a finite set of DI vectors through a dedicated simulator. Its priority order is survival, retained HP, stage safety and escape distance. It does not guess YOMI knockback math itself; the live backend is expected to come from the native ghost simulation path.

Both modules are offline-tested now. Neither is wired to the live GDScript controller until native simulation passes the YOMI runtime checks in `docs/simulation.md`.
