# Simulation

`core/GhostSimulator.gd` plays candidate actions with the game's own engine, in three hidden copies of the match:

- `base`: the position at the start of the turn, copied once;
- `work`: where a pair of actions is played, then rewound to `base`;
- `kept`: a position in the middle of a combo, to come back to.

Nothing is reimplemented: damage, knockback, DI, meter and projectiles are the game's.

## Rewinding

`Game.copy_to()` walks 100+ states per character, about 40 ms a time on a 2.1 GHz server core. Rewinding uses the same function, but `StatesView.gd` only lets it see the states the last line went through: 2 to 9 ms. Each projectile on screen adds a few more, because the game creates it again.

`copy_to()` alone is not exact. What had to be added:

- re-entering the current state charges its costs again (meter, air options), so fighter variables are copied once more afterwards;
- some characters keep variables that are missing from `state_variables`; they leaked from one line into the next;
- some states read the state before them while being entered, so the history is seeded first.

While a line is played, `ReplayManager.resimulating` is on. It is the switch the game uses for its own silent replays: no particles, no sounds.

The ghosts live in an off-screen viewport and are freed when the match ends.

## Checking it

```bash
python tools/arena.py --game <game source> --godot <godot 3.5.3> --check-prediction
```

Random moves with random settings are predicted in the ghost, then played for real, and every fighter variable that matters is compared. It also sets positions aside halfway and checks that they come back unchanged.
