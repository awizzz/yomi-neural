from __future__ import annotations

from dataclasses import dataclass

from .model import Action, GameState


@dataclass(frozen=True, slots=True)
class EvaluationWeights:
    hp_delta: float = 1.0
    damage: float = 1.2
    risk: float = 1.1
    distance: float = 0.15
    meter: float = 0.15
    burst: float = 0.3
    kill: float = 8.0
    combo: float = 0.45
    frame_advantage: float = 0.08


@dataclass(frozen=True, slots=True)
class CandidateScore:
    action: str
    total: float
    terms: dict[str, float]


def score_state(
    state: GameState, weights: EvaluationWeights | None = None
) -> float:
    weights = weights or EvaluationWeights()
    me = state.self_state
    opp = state.opponent_state
    hp_term = (me.hp_ratio - opp.hp_ratio) * 100.0 * weights.hp_delta
    meter_term = (me.meter - opp.meter) * weights.meter
    burst_term = (me.burst - opp.burst) * weights.burst
    combo_term = me.combo_count * weights.combo - opp.combo_count * weights.combo
    frame_term = me.frame_advantage * weights.frame_advantage
    return hp_term + meter_term + burst_term + combo_term + frame_term


def score_action(
    state: GameState,
    action: Action,
    weights: EvaluationWeights | None = None,
) -> CandidateScore:
    weights = weights or EvaluationWeights()
    distance = state.distance
    damage = float(action.damage or 0)
    startup = float(action.startup if action.startup is not None else 20)
    recovery = float(action.recovery if action.recovery is not None else 20)
    reach = float(action.range if action.range is not None else 0.0)

    hit_likelihood = 0.15
    if reach > 0:
        hit_likelihood = max(0.05, min(1.0, 1.0 - max(0.0, distance - reach) / max(1.0, reach)))

    speed_bonus = max(-2.0, (20.0 - startup) / 10.0)
    whiff_risk = max(0.0, distance - reach) / max(1.0, distance + 1.0)
    recovery_risk = recovery / 120.0
    resource_cost = action.meter_cost * weights.meter
    kill_bonus = weights.kill if damage >= state.opponent_state.hp and damage > 0 else 0.0

    category_bonus = 0.0
    if action.category in {"block", "defense", "dodge"}:
        category_bonus += 1.0 if state.self_state.hp_ratio < 0.35 else 0.2
    elif action.category in {"grab", "throw"} and distance <= max(reach, 45.0):
        category_bonus += 0.8
    elif action.category in {"movement", "dash"} and distance > max(reach, 100.0):
        category_bonus += 0.4

    terms = {
        "base_state": score_state(state, weights),
        "expected_damage": damage * hit_likelihood * weights.damage,
        "speed": speed_bonus,
        "risk": -(whiff_risk + recovery_risk) * weights.risk * 5.0,
        "resource_cost": -resource_cost,
        "kill": kill_bonus,
        "category": category_bonus,
    }
    return CandidateScore(action=action.name, total=sum(terms.values()), terms=terms)
