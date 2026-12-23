# Research notes

Checked 2026-09-13. This file records integration facts used by the code and separates current sources from older community material.

## Current game state

Steam lists **Your Only Move Is HUSTLE 1.10.0 — The Aura Farming Update**, released 2026-06-26.

- https://store.steampowered.com/app/2212330/Your_Only_Move_Is_HUSTLE/
- https://store.steampowered.com/news/app/2212330/view/668369251018474839

The game has an active Steam Workshop with gameplay, tool and character mods.

- https://steamcommunity.com/app/2212330/workshop/

## Engine and modding

Current YOMI community modding material still targets the Godot 3.5 line. The YOMIH Modding Docs list a GodotSteam 3.5.1 build as a prerequisite; YH Mod Assistant is also published for Godot 3.5.

- https://yomi-docs.readthedocs.io/en/latest/tutorials/start.html
- https://godotengine.org/asset-library/asset/1908
- https://bustle.ldlework.com/docs/intro/

The documentation can lag the game. Treat it as tooling guidance, not proof that an internal API still exists in 1.10.0.

## Official source observations

The developer's public source repository is useful for names and data flow:

- https://github.com/uzkbwza/hustle

At the inspected revision, `BaseChar.gd` defines `on_action_selected(action, data, extra)`. `Main.tscn` contains unique `P1ActionButtons` and `P2ActionButtons` nodes, and `main.gd` connects their `action_clicked` signals. YOMI Neural uses those integration points defensively and fails when expected hooks are missing.

The repository did not expose a root `LICENSE` file at the path checked through GitHub. YOMI Neural therefore does not vendor or redistribute source/assets from it.

## Existing combat AI

The current Steam Workshop contains **Combat AI - CPU Opponent** by SirWiseKnight. Its public description says it:

- runs locally and disables itself online;
- works with vanilla and modded characters;
- simulates candidate options in a sandbox copy of the match;
- supports AI vs AI;
- learns action/burst habits;
- handles directional parameters and DI by simulation;
- performs background thinking with time caps.

Source: https://steamcommunity.com/sharedfiles/filedetails/?id=3767396225

This establishes feasibility but not an API contract. Its implementation is not copied here.

## Open-source references

### nickslevine/budok-ai

- https://github.com/nickslevine/budok-ai
- MIT licensed at the checked revision.
- Uses a Godot mod plus an external Python daemon.
- Its live bridge independently confirms `Global.current_game`, `P1ActionButtons` / `P2ActionButtons`, dynamic button enumeration and native action submission as practical integration points.

YOMI Neural does not copy the bridge code. It uses the observed game-facing contract to guide a smaller independent adapter.

### dhanjit/yomihustle-ai

- https://github.com/dhanjit/yomihustle-ai
- Contains design/research material, Python code and a Godot source tree.
- Useful for comparison of architecture and validation strategy.

### Other references

- https://github.com/Errorbot1122/yomi-docs
- https://github.com/TriMay/YomiHustleCharCodex
- https://github.com/Snazzah/YOMIRecord
- https://github.com/Hollikill/YOMI-Hustle-modding

## Native prediction primitives

The current public game source contains a complete ghost/prediction path that is a better basis for search than a reimplementation of combat physics. `main.gd` creates a second `Game.tscn`, marks it as a ghost, starts it with current match data, and copies the live `Game` into it. `game.gd::copy_to()` copies fighters and active world objects. The ghost advances through the normal simulation tick functions and stops when a player becomes actionable.

Relevant source files:

- `main.gd`: `ghost_game`, `_start_ghost()`, `game.call_deferred("copy_to", ghost_game)`;
- `game.gd`: `copy_to(game)`, `simulate_one_tick()`, `simulate_until_ready()`, `is_waiting_on_player()`;
- `obj/BaseObj.gd` and character subclasses: object/character-specific `copy_to()` extensions.

`core/GhostSimulator.gd` builds on these primitives. See [simulation.md](simulation.md) for what `copy_to()` leaves out.

## Settled by running the 1.11.5 source

- `player_actionable` fires for one fighter per physics frame, before the action panels open. A turn is only complete once `p1_turn` and `p2_turn` are both set and the panel is active.
- A fighter caught in the middle of a move still gets a turn, with `busy_interrupt` set: it can only continue, burst or cancel.
- `ActionButtons.on_action_submitted(action, data, extra)` accepts an explicit action, without pressing buttons.
- DI is `extra.DI`, two integers from -100 to 100. A free cancel is `extra.feint`.
- A block takes `{"Block Height": {"x": 0, "y": 0 or 1}, "Melee Parry Timing": {"count": 1..20}}`.
- The synchronous `copy_to()` works as long as it is called between two ticks.

## Unresolved

- behaviour of the Steam build, with rendering;
- a trustworthy runtime signal for consented private lobbies.
