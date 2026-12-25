# Installation

1. Build the zip with `python tools/package_mod.py`, or take the `YomiNeural-dev` artifact of a CI run.
2. Put `YomiNeural.zip` in the `mods` folder next to the game's executable. Create the folder if it is missing. On Steam: right-click the game, *Manage*, *Browse local files*.
3. Enable mods in the game's options and restart.

The title screen then shows `YOMI NEURAL / Ready, start a match` on the left.

Start a local match. The setup panel opens on top of it; Enter starts the AI, F8 pauses it and brings the panel back.

If nothing shows up, the game's log (`%APPDATA%\YourOnlyMoveIsHUSTLE\logs`) should contain `YOMI Neural 0.0.20 loaded`.
