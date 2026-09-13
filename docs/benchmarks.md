# Benchmarks

Two benchmark layers are intentionally kept separate.

`tools/benchmark.py` measures the raw Python heuristic scorer over generated action lists. `tools/benchmark_profiles.py` compares the four difficulty profiles and also exercises the budgeted `SearchPolicy` against a deterministic synthetic simulator.

```bash
PYTHONPATH=src/ai python tools/benchmark.py --iterations 5000 --actions 24
PYTHONPATH=src/ai python tools/benchmark_profiles.py --heuristic-iterations 3000 --search-iterations 1
```

The profile benchmark reports configured search limits, heuristic decisions per second, search latency, visited nodes, reached depth and whether a budget stopped the search.

These numbers are **not** YOMI Hustle performance numbers. The synthetic simulator is deliberately cheap and exists to detect algorithmic regressions before the native ghost backend is enabled. Real per-turn latency must be measured again inside YOMI after the runtime simulation adapter passes the smoke test.
