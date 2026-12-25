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

### 0.0.19 against 0.0.18

Seven recorded matches, replayed: of the 68 times the AI was hit outside a combo, how often had it listed that move in a way that connects? 60 before, 63 after. The three gained all come from the one opponent who used the Cowboy's image and ricochets, where it goes from 4 of 8 to 7 of 8.

When the human was in the middle of a move (31 turns), its picks are worth 8 hit points a turn more, give or take 6. Five matches against 0.0.18 at 80 lines a turn: 4 won.

Pricing bursts higher so they are saved for long combos was tried on 49 real turns and dropped: above the current price the AI hardly bursts at all, and its bursts save 32 hit points each on average.

### 0.0.20 against 0.0.19

Mirror matches at 80 lines a turn, new version against the old one.

| | Won | Health left, minus the rival's |
| --- | ---: | ---: |
| Wizard | 4 of 4 | +352 |
| Mutant | 5 of 6 | +402 |
| Robot | 5 of 8 | +200 |
| Ninja | 1 of 2 | -132 |
| Cowboy | 3 of 9 | -114 |
| All | 18 of 29 | +142, give or take 111 |

The values of the setups were corrected twice along the way, so some of these were played by slightly earlier builds. Not enough to call the Cowboy or the Ninja worse, but nothing says they are better either.

Switches used per 100 turns by the new version, and by the old one in the same matches: orb pushed 15 and 1, hover 20 and 11 (Wizard), juke 6 and 1 (Mutant). The Robot flies 6 times, throws 5 grenades and calls 2 orbital lasers per 100 turns.

## Python core

`tools/benchmark.py` and `tools/benchmark_profiles.py` time the reference policies on synthetic data. They say nothing about the game.
