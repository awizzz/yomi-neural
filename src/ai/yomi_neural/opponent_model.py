from __future__ import annotations

from collections import Counter, defaultdict
from dataclasses import dataclass, field

BUCKETS = ("block", "attack", "movement", "grab", "jump", "burst", "other")


@dataclass(slots=True)
class OpponentModel:
    smoothing: float = 1.0
    global_counts: Counter[str] = field(default_factory=Counter)
    distance_counts: dict[str, Counter[str]] = field(default_factory=lambda: defaultdict(Counter))
    transition_counts: dict[str, Counter[str]] = field(default_factory=lambda: defaultdict(Counter))
    last_bucket: str | None = None

    def observe(self, action_name: str, category: str, distance: float) -> None:
        bucket = self._bucket(category, action_name)
        self.global_counts[bucket] += 1
        self.distance_counts[self._distance_band(distance)][bucket] += 1
        if self.last_bucket is not None:
            self.transition_counts[self.last_bucket][bucket] += 1
        self.last_bucket = bucket

    def probabilities(self, distance: float | None = None) -> dict[str, float]:
        counts = self.global_counts
        if self.last_bucket is not None:
            transitions = self.transition_counts.get(self.last_bucket)
            if transitions and sum(transitions.values()) >= 3:
                counts = transitions
            elif distance is not None:
                counts = self._distance_or_global(distance)
        elif distance is not None:
            counts = self._distance_or_global(distance)
        denom = sum(counts.values()) + self.smoothing * len(BUCKETS)
        return {
            bucket: (counts[bucket] + self.smoothing) / denom
            for bucket in BUCKETS
        }

    def snapshot(self, distance: float | None = None) -> dict[str, object]:
        probabilities = self.probabilities(distance)
        source = "global"
        if self.last_bucket is not None:
            transitions = self.transition_counts.get(self.last_bucket)
            if transitions and sum(transitions.values()) >= 3:
                source = f"after:{self.last_bucket}"
            elif distance is not None and self._has_local_sample(distance):
                source = f"distance:{self._distance_band(distance)}"
        elif distance is not None and self._has_local_sample(distance):
            source = f"distance:{self._distance_band(distance)}"
        return {
            "last_bucket": self.last_bucket,
            "source": source,
            "probabilities": probabilities,
        }

    def _distance_or_global(self, distance: float) -> Counter[str]:
        local = self.distance_counts.get(self._distance_band(distance))
        if local and sum(local.values()) >= 3:
            return local
        return self.global_counts

    def _has_local_sample(self, distance: float) -> bool:
        local = self.distance_counts.get(self._distance_band(distance))
        return bool(local and sum(local.values()) >= 3)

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
