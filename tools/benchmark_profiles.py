#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import time
from dataclasses import replace

from yomi_neural.model import Action, FighterState, GameState, Vec2, WorldState
from yomi_neural.profiles import build_heuristic_policy, PROFILES
from yomi_neural.search import SearchPolicy


OWN_ACTIONS = (
    Action("Jab", category="attack", startup=4, recovery=7, range=75, damage=75),
    Action("Heavy", category="attack", startup=10, recovery=18, range=95, damage=190),
    Action("Sweep", category="attack", startup=8, recovery=15, range=115, damage=125),
    Action("Grab", category="grab", startup=5, recovery=12, range=55, damage=115),
    Action("Block", category="defense", startup=1, recovery=4, range=0, damage=0),
    Action("Dash", category="movement", startup=3, recovery=5, range=0, damage=0),
    Action("Backdash", category="movement", startup=3, recovery=6, range=0, damage=0),
    Action("Projectile", category="attack", startup=16, recovery=20, range=360, damage=105),
)

OPPONENT_ACTIONS = (
    Action("OppJab", category="attack", startup=5, recovery=8, range=80, damage=70),
    Action("OppHeavy", category="attack", startup=11, recovery=18, range=100, damage=170),
    Action("OppBlock", category="defense", startup=1, recovery=4, range=0, damage=0),
    Action("OppDash", category="movement", startup=3, recovery=5, range=0, damage=0),
    Action("OppGrab", category="grab", startup=6, recovery=12, range=55, damage=110),
)


class SyntheticSimulator:
    """Cheap deterministic stand-in used only to measure search overhead."""

    def legal_opponent_actions(self, state: GameState) -> tuple[Action, ...]:
        return OPPONENT_ACTIONS

    def step(self, state: GameState, own_action: Action, opponent_action: Action) -> GameState:
        distance = state.distance
        own_scale = self._hit_scale(own_action, opponent_action, distance)
        opp_scale = self._hit_scale(opponent_action, own_action, distance)
        own_damage = int((own_action.damage or 0) * own_scale)
        opp_damage = int((opponent_action.damage or 0) * opp_scale)

        me_x = state.self_state.position.x
        opp_x = state.opponent_state.position.x
        if own_action.category == "movement":
            direction = -1 if own_action.name == "Backdash" else 1
            me_x += direction * 35
        if opponent_action.category == "movement":
            opp_x -= 30

        me = replace(
            state.self_state,
            hp=max(0, state.self_state.hp - opp_damage),
            position=Vec2(me_x, state.self_state.position.y),
            meter=state.self_state.meter + (1 if own_damage > 0 else 0),
        )
        opponent = replace(
            state.opponent_state,
            hp=max(0, state.opponent_state.hp - own_damage),
            position=Vec2(opp_x, state.opponent_state.position.y),
            meter=state.opponent_state.meter + (1 if opp_damage > 0 else 0),
        )
        world = replace(state.world, tick=state.world.tick + 1, frame=state.world.frame + 1)
        return GameState(me, opponent, world=world, available_actions=OWN_ACTIONS)

    @staticmethod
    def _hit_scale(attacker: Action, defender: Action, distance: float) -> float:
        if not attacker.damage:
            return 0.0
        reach = float(attacker.range or 0.0)
        if reach > 0 and distance > reach:
            return 0.05
        if defender.category == "defense":
            return 0.18 if attacker.category == "attack" else 1.0
        if attacker.category == "grab" and defender.category == "defense":
            return 1.15
        if defender.category == "movement":
            return 0.55
        return 1.0


def sample_state() -> GameState:
    return GameState(
        FighterState(850, 1000, Vec2(0, 0), meter=2, burst=1),
        FighterState(720, 1000, Vec2(70, 0), meter=1, burst=1),
        world=WorldState(frame=300, tick=300, stage_width=600),
        available_actions=OWN_ACTIONS,
    )


def benchmark_heuristic(profile_name: str, iterations: int) -> dict[str, float | int]:
    policy = build_heuristic_policy(profile_name, seed=1337)
    state = sample_state()
    start = time.perf_counter()
    for _ in range(iterations):
        policy.choose(state)
    elapsed = time.perf_counter() - start
    return {
        "iterations": iterations,
        "elapsed_ms": round(elapsed * 1000.0, 3),
        "decisions_per_second": round(iterations / max(elapsed, 1e-12), 2),
    }


def benchmark_search(profile_name: str, iterations: int) -> dict[str, float | int | bool]:
    profile = PROFILES[profile_name]
    simulator = SyntheticSimulator()
    state = sample_state()
    elapsed_total = 0.0
    nodes_total = 0
    depth_total = 0
    budget_stops = 0
    for _ in range(iterations):
        policy = SearchPolicy(
            simulator=simulator,
            limits=profile.search,
            weights=profile.weights,
            opponent_probabilities={
                "attack": 0.34,
                "defense": 0.34,
                "movement": 0.22,
                "grab": 0.10,
            },
        )
        start = time.perf_counter()
        result = policy.choose(state)
        elapsed_total += time.perf_counter() - start
        nodes_total += result.stats.nodes
        depth_total += result.stats.depth_reached
        budget_stops += int(result.stats.stopped_by_budget)
    return {
        "iterations": iterations,
        "elapsed_ms": round(elapsed_total * 1000.0, 3),
        "average_ms": round(elapsed_total * 1000.0 / iterations, 3),
        "average_nodes": round(nodes_total / iterations, 2),
        "average_depth": round(depth_total / iterations, 2),
        "budget_stops": budget_stops,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Benchmark YOMI Neural difficulty profiles")
    parser.add_argument("--heuristic-iterations", type=int, default=3000)
    parser.add_argument("--search-iterations", type=int, default=1)
    args = parser.parse_args()
    if args.heuristic_iterations < 1 or args.search_iterations < 1:
        raise SystemExit("iteration counts must be positive")

    result = {
        "note": "Synthetic benchmark; this does not measure YOMI runtime performance.",
        "profiles": {},
    }
    for name in PROFILES:
        result["profiles"][name] = {
            "configured_search": {
                "max_depth": PROFILES[name].search.max_depth,
                "beam_width": PROFILES[name].search.beam_width,
                "max_nodes": PROFILES[name].search.max_nodes,
                "think_time_ms": PROFILES[name].search.think_time_ms,
            },
            "heuristic": benchmark_heuristic(name, args.heuristic_iterations),
            "search": benchmark_search(name, args.search_iterations),
        }
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
