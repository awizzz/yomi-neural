from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any


@dataclass(frozen=True, slots=True)
class Vec2:
    x: float = 0.0
    y: float = 0.0

    def distance_to(self, other: "Vec2") -> float:
        return ((self.x - other.x) ** 2 + (self.y - other.y) ** 2) ** 0.5


@dataclass(frozen=True, slots=True)
class FighterState:
    hp: int
    max_hp: int
    position: Vec2
    velocity: Vec2 = Vec2()
    meter: int = 0
    burst: int = 0
    grounded: bool = True
    current_state: str = ""
    combo_count: int = 0
    blockstun: int = 0
    hitlag: int = 0
    frame_advantage: int = 0
    character: str = "unknown"
    extras: dict[str, Any] = field(default_factory=dict)

    @property
    def hp_ratio(self) -> float:
        return self.hp / max(1, self.max_hp)


@dataclass(frozen=True, slots=True)
class WorldState:
    frame: int = 0
    tick: int = 0
    stage_width: float = 0.0
    projectiles: tuple[dict[str, Any], ...] = ()


@dataclass(frozen=True, slots=True)
class Action:
    name: str
    category: str = "unknown"
    startup: int | None = None
    active: int | None = None
    recovery: int | None = None
    range: float | None = None
    damage: int | None = None
    meter_cost: int = 0
    movement: Vec2 = Vec2()
    invulnerable: bool = False
    armor: bool = False
    cancel_options: tuple[str, ...] = ()
    direction_options: tuple[str, ...] = ()
    parameters: dict[str, Any] = field(default_factory=dict)
    metadata: dict[str, Any] = field(default_factory=dict)


@dataclass(frozen=True, slots=True)
class GameState:
    self_state: FighterState
    opponent_state: FighterState
    world: WorldState = WorldState()
    available_actions: tuple[Action, ...] = ()

    @property
    def distance(self) -> float:
        return self.self_state.position.distance_to(self.opponent_state.position)
