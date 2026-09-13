from __future__ import annotations

from collections import Counter, defaultdict
from dataclasses import dataclass, field


BUCKETS = ("block", "attack", "movement", "grab", "jump", "burst", "other")


@dataclass(slots=True)
class OpponentModel:
    smoothing: float = 1.0
    global_counts: Counter[str] = field(default_factory=Counter)
    distance_counts: dict[str, Counter[str]] = field(default_factory=lambda: defaultdict(Counter))

    def observe(self, action_name: str, category: str, distance: float) -> None:
        bucket = self._bucket(category, action_name)
        self.global_counts[bucket] += 1
        self.distance_counts[self._distance_band(distance)][bucket] += 1

    def probabilities(self, distance: float | None = None) -> dict[str, float]:
        counts = self.global_counts
        if distance is not None:
            local = self.distance_counts.get(self._distance_band(distance))
            if local and sum(local.values()) >= 3:
                counts = local
        denom = sum(counts.values()) + self.smoothing * len(BUCKETS)
        return {
            bucket: (counts[bucket] + self.smoothing) / denom
            for bucket in BUCKETS
        }

    @staticmethod
    def _distance_band(distance: float) -> str:
        if distance < 80:
            return "close"
        if distance < 220:
            return "mid"
        return "far"

    @staticmethod
    def _bucket(category: str, action_name: str) -> str:
        value = f"{category} {action_name}".lower()
        if "burst" in value:
            return "burst"
        if any(token in value for token in ("block", "parry", "guard")):
            return "block"
        if any(token in value for token in ("grab", "throw")):
            return "grab"
        if "jump" in value:
            return "jump"
        if any(token in value for token in ("dash", "walk", "move", "teleport")):
            return "movement"
        if any(token in value for token in ("attack", "strike", "slash", "kick", "punch", "shoot")):
            return "attack"
        return "other"
