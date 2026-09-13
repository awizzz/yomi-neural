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
        prediction = self.opponent_model.probabilities(state.distance)
        candidates = []
        for action in state.available_actions:
            base = score_action(state, action, self.weights)
            adjustment = self._prediction_adjustment(action.category, prediction)
            terms = dict(base.terms)
            terms["opponent_model"] = adjustment
            candidates.append(
                CandidateScore(action=base.action, total=base.total + adjustment, terms=terms)
            )
        scored = tuple(sorted(candidates, key=lambda item: (-item.total, item.action)))
        best_name = scored[0].action
        action = next(action for action in state.available_actions if action.name == best_name)
        return Decision(action=action, candidates=scored, policy="heuristic")

    @staticmethod
    def _prediction_adjustment(category: str, prediction: dict[str, float]) -> float:
        if category in {"block", "defense", "dodge"}:
            return prediction.get("attack", 0.0) * 2.0
        if category in {"grab", "throw"}:
            return prediction.get("block", 0.0) * 2.4
        if category == "attack":
            return (
                prediction.get("movement", 0.0) * 0.7
                - prediction.get("block", 0.0) * 0.5
            )
        if category in {"movement", "dash"}:
            return prediction.get("attack", 0.0) * 0.4
        return 0.0
