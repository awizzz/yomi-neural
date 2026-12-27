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

### 0.0.26 against 0.0.25

Duels between two versions say little about how either does against people, so this one was judged on people first. On every turn of 20 online matches where both sides were free to act, the options of the AI were played out against the likely answers and against what the rival really did. That makes one large table on which any way of picking can be tried.

| Weight on perfect play | Hit points won per turn, 479 turns |
| --- | ---: |
| 100% | 7.7 |
| 40%, as in 0.0.25 | 19.5 |
| 20% | 24.9 |
| 10%, as in 0.0.26 | 27.1 |
| 0% | 27.8 |
| Knowing the answer beforehand | 96 |

0.0.26 minus 0.0.25: +7.6, give or take 3.7 when each match counts as one draw. 11 matches of 20 gain, and most of it comes from the five played with 0.0.25: +19.5 a turn there, +2.5 on the older ones.

This sees one exchange at a time, and the answers were given to another version. A person could also learn to read a less careful AI over a match; nothing here would show it.

In mirror duels at 60 lines a turn, 120 to 700 health, with none of the weight on perfect play or nearly (5%): 42 of 87 won, 48%, give or take 5. Even.

Forecasts were checked on 1663 turns of 21 online matches, comparing the fighters and everything on the stage a turn later. 0.0.25 is wrong on ten, 0.0.26 on seven. The three that are gone were the damage of projectiles in combos. Of the seven left, six are the meter on the first ticks of a match, which the bench does not reproduce, and one is where the Cowboy's image stands.

Tried on the same table or on what followed in the matches, without a gain:

- learning from the matches which answers people give, by kind of move, by what each would win them, by habit or by how popular a move is: it predicts them a little better (log-likelihood -2.25 against -2.48 for chance) and wins nothing. What people do next is close to a draw;
- playing safer or bolder, capping large gains, a bonus for setups, dropping the counters;
- averaging twelve hesitant playouts instead of one: the link with what really followed goes from 0.60 to 0.61;
- other values for how far a simulation is believed, and new weights for the score: those in use are the best found;
- a value of the position learned from 4000 turns: it explains 1% of what follows;
- longer searches in combos: 197 damage at 600 lines a turn against 204 at 150 (-7, give or take 13), on 47 openings of those matches played on until the rival is free;
- picking the first hit of a combo by how it does against every direction the rival can go: -11 damage, give or take 12, on 49 openings.

### 0.0.25 against 0.0.24

An online match lost from 683 health against 154 is what started this: a burst spent on a knockout that never came, then an Impale at a rival who was free to parry it. Same match, same turns: 0.0.25 keeps its burst in the first case and picks something else than the Impale in the second. It still spends the other burst of that match, the one that cancels a missed uppercut.

Three times as many lines a turn would not have helped 0.0.24: on 13 turns of that match it changed the pick five times, and not on the Impale that lost it.

Mirror duels with all five characters at 60 lines a turn, each random situation played once from either side until someone is out:

| Health at the start | Duels | Won by 0.0.25 |
| --- | ---: | ---: |
| 120 to 900 | 117 | 62%, give or take 4 |
| 1000 to 1500 | 23 | 57%, give or take 11 |

| | Won, both tables together |
| --- | ---: |
| Cowboy | 21 of 32 |
| Ninja | 19 of 29 |
| Robot | 16 of 26 |
| Wizard | 16 of 27 |
| Mutant | 13 of 26 |

The number of duels was not fixed beforehand: they ran until the time set aside was up. Combos bring in as much as before: 198 damage against 192 on 22 openings from real matches (+7, give or take 26).

### 0.0.24 against 0.0.23, Cowboy only

The Cowboy now corrects his simulations with what he learned from playing, see `docs/ai-engine.md`. Matches are too noisy to judge that, so most of the test is made of scraps: a random situation, 240 ticks, health won minus health lost by the new version. Every version tried is listed.

Against the 0.0.23 Cowboy:

| | Lines a turn | Scraps | Health per scrap |
| --- | ---: | ---: | ---: |
| First table, from 502 scraps | 60 | 565 | +40, give or take 16 |
| Second table, from 1204 scraps | 150 | 36 | +137, give or take 68 |
| Released table, from 1475 scraps | 150 | 53 | +116, give or take 57 |
| Same, a move that was just used counting less | 150 | 22 | -29, give or take 92 |

Ten full matches with the released table at 60 lines a turn: 7 won, +346 health, give or take 174.

Against the other four, all still on 0.0.23, the same situations were played by both Cowboys at 60 lines a turn. New minus old:

| | Situations | Health per scrap |
| --- | ---: | ---: |
| Second table, at full strength | 77 | -17, give or take 51 |
| Released table, at 55% | 69 | +105, give or take 56 |
| Same, a move that was just used counting less | 33 | -5, give or take 64 |
| All | 179 | +32, give or take 33 |

