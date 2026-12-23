# Status

| | Unit tests | Game's engine, no screen | Steam build |
| --- | --- | --- | --- |
| Predicting an exchange | | 200 of 200 random exchanges exact | no |
| Choosing moves, settings, DI, combos | logic only | full matches | no |
| Submitting through the action panel | | real menus, zip loaded by the game's mod loader | 95 of 95 picks applied |
| AI on P1, P2 or both | | yes | P1 and both |
| Setup panel | | yes | yes |
| Undo, end of match | | yes | no |
| Replays left alone | | yes | no |
| Fallback without simulation | | yes | no |
| Telemetry and its analysis | yes | yes | no |
| Refusing Godot network sessions | yes | | no |
| Refusing Steam matches | yes | simulated with the game's own flags | no |
| Modded characters | | no | no |

"Game's engine" means the public source of the game, version 1.11.5, run with Godot 3.5.3. The Steam build of 1.11.5 has the same gameplay scripts; only five networking files differ. The setup panel and overlay were looked at in a real window, but frame rate on a player's PC is unchecked. The Steam column comes from three local matches played with the previous build (0.0.12): 2 to 3 s per pick on average, 6.6 s at worst.

`v0.1.0` waits for [a full match in the Steam build](smoke-test.md).
