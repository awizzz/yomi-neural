#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import random
import time

from yomi_neural.model import Action, FighterState, GameState, Vec2
from yomi_neural.policies import HeuristicPolicy


def build_state(rng: random.Random, action_count: int) -> GameState:
    actions = tuple(
        Action(
            name=f"Move{i}",
            category="attack" if i % 3 else "movement",
            startup=rng.randint(3, 30),
            recovery=rng.randint(5, 40),
            range=rng.randint(20, 500),
            damage=rng.randint(0, 250),
            meter_cost=rng.randint(0, 2),
        )
        for i in range(action_count)
    )
    return GameState(
        FighterState(rng.randint(200, 1000), 1000, Vec2(0, 0), meter=rng.randint(0, 5)),
        FighterState(rng.randint(200, 1000), 1000, Vec2(rng.randint(20, 500), 0)),
        available_actions=actions,
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--iterations", type=int, default=5000)
    parser.add_argument("--actions", type=int, default=24)
    args = parser.parse_args()
    rng = random.Random(1337)
    policy = HeuristicPolicy()
    states = [build_state(rng, args.actions) for _ in range(100)]
    start = time.perf_counter()
    for index in range(args.iterations):
        policy.choose(states[index % len(states)])
    elapsed = time.perf_counter() - start
    print(json.dumps({
        "iterations": args.iterations,
        "actions_per_state": args.actions,
        "elapsed_ms": round(elapsed * 1000, 2),
        "decisions_per_second": round(args.iterations / max(elapsed, 1e-9), 2),
    }, indent=2))


if __name__ == "__main__":
    main()
