# YOMI Neural

A CPU opponent for **Your Only Move Is HUSTLE**. Before every move it copies the match, plays its options out against your likely answers, and picks what holds up.

It chooses directions, charge, block height and timing, free cancels and DI, works out its combos, and adapts to your habits during the match. It never looks at what you have just picked.

## Install

1. Put `YomiNeural.zip` in the `mods` folder next to the game's executable. The zip comes from CI, or from `python tools/package_mod.py`.
2. Enable mods in the game's options and restart.
3. Start a local match. Choose a level, a style and the side the AI plays, then press Enter.

F8 pauses the AI and brings the panel back. Setting the side to `Both` makes it play itself.

**Made for local matches.** Online, the AI stays off until you press F8, and only for that match. The mod is client-side: nobody else needs it, and the game does not tell your opponent that an AI is playing. Only use F8 against someone who agreed to it.

## Levels

| Level | Lines played out per turn | Settles for a near miss | Fumbles a combo hit |
| --- | ---: | ---: | ---: |
| `human-ish` | 25 | 25% | 25% |
| `strong` | 100 | 3.5% | |
| `monster` | 180 | 0.8% | |
| `no-mercy` | 300 | | |

Thinking happens while you choose. How long it takes depends on the machine.

## Results

Full matches with the game's own engine:

| | Won | Health left, out of 1500 |
| --- | ---: | ---: |
| `strong` vs the previous version's `no-mercy` | 10 of 10 | 1393 |
| `strong` vs random play | 5 of 5 | 1391 |
| `strong` vs someone who only grabs | 3 of 3 | 1450 |
| `strong` vs someone who only blocks | 3 of 3 | 1500 |
| `strong` vs someone who only keeps away and shoots | 3 of 3 | 1307 |
| `no-mercy` vs `human-ish` | 4 of 4 | 812 |

No human has played it yet.

See [docs/benchmarks.md](docs/benchmarks.md) to run them, and [docs/status.md](docs/status.md) for what has and has not been checked.

## Development

```bash
PYTHONPATH=src/ai python -m unittest discover -s tests
python tools/check_gdscript.py
python tools/test_gdscript.py --godot <Godot 3.5.3>
python tools/package_mod.py
```

```text
src/mod/YomiNeural/   the mod
src/ai/yomi_neural/   reference policies and telemetry analysis, not used in game
config/               default settings
tests/                Python and GDScript tests
tools/                packaging, checks, arena
docs/                 how it works
```

Start with [docs/architecture.md](docs/architecture.md) and [docs/ai-engine.md](docs/ai-engine.md).

## License

MIT for the code in this repository. The game, its assets and third-party mods are not included; references are in [docs/research.md](docs/research.md).
