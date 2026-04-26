"""
Player entity: position, velocity, and stats (speed, kick strength).
Deterministic movement and stats used by collision/kick logic.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Optional

from engine.vec2 import Vec2


@dataclass
class Player:
    """Player with id, position, velocity, radius, and stats."""

    player_id: str
    position: Vec2 = field(default_factory=Vec2.zero)
    velocity: Vec2 = field(default_factory=Vec2.zero)
    radius: float = 0.3  # collision radius
    speed: float = 5.0  # max speed (units per second)
    kick_strength: float = 12.0  # impulse magnitude when kicking ball
    team_id: Optional[str] = None
    lineup_position: Optional[str] = None

    def step(self, dt: float, acceleration: Vec2) -> None:
        """
        Advance player by dt: integrate acceleration into velocity,
        clamp to max speed, then move.
        """
        self.velocity = self.velocity + acceleration * dt
        self.velocity = Vec2(
            max(-self.speed, min(self.speed, self.velocity.x)),
            max(-self.speed, min(self.speed, self.velocity.y)),
        )
        self.position = self.position + self.velocity * dt

    def set_velocity(self, v: Vec2) -> None:
        """Set velocity (clamped to max speed)."""
        self.velocity = v.clamp_length(self.speed)

    def to_replay_dict(self) -> dict:
        # Always emit a string: JSON null becomes Variant null in Godot and breaks
        # `dict.get("position", "")` (default is ignored when the key exists).
        lineup = self.lineup_position or ""
        return {
            "id": self.player_id,
            "x": round(self.position.x, 6),
            "y": round(self.position.y, 6),
            "vx": round(self.velocity.x, 6),
            "vy": round(self.velocity.y, 6),
            "r": round(self.radius, 6),
            "team_id": self.team_id,
            "position": lineup,
        }
