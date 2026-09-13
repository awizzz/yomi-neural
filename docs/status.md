# Status

This file distinguishes implemented code from behavior that has been validated in the game.

| Capability | Implemented | Offline tested | In-game tested |
| --- | --- | --- | --- |
| Normalized Python state model | yes | yes | n/a |
| Random policy | yes | yes | no |
| Heuristic policy | yes | yes | no |
| Difficulty profiles | yes, live heuristic wiring included | yes | no |
| Opponent frequency model | yes, live wiring included | yes + structural checks | no |
| Expectimax interface | yes | yes | no simulator yet |
| GDScript state extraction | yes | static/review only | no |
| Dynamic action enumeration | yes | static/review only | no |
| Native action submission | yes | static/review only | no |
| Debug overlay | yes | static/review only | no |
| JSONL telemetry + match analysis | yes | Python analyzer tested + GDScript structural checks | no |
| Network safety gate | yes | regression tested in Python; GDScript checked by validator | no |
| Native ghost simulation adapter | experimental | structural checks | no |
| Budgeted search policy | Python engine | yes | no live backend |
| DI optimizer | Python engine | yes | no live backend |
| Combo optimizer | Python engine | yes | no live backend |
| AI vs AI local control (`controlled_player=both`) | yes | structural checks | no |
| Private consented multiplayer | deliberately disabled | yes (deny path) | no |

A `v0.1.0` release should not be cut until the core loop is smoke-tested inside YOMI Hustle 1.10.x and the README status table can be updated from evidence.
