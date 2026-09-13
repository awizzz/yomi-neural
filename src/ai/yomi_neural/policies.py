from __future__ import annotations

import random
from dataclasses import dataclass, field

from .evaluation import CandidateScore, EvaluationWeights, score_action
from .model import Action, GameState
from .opponent_model import OpponentModel


@dataclass(frozen=True, slots=True)
class Decision:
    action: Action
    candidates: tuple[CandidateScore, ...]
    policy: str


@dataclass(slots=True)
class RandomPolicy:
    seed: int | None = None
    _rng: random.Random = field(init=False, repr=False)

    def __post_init__(self) -> None:
        self._rng = random.Random(self.seed)

    def choose(self, state: GameState) -> Decision:
        if not state.available_actions:
            raise ValueError("no legal actions")
        action = self._rng.choice(state.available_actions)
        return Decision(action=action, candidates=(), policy="random")


@dataclass(slots=True)
class HeuristicPolicy:
    weights: EvaluationWeights = EvaluationWeights()
    opponent_model: OpponentModel = field(default_factory=OpponentModel)

    def choose(self, state: GameState) -> Decision:
        if not state.available_actions:
            raise ValueError("no legal actions")
        scored = tuple(
            sorted(
                (score_action(state, action, self.weights) for action in state.available_actions),
                key=lambda item: (-item.total, item.action),
            )
        )
        best_name = scored[0].action
        action = next(action for action in state.available_actions if action.name == best_name)
        return Decision(action=action, candidates=scored, policy="heuristic")
