from __future__ import annotations

from dataclasses import dataclass

from .evaluation import EvaluationWeights
from .search import SearchLimits


@dataclass(frozen=True, slots=True)
class DifficultyProfile:
    name: str
    weights: EvaluationWeights
    search: SearchLimits
    mistake_rate: float
    adaptation_strength: float
    top_k: int


PROFILES: dict[str, DifficultyProfile] = {
    "human-ish": DifficultyProfile(
        name="human-ish",
        weights=EvaluationWeights(
            hp_delta=1.0,
            damage=0.9,
            risk=0.8,
            distance=0.25,
            meter=0.10,
            burst=0.20,
            kill=5.0,
            combo=0.30,
            frame_advantage=0.04,
        ),
        search=SearchLimits(max_depth=1, beam_width=6, max_nodes=120, think_time_ms=40),
        mistake_rate=0.16,
        adaptation_strength=0.35,
        top_k=4,
    ),
    "strong": DifficultyProfile(
        name="strong",
        weights=EvaluationWeights(),
        search=SearchLimits(max_depth=2, beam_width=12, max_nodes=1200, think_time_ms=180),
        mistake_rate=0.035,
        adaptation_strength=0.75,
        top_k=3,
    ),
    "monster": DifficultyProfile(
        name="monster",
        weights=EvaluationWeights(
            hp_delta=1.1,
            damage=1.35,
            risk=1.25,
            distance=0.12,
            meter=0.18,
            burst=0.35,
            kill=12.0,
            combo=0.60,
            frame_advantage=0.12,
        ),
        search=SearchLimits(max_depth=3, beam_width=16, max_nodes=7000, think_time_ms=450),
        mistake_rate=0.008,
        adaptation_strength=1.0,
        top_k=2,
    ),
    "no-mercy": DifficultyProfile(
        name="no-mercy",
        weights=EvaluationWeights(
            hp_delta=1.2,
            damage=1.5,
            risk=1.4,
            distance=0.10,
            meter=0.22,
            burst=0.45,
            kill=20.0,
            combo=0.85,
            frame_advantage=0.16,
        ),
        search=SearchLimits(max_depth=4, beam_width=24, max_nodes=24000, think_time_ms=900),
        mistake_rate=0.0,
        adaptation_strength=1.25,
        top_k=1,
    ),
}

ALIASES = {
    "human": "human-ish",
    "humanish": "human-ish",
    "normal": "strong",
    "hard": "monster",
    "nightmare": "no-mercy",
    "nomercy": "no-mercy",
    "no_mercy": "no-mercy",
}


def get_profile(name: str) -> DifficultyProfile:
    normalized = name.strip().lower().replace("_", "-")
    normalized = ALIASES.get(normalized, normalized)
    try:
        return PROFILES[normalized]
    except KeyError as exc:
        choices = ", ".join(PROFILES)
        raise ValueError(f"unknown difficulty profile {name!r}; choose one of: {choices}") from exc


def build_heuristic_policy(name: str, *, seed: int | None = 1337):
    from .policies import HeuristicPolicy

    profile = get_profile(name)
    return HeuristicPolicy(
        weights=profile.weights,
        adaptation_strength=profile.adaptation_strength,
        mistake_rate=profile.mistake_rate,
        top_k=profile.top_k,
        seed=seed,
    )
