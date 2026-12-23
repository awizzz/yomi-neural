# Smoke test in the Steam build

The engine is tested against the public source of the game, without a screen. This checks the rest.

1. Install the zip, start a local match, start the AI.
2. Play a full match.
3. Collect and inspect the telemetry:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\collect-smoke-test.ps1
```

```bash
PYTHONPATH=src/ai python tools/inspect_smoke_test.py telemetry/decisions.jsonl
```

`local_core_smoke_pass: true` means moves were played out before choosing, every pick was accepted by the game, and a match was finished. The collector only reads `%APPDATA%\YourOnlyMoveIsHUSTLE\yomi_neural`.
