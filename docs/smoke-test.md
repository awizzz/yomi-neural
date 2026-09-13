# Local smoke test

The first real YOMI 1.10.x run should validate the local controller before any native-search backend is enabled.

## Procedure

1. Install the current `YomiNeural.zip` development build.
2. Start a local/offline match with vanilla characters.
3. Confirm the overlay says `YOMI NEURAL — LOCAL AI ACTIVE`.
4. Record the `Ghost sim:` line. `ready — native ghost primitives available` means only that the runtime contract probe passed; it does **not** yet prove candidate simulation correctness.
5. Let the AI submit multiple decisions and complete one match if possible.
6. From a checkout of this repository, run:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\collect-smoke-test.ps1
```

The collector reads only `%APPDATA%\YourOnlyMoveIsHUSTLE\yomi_neural` and writes `yomi-neural-smoke-<timestamp>.zip` to the Desktop. It does not copy saves, replays, Steam identifiers, or unrelated YOMI files.

## Offline inspection

Extract the bundle and inspect its telemetry with:

```bash
PYTHONPATH=src/ai python tools/inspect_smoke_test.py telemetry/decisions.jsonl
```

`local_core_smoke_pass: true` requires all three pieces of evidence: a supported runtime capability probe, at least one successfully applied automated decision, and a completed match event.

This only closes the local controller portion of the validation. Issue #2 additionally requires a controlled `simulate_pair` trial whose source/ghost signatures match and whose live source signature remains unchanged.
