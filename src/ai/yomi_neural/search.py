from __future__ import annotations

from dataclasses import dataclass
from typing import Protocol

from .evaluation import EvaluationWeights, score_state
from .model import Action, GameState


class Simulator(Protocol):
    def legal_opponent_actions(self, state: GameState) -> tuple[Action, ...]: ...

    def step(self, state: GameState, own_action: Action, opponent_action: Action) -> GameState: ...


@dataclass(slots=True)
class ExpectimaxSearch:
    """One-ply simultaneous-action search over an injected deterministic simulator.

    The game adapter will eventually provide the simulator. Keeping it behind a protocol
    lets the search code be tested without redistributing or importing game code.
    """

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
        raw = [max(0.0, opponent_probabilities.get(action.category, 0.0)) for action in responses]
        total = sum(raw)
        probabilities = (
            [value / total for value in raw]
            if total > 0
            else [1 / len(responses)] * len(responses)
        )
        return sum(
            probability
            * score_state(self.simulator.step(state, own_action, response), self.weights)
            for probability, response in zip(probabilities, responses, strict=True)
        )
