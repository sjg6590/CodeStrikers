"""
Ball entity: position, velocity, friction, and boundary bounce.
Deterministic: same inputs produce same state after step().
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Optional, Tuple

from engine.vec2 import Vec2


@dataclass
class Ball:
    """Ball with radius, friction, and rectangular boundary bounce."""

    position: Vec2 = field(default_factory=Vec2.zero)
    velocity: Vec2 = field(default_factory=Vec2.zero)
    radius: float = 0.11  # ~11 cm
    friction: float = 0.98  # per-tick multiplier (deterministic)

    def step(
        self,
        dt: float,
        pitch_min_x: float,
        pitch_min_y: float,
        pitch_max_x: float,
        pitch_max_y: float,
        bounce_coef: float = 0.8,
        goal_half_width: Optional[float] = None,
    ) -> Optional[str]:
        """
        Advance ball by dt: move, apply friction, then bounce off boundaries.

        goal_half_width: half-width of each goal opening (centered on y=0).
            When ball crosses an x goal-line within this y range, no bounce occurs and
            a goal event is returned: "left" or "right".
            Outside the goal opening the ball bounces off the post/wall normally.

        Returns: "left", "right", or None.
        """
        # Move
        self.position = self.position + self.velocity * dt
        # Friction (scale velocity)
        self.velocity = self.velocity * (self.friction ** dt)

        half = self.radius
        px, py = self.position.x, self.position.y
        vx, vy = self.velocity.x, self.velocity.y

        goal_event: Optional[str] = None

        # --- Left goal line (min_x) ---
        if px < pitch_min_x + half:
            if goal_half_width is not None and abs(py) < goal_half_width:
                goal_event = "left"
                self.velocity = Vec2.zero()
            else:
                self.position = Vec2(pitch_min_x + half, py)
                self.velocity = Vec2(-vx * bounce_coef, vy * bounce_coef)

        # --- Right goal line (max_x) ---
        if px > pitch_max_x - half:
            if goal_half_width is not None and abs(py) < goal_half_width:
                goal_event = "right"
                self.velocity = Vec2.zero()
            else:
                self.position = Vec2(pitch_max_x - half, py)
                self.velocity = Vec2(-vx * bounce_coef, vy * bounce_coef)

        # --- Sidelines (always bounce) ---
        if py < pitch_min_y + half:
            self.position = Vec2(self.position.x, pitch_min_y + half)
            self.velocity = Vec2(self.velocity.x * bounce_coef, -self.velocity.y * bounce_coef)
        if py > pitch_max_y - half:
            self.position = Vec2(self.position.x, pitch_max_y - half)
            self.velocity = Vec2(self.velocity.x * bounce_coef, -self.velocity.y * bounce_coef)

        return goal_event

    def apply_impulse(self, impulse: Vec2) -> None:
        """Add impulse to velocity (e.g. from kick)."""
        self.velocity = self.velocity + impulse

    def to_replay_dict(self) -> dict:
        return {
            "x": round(self.position.x, 6),
            "y": round(self.position.y, 6),
            "vx": round(self.velocity.x, 6),
            "vy": round(self.velocity.y, 6),
            "r": round(self.radius, 6),
        }
