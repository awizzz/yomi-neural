# AI engine

## The problem

Both players pick at the same time. No move is simply "best": each one is worth something different against each answer. So the engine fills a table, *my options × their answers*, by playing pairs out in a ghost match, then picks what holds up.

Code: `src/mod/YomiNeural/brain/`.

| File | Role |
| --- | --- |
| `Strategist.gd` | runs the search and makes the pick |
| `OptionBuilder.gd` | lists options with concrete settings: direction, charge, block height and timing, DI |
| `MoveAtlas.gd` | what each move does, measured by playing it once in the ghost match |
| `Reflexes.gd` | finishes an exchange for both sides once the tested pair is over |
| `ComboFinder.gd` | works a combo out, hit by hit |
| `ComboBook.gd` | which hits lead to more hits, learned from every line played out |
| `Judge.gd` | puts a number on the resulting position |
| `Experience.gd` | what playing taught a character about its own moves |
| `Switches.gd` | the switches next to the moves (fly, orb, armour, juke...): which ones pay, and the obvious ones |
| `Mixer.gd` | turns the table into one pick |

## A turn

1. **Scout.** Every option of ours against the answer to expect first, then every answer of theirs against the best of those options.
2. **Compare.** The most likely and most dangerous answers become the columns. The promising options meet all of them, the weakest dropping out along the way.
3. **Refine.** Look for a counter to the favourite among the answers left out, compare the follow-ups of the leading options one by one, try the favourite with and without a free cancel. Again if the favourite changed.
4. **Pick.** The answers are weighted 60% by what this opponent tends to do, 40% by what they should do against us (regret matching). Options within a few hit points of the best are drawn at random.

Against someone in the middle of a move there is less to guess: they can only finish it or cancel it. In seven recorded matches they cancelled 5 times out of 41. A cancel starts from that weight, then follows what this opponent does.

## Attacks that do not start where the fighter stands

Moves are normally measured from the attacker's position. Two of the Cowboy's are not that simple, and both are handled in `MoveCatalog.gd`, `MoveAtlas.gd` and `OptionBuilder.gd`:

- he can return to the image he left and strike from there in the same turn, so his moves are listed from both spots;
- his bullets go wherever they are pointed and bounce off the floor. Each shot is tried straight and off the floor: the second one lands later and catches a roll.

Not covered: striking backwards on purpose, which came up 5 times among the hits of those matches that the AI had not listed.

## Settings and switches

A move is first listed with one or two sensible settings. Once the likely answers are known, the three front runners get the character's switches flipped one at a time, in every direction the panel allows, those with the best record first. The favourite then gets everything else: other angles, a shorter aim, both ends of a slider, block timings, free cancel, facing backwards. The first hit of a combo goes through the same thing.

These are tried against the two likeliest answers only. Everywhere else they count as the original move does, and the one that comes out on top meets the other answers before it is played. Budget left after that goes into the pairs that were only estimated, and into the follow-ups against every answer.

`MoveSettings.gd` reads all of that off the game's own panels, so a modded character's switches are found too. What the reflexes do with them is not: `Switches.gd` knows the orb, the laser, the grenade, the sticky bomb and the gas by name.

## Setups

A simulated exchange is usually settled in about twenty ticks. An orb pays much later, so on that evidence alone it is a wasted turn. `Judge.gd` therefore gives everything a fighter has out on the stage a value of its own.

Those values are measured. `tools/arena.py --setups Wizard:Orb` plays the same rough scrap of 240 ticks 80 times with and without the setup, given for free:

| Setup | Worth, in hit points | Give or take |
| --- | ---: | ---: |
| Orbital laser | 123 | 43 |
| Spark bomb | 122 | 33 |
| Caltrops | 120 | 34 |
| Grenade | 98 | 47 |
| Orb, counting the bars it eats | 88 | 32 |
| Caustic spike | 65 | 40 |
| 1000 Cuts, counting the bars it eats | 44 | 33 |
| Sticky bomb | 42 | 34 |
| Drive stance | 30 | 44 |
| Six juke pips instead of none | 23 | 26 |
| Grappling hook | 16 | 35 |
| Gas bomb | 5 | 35 |
| Cowboy's image | 2 | 40 |
| Magnet | -8 | 35 |
| Stored momentum | -12 | 28 |
| Three geyser charges | -31 | 27 |

`Judge.gd` uses about half of the ones that stand out, because the fighters in those scraps are clumsier than real ones. Two exceptions:

- the Cowboy's image is worth nothing here but was in a recorded match, so it counts;
- the caustic spike is gone within a second, so a simulation already sees most of what it does. Counting it on top had the Mutant throw spikes all match long and lose.

