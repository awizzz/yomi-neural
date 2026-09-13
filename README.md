# YOMI Neural

YOMI Neural is an experimental AI controller for **Your Only Move Is HUSTLE**. The first development build focuses on a small, inspectable loop: read the live combat state, enumerate currently enabled actions, score them, and submit the selected action through the fighter's normal action-selection hook.

This repository is not a cheat for public matches. The 0.0.x code path refuses to control a fighter whenever Godot has an active network peer. Private experimental multiplayer is a later target, but it will not be enabled until consent and lobby type can be established from runtime state instead of a settings checkbox.

## Current status

What exists in `main`:

- normalized game-state extraction for HP, position, velocity, meter, Burst, state, combo counters and world objects;
- dynamic action discovery from `P1ActionButtons` / `P2ActionButtons`;
- action application through `BaseChar.on_action_selected()` with the native `action_selected` signal as fallback;
- fail-closed network safety gate;
- deterministic random and heuristic policies in the Python reference core;
- random and heuristic GDScript policies selectable by configuration;
- four deterministic difficulty profiles: `human-ish`, `strong`, `monster`, and `no-mercy`;
- smoothed opponent-action statistics;
- local single-AI or AI-vs-AI control via `controlled_player: p1`, `p2` or `both`;
- JSONL decision + match-end telemetry with an offline multi-match analyzer;
- an in-game debug overlay;
- offline unit tests and a small benchmark harness;
- packaging script for the YOMI mod zip.

What is **not** claimed yet:

- the mod has not been smoke-tested inside a local YOMI Hustle 1.10.0 installation from this environment;
- action metadata is best-effort because characters expose different state fields;
- native ghost simulation has an experimental adapter but still needs in-game timing validation;
- budgeted search, combo optimization and DI optimization exist in the Python core but are not wired to live decisions yet;
- networked/private experimental control is deliberately disabled.

See [`docs/status.md`](docs/status.md) for the acceptance matrix.


## Difficulty profiles

Set `ai.difficulty` in `config/default.json` or your user config to one of:

| Profile | Intended behavior | Search budget | Mistake rate | Adaptation |
| --- | --- | ---: | ---: | ---: |
| `human-ish` | readable, fallible, varied | depth 1 / 120 nodes | 16% | light |
| `strong` | default competitive heuristic | depth 2 / 1,200 nodes | 3.5% | solid |
| `monster` | low-error, high-pressure | depth 3 / 7,000 nodes | 0.8% | full |
| `no-mercy` | deterministic best-choice bias | depth 4 / 24,000 nodes | 0% | amplified |

The live GDScript heuristic already uses the profile's deterministic mistake rate, opponent-model strength and weight scaling. The deeper search budgets are currently consumed only by the Python search engine until the ghost simulator passes the in-game smoke test.

## Development

Python 3.10+ is enough for the offline AI tests:

```bash
PYTHONPATH=src/ai python -m unittest discover -s tests -v
PYTHONPATH=src/ai python tools/benchmark.py
PYTHONPATH=src/ai python tools/benchmark_profiles.py
python tools/validate_repo.py
python tools/package_mod.py
```

The mod scripts target the Godot 3.5.x line used by the current YOMI modding toolchain. Installation and the required local smoke test are in [`docs/installation.md`](docs/installation.md).

## Layout

```text
src/mod/YomiNeural/   Godot mod loaded by YOMI Hustle
src/ai/yomi_neural/   offline/reference AI core for tests and benchmarks
config/                repository defaults and AI weights
tests/                 unit and safety regression tests
tools/                 packaging, validation and benchmark scripts
docs/                  architecture, research and operating notes
```

## Safety boundary

`SafetyGate.gd` is evaluated before the controller attaches and again before every automated action. In the current build, `SceneTree.network_peer != null` is an unconditional deny. The corresponding Python safety model and repository validator are covered by tests so a normal configuration change cannot silently enable online control.

See [`docs/multiplayer-safety.md`](docs/multiplayer-safety.md).

## License

YOMI Neural's original code is MIT licensed. YOMI Hustle, its assets, and third-party mods are not included. Research references are listed in [`docs/research.md`](docs/research.md); no game assets or third-party source files are vendored here.
