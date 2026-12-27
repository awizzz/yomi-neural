# Changelog

## 0.0.26

- the AI no longer plays as if its rival always found the best answer. On 479 turns of 20 online matches, against what people really did, its picks bring in 27 hit points a turn instead of 20;
- projectiles are simulated the way they really behave: a bullet, an orb or an explosion hitting in the middle of a combo did 7 to 19 damage too many, and a missile fired to the left was thought to turn right;
- a dash through the opponent is no longer mistaken for a dash backwards when the turn starts halfway through it.

In duels against 0.0.25 it comes out even, see `docs/benchmarks.md`.

## 0.0.25

- the AI plays for the win, not for the knockout. What an exchange is worth is now a chance to win, worked out from real matches: ahead, it stops gambling its lead on one hit;
- a knockout or a long combo that takes several turns to come counts less with every turn, because real opponents get out of it. In 15 online matches one that was due three turns later or more came 4 times in 19;
- low on health, it takes into account that the next exchange can be the last;
- bursts are worth more, and are no longer spent on a knockout that is only hoped for;
- combos are checked against someone who changes direction and keeps to it;
- the panel shows the chances to win with each candidate instead of a bare score.

## 0.0.24

- the Cowboy learns from playing: 1475 scraps showed which of his moves turn out better or worse than the simulations say, and the AI now takes that into account. The Impale teleport it threw all the time is worth far less than it thought, dashing in and spot dodging are worth more. The other four play as before;
- `tools/arena.py --lessons` does the same for any character.

## 0.0.23

- a drawn gun is taken seriously: the AI used to run at a Cowboy with a dashing grab from the other side of the stage, take the bullet, and count on him doing something silly next;
- what follows the rival's turn is doubted when the AI is the one being hit too, and when both sides had a say in turn, in the order it happened;
- the search for a combo stops where the rival gets to act.

## 0.0.22

- the AI no longer banks on what comes after its rival had a chance to react. Instinct played that part badly for them, so slow moves such as the Cowboy's Impale looked safe and dropped combos looked like knockouts. In 13 online matches only 7% of those gains came true; they now count for a fifth;
- someone knocked off their feet is known to be helpless until they land, not just for the hitstun of the last hit;
- combos can go through a dash, a jump, a teleport, a hook or any other move that hits nobody but ends in a good spot.

## 0.0.21

- a move with other settings was tried against the two likeliest answers and assumed to do as well against the rest: it now keeps the weak spots of the original until it is seen to cover them, and whatever is about to be played meets every answer first;
- the AI used to stop halfway through its budget at the higher levels; what is left now goes into playing out what was only assumed.

No stronger than 0.0.19 in the tests so far, see `docs/benchmarks.md`.

## 0.0.20

- every character's switches are tried with the front runners, in every direction: flight, armour, grenade, orb, hover, juke, stored momentum, hook, drive. Before, only the favourite got a few of them, and flying, juking or releasing momentum could never be aimed;
- the AI remembers which switches pay and tries those first;
- same move, other settings: angle, distance, timing, free cancel, facing backwards, in combos too;
- setups count for what they bring in later: orb, spark bomb, orbital laser, caltrops, grenade, 1000 cuts, sticky bomb;
- armour, flight, hover, juke and stored momentum have a price, so they are not burnt for a trifle;
- the orb is pushed and the laser steered towards the rival, and bombs go off when the rival is next to them, for both sides of a simulation;
- `no-mercy` plays out 420 lines in at most 16 s, and never takes more than half of what the turn timer leaves;
- `tools/arena.py --setups` measures what a setup is worth.

## 0.0.19

- the Cowboy's image: attacks launched from it are expected, and used when the AI plays him;
- the gun: shots are aimed at any angle and off the floor, which beats a roll;
- fixed: against someone in the middle of a move, the AI gave a cancel about even odds. People finish the move nine times out of ten.

## 0.0.18

- fixed: online, the AI skipped its turn when the other player's game took more than 90 frames to show the previous one. It now waits for as long as it takes, and the overlay says so.

## 0.0.17

- remembers which way each opponent sends themselves when hit, plans combos for it, and longer ones;
- super bars get spent: the fuller the gauge, the cheaper the next bar, and supers and Instant Cancel are part of combos;
- expects real combos to hurt more than the ones it plays out in its head;
- always prepares an answer to the opponent's two favourite moves;
- fixed: combos were sometimes planned against a burst instead of someone taking the hit.

## 0.0.16

- F8 during an online match unlocks the AI for that match only; resets on the next one.

## 0.0.15

- client-side: opponents no longer need the mod;
- the AI, its panel and F8 are off in every online match, Steam included.

## 0.0.14

The AI plays its options out before choosing.

### Added

- search engine: moves, directions, settings, blocks, free cancels and DI are tried in a hidden copy of the match;
- combo search, with the line remembered from one turn to the next;
- moves that track the opponent (teleports, orbital laser) are recognised and expected;
- levels now differ by how far they look, and the playstyle changes how positions are judged;
- the AI's pick stays hidden until you have played, and yours is never read before it has chosen;
- the AI carries on after an undo and leaves replays alone;
- `tools/arena.py`: full matches between AIs with the game's own engine, prediction checks;
- `tools/test_gdscript.py`: the mod's scripts are compiled and tested with Godot 3.5.3 in CI.

### Changed

- setup panel and overlay use the game's font, the panel is centred and no longer covers half the screen, the overlay sits under the health bars;
- actions are submitted through `ActionButtons.on_action_submitted()`;
- the heuristic policy is only a fallback for matches that cannot be copied;
- opponent habits are reset every match and count turns spent doing nothing;
- saved configs move to the `search` policy.

### Removed

- `NativeSimulationAdapter.gd` and `SimulationProbe.gd`, replaced by `GhostSimulator.gd`.

### Known limitations

- only three local matches played in the Steam build so far;
- modded characters are untested;
- Steam lobbies are not detected by the safety gate: keep the mod off online (fixed in 0.0.15).

## 0.0.11 and before

### Added

- local/offline GDScript controller scaffold;
- normalized game-state and legal-action adapters;
- fail-closed network safety gate;
- random/heuristic policies, local AI-vs-AI control, opponent statistics and JSONL telemetry;
- Python reference AI core, expectimax interface, tests and benchmark;
- debug overlay, packaging script and CI configuration.
