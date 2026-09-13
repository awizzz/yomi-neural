# Installation

This is a development snapshot, not a released Workshop package.

## Build the mod zip

From the repository root:

```bash
python tools/package_mod.py
```

The command creates `dist/YomiNeural.zip`. The archive contains a single top-level `YomiNeural/` directory with `_metadata`, `ModMain.gd` and the supporting scripts.

## Local YOMI test

Use a current mod-enabled YOMI Hustle installation. The community modding documentation and current tooling target Godot 3.5.x; exact local mod-directory behavior can change with the game/mod loader.

For the first smoke test:

1. back up local saves/replays you care about;
2. install `YomiNeural.zip` using the normal YOMI mod workflow for your current build;
3. disable online matchmaking and start a local/sandbox match;
4. control Player 1 and leave the default AI target as Player 2;
5. confirm the overlay changes from `waiting_for_game` to `attached` and then `decision_applied`;
6. verify `user://yomi_neural/telemetry/decisions.jsonl` contains decisions;
7. verify an online/networked session shows `blocked` and no automated action is submitted.

Do not publish a release based only on the offline unit tests. Record the exact YOMI build and mod-loader setup that passes this smoke test.
