# Open work

These are ready to become GitHub issues once the repository exists.

## Validate YOMI 1.10.x local runtime integration

**Problem**

The adapter contracts match the current public source, but this build environment cannot launch YOMI Hustle or Godot 3.5.x.

**Work**

- install the development zip in a current YOMI 1.10.x setup;
- verify `player_actionable`, `P1ActionButtons` / `P2ActionButtons`, `data_node`, and `on_action_selected` at runtime;
- test p1, p2 and `both` controller modes with vanilla characters;
- collect one telemetry sample and one failure sample;
- add a regression fixture for any integration mismatch found.

**Done when**

A documented local match can be completed by the heuristic controller without manual action selection and without duplicate decisions.

## Investigate deterministic action simulation

**Problem**

Search policy quality depends on simulating candidate action pairs without mutating the live match.

**Work**

- identify the same state-copy/prediction primitives used by the game UI;
- clone a deterministic one-turn state;
- compare simulated HP/position/state against the game's resolved result;
- measure clone + step cost on vanilla and representative modded characters.

**Done when**

A one-ply simulator passes deterministic fixtures and exposes the Python `Simulator` contract or an equivalent GDScript interface.

## Design verifiable consent for private experimental multiplayer

**Problem**

The current safety gate denies all network peers. A local preference is insufficient proof that a remote participant consented to AI control.

**Work**

- identify runtime lobby/matchmaking metadata available in YOMI 1.10.x;
- design a per-session opt-in handshake visible to every participant;
- fail closed if lobby type or consent cannot be proven;
- add bypass/regression tests before enabling any network action path.

**Done when**

Private experimental control cannot activate in public matchmaking or with any participant missing explicit session-bound consent.