Clearly better against himself, probably a little better against the others. Counting a repeated move for less was meant for people who catch on; it gained nothing here and was dropped.

What this does not show: how it does against people. The AIs in these scraps do not learn from each other within a scrap, and the Cowboy now dashes forward for about a fifth of his free turns.

Also tried on those scraps, without a gain: leaning on the worst answer rather than the average, new weights for what `Judge.gd` counts, lessons that depend on distance, meter or the state of the rival.

### 0.0.23 against 0.0.22

Twenty mirror matches at 120 lines a turn, on fresh draws: 8 won, +28 health a match, give or take 174. Even. The AI's own Cowboy hardly ever shoots, so these matches say nothing about what the change is for, only that nothing broke.

What it is for was checked on the online matches. In six of them the rival played the Cowboy, and his gun opened 7 exchanges that cost the AI 1174 health, a fifth of all it lost. Three times it was running at a drawn gun with a dashing grab from 241 to 400 pixels away. Asked again in the same three spots and played out against what he did there, 0.0.22 still picks the grab and is hit for 108, 120 and 468; 0.0.23 jumps, dashes or kicks and takes nothing.

Combos are unchanged: 227 damage against 228 on 15 openings (-1, give or take 32).

Tried and dropped, for want of a gain:

- a search twice as wide: -22 damage a combo, give or take 24, on 20 openings;
- working out the combo for every way the rival can send himself rather than the likeliest one: +7, give or take 13, on 18 openings;
- making slow spells more cautious: in real matches they are not overrated. Conjure Storm brought in 185 health on average when thrown while free to act (5 times), Flame Wave broke even (12 times).

### 0.0.22 against 0.0.19

Twenty mirror matches at 120 lines a turn, on fresh draws, all of them counted:

| | Won | Health left, minus the rival's |
| --- | ---: | ---: |
| Cowboy | 3 of 4 | +617 |
| Wizard | 4 of 4 | +444 |
| Mutant | 3 of 4 | +292 |
| Robot | 2 of 4 | -37 |
| Ninja | 1 of 4 | -448 |
| All | 13 of 20 | +174, give or take 178 |

Better, though luck is not ruled out on matches alone. What was measured on the 13 online matches is firmer:

- **combos**, played from 19 openings of those matches at 300 lines a turn, up to the moment the rival can act again: 229 damage against 90 for 0.0.21 (+139, give or take 40), and 3 that bring nothing instead of 8;
- **forecasts**, on 610 actions taken while free to act: the link between the score of an option and the health it really won or lost goes from 0.15 to 0.28;
- **Impale**, which the AI threw 16 times outside combos in those matches and was punished for 11 times: in the same spots, 0.0.19 picks it 70% of the time and 0.0.22 38%.

Letting the simulated rival search for its best answer to a slow move was tried on top and dropped: it cost lines and made slow moves look worse than they are (Impale at -169 for a real -76).

### 0.0.20 and 0.0.21 against 0.0.19

Neither has been shown to be stronger than 0.0.19.

Mirror matches at 80 lines a turn with 0.0.20 as released, on fresh draws. Stopped at 17 of the 30 planned, once the flaw fixed in 0.0.21 was found:

| | Won | Health left, minus the rival's |
| --- | ---: | ---: |
| Cowboy | 3 of 3 | +564 |
| Wizard | 2 of 3 | +264 |
| Mutant | 1 of 3 | -364 |
| Robot | 1 of 4 | -366 |
| Ninja | 1 of 4 | -790 |
| All | 8 of 17 | -190, give or take 166 |

Six more on another set of draws: 3 won, -158, give or take 167. With the fix, before the budget was used in full: 3 of 6, -22, give or take 364.

Matches are too noisy to tell two close versions apart, so 0.0.21 was also compared turn by turn, on matches played online against people. Both versions choose from the same position at 420 lines, and the choice is played out against what the rival really did, then against what the rival would rather do. Health won or lost per turn, 0.0.21 minus 0.0.19, on four matches of eight:

| | Turns | Real answer | Likely answers |
| --- | ---: | ---: | ---: |
| Free to act | 150 | +4.1, give or take 6.4 | -3.9, give or take 6.4 |
| Being hit | 47 | -4.9, give or take 3.3 | -19.0, give or take 11.8 |

This only sees the exchange at hand, not what a setup brings in later.

Earlier builds of 0.0.20, while the values were being set. Robot and Mutant were replayed on the same draws after a correction, so the second figure flatters them:

| | Before the correction | After |
| --- | ---: | ---: |
| Robot | 2 of 6, -227 | 4 of 6, +302 |
| Mutant | 1 of 5, -426 | 5 of 6, +402 |
| Wizard | | 4 of 4, +352 |
| Cowboy | | 1 of 6, -158 |

The Cowboy never draws his gun out of a slash.

## Python core

`tools/benchmark.py` and `tools/benchmark_profiles.py` time the reference policies on synthetic data. They say nothing about the game.
