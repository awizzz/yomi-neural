# Changelog

## Unreleased

### Added

- local/offline GDScript controller scaffold;
- normalized game-state and legal-action adapters;
- fail-closed network safety gate;
- random/heuristic policies, local AI-vs-AI control, opponent statistics and JSONL telemetry;
- Python reference AI core, expectimax interface, tests and benchmark;
- debug overlay, packaging script and CI configuration.

### Known limitations

- no in-game YOMI 1.10.0 smoke test has been performed from the build environment;
- deterministic game-state simulation is not integrated;
- private experimental multiplayer remains disabled;
- AI-vs-AI, combo optimization and DI search are pending.
