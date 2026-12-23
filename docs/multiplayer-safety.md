# Multiplayer safety

## Threat model

The unsafe failure mode is not merely "public matchmaking selected in settings". It is automated decisions reaching another player who did not agree to play an AI-assisted experimental match.

A user-controlled checkbox cannot prove lobby type or consent, so the safety boundary lives below policy selection and configuration.

## 0.0.x behavior

`SafetyGate.gd` checks Godot's `SceneTree.network_peer` before attachment and again before every automated action. Any non-null peer is denied. `ActionApplier.gd` is never reached through the controller when that gate fails.

The constant `NETWORK_CONTROL_COMPILED_IN` is `false`. There is no settings option that flips it.

The Python reference gate mirrors this behavior and has regression tests for public and nominally private network contexts. `tools/validate_repo.py` also fails CI if the repository default configuration enables network control.

## Known gap

The current game plays online over Steam without a Godot network peer, so the gate does not see those matches. Until it does, take the mod out before playing online.

## Future private experimental matches

Private network control should only be considered after the current game exposes enough evidence to establish all of the following at runtime:

- the session is not public matchmaking;
- the session was created as an experimental/modded lobby;
- every participant explicitly opted into the experiment;
- the consent state is tied to the current session, not a stale local preference;
- failure to read any required signal denies control.

Until those conditions can be implemented and tested, private network control stays disabled.
