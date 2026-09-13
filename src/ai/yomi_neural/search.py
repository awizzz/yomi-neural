from __future__ import annotations

from dataclasses import dataclass, field
from time import perf_counter
from typing import Protocol

from .evaluation import EvaluationWeights, score_action, score_state
from .model import Action, GameState


class Simulator(Protocol):
    def legal_opponent_actions(self, state: GameState) -> tuple[Action, ...]: ...

    def step(self, state: GameState, own_action: Action, opponent_action: Action) -> GameState: ...


@dataclass(slots=True)
class ExpectimaxSearch:
    """One-ply simultaneous-action search over an injected deterministic simulator."""

    simulator: Simulator
    weights: EvaluationWeights = EvaluationWeights()

    def score_action(
        self,
        state: GameState,
        own_action: Action,
        opponent_probabilities: dict[str, float],
    ) -> float:
        responses = self.simulator.legal_opponent_actions(state)
        if not responses:
            return score_state(state, self.weights)
        probabilities = _response_probabilities(responses, opponent_probabilities)
        return sum(
            probability
            * score_state(self.simulator.step(state, own_action, response), self.weights)
            for probability, response in zip(probabilities, responses, strict=True)
        )


@dataclass(frozen=True, slots=True)
class SearchLimits:
    max_depth: int = 2
    beam_width: int = 8
    max_nodes: int = 5000
    think_time_ms: int = 100


@dataclass(frozen=True, slots=True)
class SearchStats:
    depth_reached: int
    nodes: int
    elapsed_ms: float
    cache_hits: int
    stopped_by_budget: bool


@dataclass(frozen=True, slots=True)
class SearchCandidate:
    action: str
    score: float


@dataclass(frozen=True, slots=True)
class SearchResult:
    action: Action
    score: float
    candidates: tuple[SearchCandidate, ...]
    stats: SearchStats


@dataclass(slots=True)
class SearchPolicy:
    simulator: Simulator
    limits: SearchLimits = SearchLimits()
    weights: EvaluationWeights = EvaluationWeights()
    opponent_probabilities: dict[str, float] = field(default_factory=dict)
    _deadline: float = field(init=False, default=0.0, repr=False)
    _nodes: int = field(init=False, default=0, repr=False)
    _cache_hits: int = field(init=False, default=0, repr=False)
    _stopped_by_budget: bool = field(init=False, default=False, repr=False)
    _cache: dict[tuple[object, ...], float] = field(init=False, default_factory=dict, repr=False)

    def choose(self, state: GameState) -> SearchResult:
        if not state.available_actions:
            raise ValueError("no legal actions")

        start = perf_counter()
        self._deadline = start + max(0, self.limits.think_time_ms) / 1000.0
        self._nodes = 0
        self._cache_hits = 0
        self._stopped_by_budget = False
        self._cache.clear()

        ranked = self._shortlist(state)
        best_action = ranked[0]
        best_score = float("-inf")
        depth_reached = 0
        final_candidates: tuple[SearchCandidate, ...] = ()

        # Iterative deepening preserves the best fully evaluated shallower result if
        # a node/time budget expires in the middle of the next depth.
        for depth in range(1, max(1, self.limits.max_depth) + 1):
            iteration: list[SearchCandidate] = []
            complete = True
            for action in ranked:
                if self._budget_exhausted():
                    complete = False
                    break
                value = self._action_value(state, action, depth)
                iteration.append(SearchCandidate(action.name, value))
                if self._stopped_by_budget:
                    complete = False
                    break
            if not complete or not iteration:
                break
            iteration.sort(key=lambda item: (-item.score, item.action))
            best_name = iteration[0].action
            best_action = next(action for action in ranked if action.name == best_name)
            best_score = iteration[0].score
            final_candidates = tuple(iteration)
            depth_reached = depth

        if not final_candidates:
            fallback = score_action(state, best_action, self.weights).total
            best_score = fallback
            final_candidates = (SearchCandidate(best_action.name, fallback),)

        elapsed_ms = (perf_counter() - start) * 1000.0
        return SearchResult(
            action=best_action,
            score=best_score,
            candidates=final_candidates,
            stats=SearchStats(
                depth_reached=depth_reached,
                nodes=self._nodes,
                elapsed_ms=elapsed_ms,
                cache_hits=self._cache_hits,
                stopped_by_budget=self._stopped_by_budget,
            ),
        )

    def _action_value(self, state: GameState, own_action: Action, depth: int) -> float:
        responses = self.simulator.legal_opponent_actions(state)
        if not responses:
            return score_state(state, self.weights)
        probabilities = _response_probabilities(responses, self.opponent_probabilities)
        expected = 0.0
        completed_probability = 0.0
        for probability, response in zip(probabilities, responses, strict=True):
            if self._budget_exhausted():
                break
            next_state = self.simulator.step(state, own_action, response)
            self._nodes += 1
            completed_probability += probability
            expected += probability * self._value(next_state, depth - 1)
            if self._stopped_by_budget:
                break
        if completed_probability < 1.0:
            self._stopped_by_budget = True
        return expected / max(completed_probability, 1e-12)

    def _value(self, state: GameState, depth: int) -> float:
        if depth <= 0 or not state.available_actions:
            return score_state(state, self.weights)
        key = self._cache_key(state, depth)
        cached = self._cache.get(key)
        if cached is not None:
            self._cache_hits += 1
            return cached
        if self._budget_exhausted():
            return score_state(state, self.weights)

        best = float("-inf")
        for action in self._shortlist(state):
            if self._budget_exhausted():
                break
            best = max(best, self._action_value(state, action, depth))
            if self._stopped_by_budget:
                break
        if best == float("-inf"):
            best = score_state(state, self.weights)
        if not self._stopped_by_budget:
            self._cache[key] = best
        return best

    def _shortlist(self, state: GameState) -> tuple[Action, ...]:
        width = max(1, self.limits.beam_width)
        ranked = sorted(
            state.available_actions,
            key=lambda action: (-score_action(state, action, self.weights).total, action.name),
        )
        return tuple(ranked[:width])

    def _budget_exhausted(self) -> bool:
        if self._nodes >= max(1, self.limits.max_nodes):
            self._stopped_by_budget = True
            return True
        if self.limits.think_time_ms <= 0:
            return False
        if perf_counter() >= self._deadline:
            self._stopped_by_budget = True
            return True
        return False

    @staticmethod
    def _cache_key(state: GameState, depth: int) -> tuple[object, ...]:
        me = state.self_state
        opp = state.opponent_state
        return (
            depth,
            me.hp,
            me.meter,
            me.burst,
            round(me.position.x, 4),
            round(me.position.y, 4),
            me.current_state,
            opp.hp,
            opp.meter,
            opp.burst,
            round(opp.position.x, 4),
            round(opp.position.y, 4),
            opp.current_state,
            state.world.tick,
            tuple(action.name for action in state.available_actions),
        )


def _response_probabilities(
    responses: tuple[Action, ...],
    probabilities_by_category: dict[str, float],
) -> list[float]:
    if not responses:
        return []
    raw = [max(0.0, probabilities_by_category.get(action.category, 0.0)) for action in responses]
    total = sum(raw)
    if total <= 0:
        return [1.0 / len(responses)] * len(responses)
    return [value / total for value in raw]
