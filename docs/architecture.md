# Architecture

## The mod

`src/mod/YomiNeural/` is what the game loads.

1. `hooks/YomiNeuralGameHooks.gd` extends the game's own `GameHooks.gd` and passes on four events: match started, player actionable, player acted, match ended. Ghost matches are ignored.
2. `ModMain.gd` loads the config, shows the setup panel at the start of a match and hands the events to the controller. Replays are left alone; after an undo the AI carries on.
3. `controllers/AiController.gd` waits until the turn is open for both sides, checks `SafetyGate.gd`, asks the strategist for a move and locks it in.
4. `brain/` chooses the move. See [ai-engine.md](ai-engine.md).
5. `core/ActionApplier.gd` submits it through `ActionButtons.on_action_submitted()`, the game's own path for an explicit action. No button is pressed, so the prediction ghost does not give the AI away.
6. `Telemetry.gd` writes one JSON line per decision; `DebugOverlay.gd` shows the last one, once the human has played.

Thinking is a coroutine: 10 ms per frame while a human is choosing, 28 ms when nobody is.

## Characters

There is no character table. Legal moves come from the fighter's own cancel lists, settings from each move's own panel, and what a move does from playing it. A modded character that can be copied by the game's prediction can be played by the AI.

## Python

`src/ai/yomi_neural/` is not used by the game: earlier reference policies, their tests, and telemetry analysis.
