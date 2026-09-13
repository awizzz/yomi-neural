from __future__ import annotations

from dataclasses import dataclass
from typing import Protocol

from .model import Action, GameState, Vec2


class DiSimulator(Protocol):
    def step_di(self, state: GameState, direction: Vec2) -> GameState: ...


@dataclass(frozen=True, slots=True)
class DiCandidate:
    direction: Vec2
    score: float


@dataclass(frozen=True, slots=True)
class DiResult:
    direction: Vec2
    score: float
    candidates: tuple[DiCandidate, ...]


@dataclass(slots=True)
class DiOptimizer:
    simulator: DiSimulator

    DEFAULT_DIRECTIONS = (
        Vec2(0, 0),
        Vec2(1, 0),
        Vec2(-1, 0),
        Vec2(0, 1),
        Vec2(0, -1),
        Vec2(1, 1),
        Vec2(1, -1),
        Vec2(-1, 1),
        Vec2(-1, -1),
    )

    def choose(
        self,
        state: GameState,
        directions: tuple[Vec2, ...] | None = None,
    ) -> DiResult:
        options = directions or self.DEFAULT_DIRECTIONS
        if not options:
            raise ValueError("no DI directions")
        candidates = tuple(
            DiCandidate(
                direction=direction,
                score=self._score(self.simulator.step_di(state, direction)),
            )
            for direction in options
        )
        ranked = tuple(
            sorted(candidates, key=lambda item: (-item.score, item.direction.x, item.direction.y))
        )
        return DiResult(ranked[0].direction, ranked[0].score, ranked)

    @staticmethod
    def _score(state: GameState) -> float:
        me = state.self_state
        score = 0.0
        if me.hp > 0:
            score += 10000.0
        score += me.hp_ratio * 1000.0
        score -= state.opponent_state.combo_count * 25.0

        if state.world.stage_width > 0:
            edge_room = state.world.stage_width - abs(me.position.x)
            score += max(-state.world.stage_width, edge_room) * 0.5

        # Escaping farther from the attacker is useful after a launch, but it is a
        # secondary objective behind survival, HP and stage safety.
        score += min(state.distance, 500.0) * 0.1
        return score


class ComboSimulator(Protocol):
    def step_combo(self, state: GameState, action: Action) -> GameState: ...


@dataclass(frozen=True, slots=True)
class ComboLimits:
    max_depth: int = 6
    beam_width: int = 8
    max_nodes: int = 2000


@dataclass(frozen=True, slots=True)
class ComboCandidate:
    sequence: tuple[str, ...]
    score: float
    damage: int
    meter_gain: int
    continues: bool


@dataclass(frozen=True, slots=True)
class ComboResult:
    sequence: tuple[str, ...]
    score: float
    candidates: tuple[ComboCandidate, ...]
    nodes: int


@dataclass(slots=True)
class ComboOptimizer:
    simulator: ComboSimulator
    limits: ComboLimits = ComboLimits()

    def choose(self, state: GameState) -> ComboResult:
        if not state.available_actions:
            raise ValueError("no combo actions")

        start_hp = state.opponent_state.hp
        start_meter = state.self_state.meter
        frontier: list[tuple[GameState, tuple[str, ...]]] = [(state, ())]
        evaluated: list[ComboCandidate] = []
        nodes = 0

        for _depth in range(max(1, self.limits.max_depth)):
            next_frontier: list[tuple[GameState, tuple[str, ...], float]] = []
            for current, sequence in frontier:
                for action in current.available_actions:
                    if nodes >= max(1, self.limits.max_nodes):
                        break
                    result = self.simulator.step_combo(current, action)
                    nodes += 1
                    next_sequence = sequence + (action.name,)
                    candidate = self._candidate(
                        result,
                        next_sequence,
                        start_hp=start_hp,
                        start_meter=start_meter,
                    )
                    evaluated.append(candidate)
                    if candidate.continues:
                        next_frontier.append((result, next_sequence, candidate.score))
                if nodes >= max(1, self.limits.max_nodes):
                    break
            if not next_frontier or nodes >= max(1, self.limits.max_nodes):
                break
            next_frontier.sort(key=lambda item: (-item[2], item[1]))
            frontier = [
                (next_state, sequence)
                for next_state, sequence, _score in next_frontier[: max(1, self.limits.beam_width)]
            ]

        if not evaluated:
            raise RuntimeError("combo simulator produced no candidates")
        ranked = tuple(
            sorted(evaluated, key=lambda item: (-item.score, len(item.sequence), item.sequence))
        )
        best = ranked[0]
        return ComboResult(
            sequence=best.sequence,
            score=best.score,
            candidates=ranked[: max(1, self.limits.beam_width)],
            nodes=nodes,
        )

    @staticmethod
    def _candidate(
        state: GameState,
        sequence: tuple[str, ...],
        *,
        start_hp: int,
        start_meter: int,
    ) -> ComboCandidate:
        damage = max(0, start_hp - state.opponent_state.hp)
        meter_gain = state.self_state.meter - start_meter
        continues = bool(state.available_actions) and state.opponent_state.hp > 0
        score = float(damage)
        score += meter_gain * 8.0
        score += 35.0 if continues else 0.0

        if state.opponent_state.hp <= 0:
            score += 5000.0
        if state.world.stage_width > 0:
            corner_pressure = abs(state.opponent_state.position.x) / state.world.stage_width
            score += max(0.0, min(1.0, corner_pressure)) * 50.0

        # Prefer a shorter route when two routes reach the same practical outcome.
        score -= max(0, len(sequence) - 1) * 0.25
        return ComboCandidate(sequence, score, damage, meter_gain, continues)
