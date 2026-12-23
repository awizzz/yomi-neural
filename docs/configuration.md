# Configuration

The setup panel covers level, playstyle, controlled side and overlay, and saves them to `user://yomi_neural/config.json` (`%APPDATA%\YourOnlyMoveIsHUSTLE\yomi_neural\config.json` on Windows). `config/default.json` shows the defaults.

| Key | Values |
| --- | --- |
| `ai.policy` | `search` (default), `heuristic`, `random` |
| `ai.difficulty` | `human-ish`, `strong`, `monster`, `no-mercy` |
| `ai.playstyle` | `balanced`, `aggressive`, `mobile`, `defensive` |
| `ai.controlled_player` | `p1`, `p2`, `both` |
| `ai.simulations`, `ai.max_think_msec` | optional, replace the level's budget |
| `ai.weights` | heuristic policy only |
| `debug.overlay`, `debug.telemetry` | `true` / `false` |

Configs saved before 0.0.14 are moved to `search` once.

The multiplayer section is fixed: `network_control_enabled` must stay `false`, and the mod refuses to start otherwise.
