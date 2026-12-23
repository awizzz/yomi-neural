# Contributing

Keep changes small enough to test and explain. New game-integration assumptions need a source or a reproducible observation from the current YOMI build.

Before opening a PR:

```bash
PYTHONPATH=src/ai python -m unittest discover -s tests -v
PYTHONPATH=src/ai python -m compileall -q src/ai tests tools
python tools/validate_repo.py
python tools/check_gdscript.py
python tools/test_gdscript.py --godot <Godot 3.5.3>
python tools/package_mod.py
```

A change to the engine also needs `tools/arena.py`: it should not lose to the version before it. See `docs/benchmarks.md`.

Do not commit decompiled game files, Steam credentials, API keys, cookies, replay files containing personal identifiers, or third-party assets without redistribution permission.

Changes that weaken `SafetyGate` need an explicit threat-model update in `docs/multiplayer-safety.md` and new regression tests. A settings toggle is not sufficient evidence that a networked lobby is private or that every participant consented.
