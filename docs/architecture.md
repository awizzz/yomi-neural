# Architecture

YOMI Neural has two layers that share concepts but not runtime dependencies.

## Godot mod

`src/mod/YomiNeural/` is the only layer that touches the live game.

`ModMain.gd` loads configuration and creates `AiController.gd`. The controller waits for `Global.current_game`, calls `SafetyGate.gd`, then subscribes to the game's `player_actionable` signal. On an actionable turn:

1. `StateExtractor.gd` copies live game fields into a small dictionary.
2. `ActionEnumerator.gd` refreshes the appropriate action-button container and returns enabled actions.
3. `HeuristicPolicy.gd` scores the candidates without reading an opponent's uncommitted choice.
4. `ActionApplier.gd` submits the selected action through the fighter's native selection hook.
5. `Telemetry.gd` writes a JSONL event and `DebugOverlay.gd` exposes the decision.

The AI policy never receives arbitrary game objects. This boundary is intentional: search code should depend on `GameState`/`Action`-shaped data, not hundreds of mutable scene-tree properties.

## Offline/reference core

`src/ai/yomi_neural/` mirrors the normalized model in typed Python. It is used for unit tests, benchmarks, experiment code and future offline analysis. It does not automate the game by itself.

`search.py` defines a `Simulator` protocol instead of embedding guessed YOMI internals. A future simulation adapter can implement that protocol once deterministic state cloning is validated against the current game build.

## Why no external daemon in v0.0.1

A daemon adds serialization, process supervision and latency before the basic integration loop is proven. The first mod uses a small GDScript heuristic policy so installation stays simple and failures are easy to isolate. The Python layer remains useful for algorithm development without being in the critical path.

## Character compatibility

The live adapter discovers legal actions from the action UI rather than a Cowboy/Ninja table. Optional fields are read defensively. Character-specific strategy belongs in adapters or profiles added after the generic state is stable.
