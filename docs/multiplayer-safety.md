# Multiplayer safety

## Threat model

The unsafe failure mode is not merely "public matchmaking selected in settings". It is automated decisions reaching another player who did not agree to play an AI-assisted experimental match.

A user-controlled checkbox cannot prove lobby type or consent, so the safety boundary lives below policy selection and configuration.

## 0.0.x behavior

`SafetyGate.gd` is asked at the start of a match, at every turn and right before a move goes in. It refuses when:

- Godot has a `network_peer`;
- the game's `Network.multiplayer_active` is set, which is how a Steam match shows;
- the game is spectating;
- the match does not say `singleplayer`;
- any of this cannot be read.

During a refused match the setup panel stays closed.

## F8 online

Since 0.0.16, F8 in a refused match opens the panel and lifts every check above except an unreadable scene tree or network state. It lasts until the next match starts. Nothing checks who the opponent is or whether they agreed: that is left to the player.

The constant `NETWORK_CONTROL_COMPILED_IN` is still `false`, but nothing reads it any more. No saved setting turns the AI on online.

The Python reference gate only covers the refusals, not F8, and has regression tests for public and nominally private network contexts. `tools/validate_repo.py` also fails CI if the repository default configuration enables network control.

## Client-side

`_metadata` sets `client_side`, so the game neither asks opponents for the mod nor tells them about it. With F8, an opponent can therefore face the AI without knowing. The mod does not announce it yet.

## Future private experimental matches

Private network control should only be considered after the current game exposes enough evidence to establish all of the following at runtime:

- the session is not public matchmaking;
- the session was created as an experimental/modded lobby;
- every participant explicitly opted into the experiment;
- the consent state is tied to the current session, not a stale local preference;
- failure to read any required signal denies control.

None of this is implemented. F8 goes around it on the player's word.
