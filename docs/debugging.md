# Debugging

The overlay shows the state, the last pick, how many lines were played out and the best candidates. While a human still has to play, it only says `Locked in, your turn`.

States as written in the telemetry and logs:

| State | Meaning |
| --- | --- |
| `waiting_for_game_hook` | no match yet |
| `paused` | setup panel open, or F8 |
| `armed` | started, waiting for the next turn |
| `thinking` | playing lines out |
| `locked_in` | the AI has played, your turn |
| `decision_applied` | last pick, shown once you have played too |
| `apply_failed` | the game refused the pick, with the reason under it |
| `no_actions` | the fallback policy found no button to press |
| `blocked` | a network session is active |

## Telemetry

One JSON object per line in `user://yomi_neural/telemetry/decisions.jsonl`:

- `decision`: the pick with its settings and DI, candidates, lines played out, thinking time;
- `simulation_unavailable`: the match could not be copied, the heuristic took over;
- `match_end`: winner, health left, action counts.

```bash
PYTHONPATH=src/ai python tools/analyze_telemetry.py decisions.jsonl     # win rates, habits
PYTHONPATH=src/ai python tools/inspect_smoke_test.py decisions.jsonl    # did everything work?
```
