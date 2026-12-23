# Open work

## Play it in the Steam build

The Steam build has only seen three local matches; the rest ran on the public source of the game (1.11.5). See [smoke-test.md](smoke-test.md). To watch: frame rate while the AI thinks, and the picture of the prediction ghost next to it.

## Try modded characters

Nothing in the engine is tied to the five vanilla characters, but only those were tested. The likely trouble is a character that keeps variables the game's own copy misses.

## Longer combos

After a quick hit up close, the AI averages about 280 damage. From two of those positions, a search about twenty times larger found combos of 750.

## Spend a small budget better

At 25 lines a turn most of them go into scouting. Remembering which answers mattered in similar positions would leave more for the comparison.

## Consent for private matches

Letting the AI play a private online match needs proof that the lobby is private and that everyone agreed, for that session. F8 skips that and trusts the player. At least telling the opponent in the lobby chat would be a start.