What the switches spend (armour, flight, hover, juke, stored momentum) has a price too. Those are estimates, too small to be measured this way. Without them the Robot burnt its armour and fuel for a few points of advantage.

## Combos

When the rival cannot act, there is nothing to guess: what counts is how far the combo goes. `ComboFinder.gd` plays the next hit, sets the most promising positions aside, plays the next hit from each of them, and so on. The line is planned for the DI this opponent uses most, then the best ones are checked against their other habits and a burst.

The line is remembered: next turn, its next hit goes on the list with the rest attached.

What each hit leads to goes into `ComboBook.gd`, so the reflexes learn that a jab can be worth more than a heavy hit. Combos practised beforehand and shipped with the mod were tried and dropped: they made the reflexes overconfident.

## The score

`Judge.gd` counts in hit points: health, meter, bursts, free cancels, frames until free, being cornered, being in hitstun. The first super bar in reserve is worth 40, the ninth nothing, so a full gauge gets spent. Damage taken since the start of the turn counts 45% more and damage dealt 15% more, because instinct cuts combos short: over five recorded matches, that is how far real ones went beyond the simulated ones. The playstyle changes how much damage taken weighs against damage dealt, and how much the AI wants to be close.

### Whose turn it is

Past the first pair of actions, instinct plays both sides. That is fine while one of them is helpless. It is not once a fighter can act while the other is tied up in a slow move: a person sees the move coming and picks the best answer, instinct does not. So the score is noted at that moment, and whatever is gained past it counts for a fifth, 600 hit points at most. The same goes the other way round for losses, and it holds whether the one who cannot act is tied up in a move or being hit. When both get their say one after the other, the first casts doubt on all that follows. The search for a combo stops at that point as well: past it, it would only pick the most flattering guess.

The fifth comes from 1016 actions in 13 online matches, each played out against what the rival really did and compared with what followed. Free to act, the AI expected 111 hit points on average from such gains and got 8. With the correction, the link between the score of an option and what it really brought went from 0.15 to 0.28 (0.18 to 0.37 on the AI's own moves).

### What experience adds

Simulations get some moves wrong in the same way every time. `tools/arena.py --lessons Cowboy --trials 1500` finds out which: two AIs play on from random situations, sometimes picking another option than their favourite, and every choice is compared with the health both sides really won or lost over the next 120 ticks. A ridge regression then gives each move its own correction, small when the move was seldom seen. `Experience.gd` adds it to the score of that move, with one table for a rival who is free to act and one for a rival who is not.

Only the Cowboy has a table so far, from 19385 choices. The strongest corrections:

| Rival free to act | Points | Rival helpless | Points |
| --- | ---: | --- | ---: |
| Impale teleport | -114 | Waiting | -57 |
| Upward swipe | -56 | Grab | -50 |
| Tech roll | -42 | Air dash | -46 |
| Dash forward | +53 | Vertical slash | +46 |
| Spot dodge | +39 | Dash forward | +39 |

Most of those scraps were Cowboy against Cowboy. A table learned on these alone was checked on the scraps against the other four: 0.53 of it holds, give or take 0.14, while the rival is free to act, and all of it (0.97, give or take 0.40) while he is not. So it counts for 55% there in the first case.

The bench used for this table was a rougher version of the tool, played at 60 lines a turn.

## Reading the opponent

`OpponentModel.gd` keeps smoothed counts of broad behaviours (attack, block, grab, movement, jump, burst, nothing) by distance and by what came before. It also keeps:

- where they send themselves when hit. Nearly half of the 69 DI inputs in those matches were no DI at all, and most players stuck to one or two directions;
- their exact moves. The two favourites always get a column in the table, and what they did in the same kind of situation shifts the weights a little, more as the match goes on.

Betting harder on exact moves was tried on 138 recorded turns: it guessed better and won no more health, so it stays light.

The model is reset every match and stores no names or Steam IDs.

What a human locks in while the AI is still thinking is set aside until the next turn. The AI never sees it.

## Levels

A level sets how many lines are played out, how much the AI will give away to stay unpredictable, how strongly it follows habits, how often it settles for a near miss and how often it fumbles a combo. See `ai/DifficultyProfiles.gd`.

## Fallback

`HeuristicPolicy.gd` scores buttons from their static data. It takes over when a match cannot be copied, which normally means a broken modded character. `RandomPolicy.gd` is a baseline.

## Python core

`src/ai/yomi_neural/` holds the earlier reference versions (heuristic, expectimax, combo and DI optimizers) and the telemetry analysis. The game does not use it.
