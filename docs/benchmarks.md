# Benchmarks

## Strength

`tools/arena.py` plays full matches with the game's own engine and reports health left and thinking time. It needs Linux (WSL works), Godot 3.5.3 and your own checkout of the game's source, which it copies outside the repository. The first run imports the game's assets and takes about ten minutes.

```bash
python tools/arena.py --game ~/src/hustle --godot ~/godot/godot3 --a level:strong --b heuristic:no-mercy
```

| | Won | Health left, out of 1500 |
| --- | ---: | ---: |
| `strong` vs the previous version's `no-mercy` | 10 of 10 | 1393 |
| `strong` vs random play | 5 of 5 | 1391 |
| `strong` vs someone who only grabs | 3 of 3 | 1450 |
| `strong` vs someone who only blocks | 3 of 3 | 1500 |
| `strong` vs someone who only keeps away and shoots | 3 of 3 | 1307 |
| `no-mercy` vs `human-ish` | 4 of 4 | 812 |

Version 0.0.14, 100 lines a turn for `strong`, 300 for `no-mercy`. The previous version's `no-mercy` is what `heuristic:no-mercy` still plays. On a 2.1 GHz server core running two matches at once, `strong` took 3.2 s a turn.

These opponents are weak or predictable. The table shows the engine has no obvious hole, not how it does against a good player.

### 0.0.17 against 0.0.16

| | 0.0.17 | 0.0.16 |
| --- | ---: | ---: |
| Mirror and mixed matches won, 100 lines a turn | 8 | 5 |
| Damage per hit landed in those matches | 177 | 152 |
| Super bars spent per match | 6.3 | 3.0 |
| Damage per combo, 30 openings from real matches, 300 lines a turn | 140 | 110 |

Neither the wins nor the combo damage (+30, give or take 25) are beyond luck yet. In neutral, on 96 turns taken from real matches and played against what the human really did, the two versions come out even.

## Python core

`tools/benchmark.py` and `tools/benchmark_profiles.py` time the reference policies on synthetic data. They say nothing about the game.
