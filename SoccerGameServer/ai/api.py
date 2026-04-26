"""
Bot API: read-only game state and actions (Screeps-style).
User code receives GameState and returns Action each tick.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import List, Optional

# Bots receive a limited view; we re-export Vec2 so their code can use it
from engine.vec2 import Vec2


# --- Read-only state views (safe to pass to user code) ---

@dataclass(frozen=True)
class PlayerView:
    """Read-only view of a player for bot logic."""

    player_id: str
    position: Vec2
    velocity: Vec2
    team_id: Optional[str]
    speed: float
    kick_strength: float

    @classmethod
    def from_player(cls, p) -> PlayerView:
        # Avoid circular import; accept any object with position, velocity, etc.
        return cls(
            player_id=p.player_id,
            position=Vec2(p.position.x, p.position.y),
            velocity=Vec2(p.velocity.x, p.velocity.y),
            team_id=p.team_id,
            speed=p.speed,
            kick_strength=p.kick_strength,
        )


@dataclass(frozen=True)
class BallView:
    """Read-only view of the ball."""

    position: Vec2
    velocity: Vec2

    @classmethod
    def from_ball(cls, b) -> BallView:
        return cls(
            position=Vec2(b.position.x, b.position.y),
            velocity=Vec2(b.velocity.x, b.velocity.y),
        )


@dataclass(frozen=True)
class PitchView:
    """Pitch bounds (center at origin)."""

    min_x: float
    min_y: float
    max_x: float
    max_y: float
    width: float
    height: float


@dataclass(frozen=True)
class GameState:
    """
    Read-only state for one player's decision this tick.
    - self: this player
    - teammates: same team (excluding self)
    - opponents: other team
    - ball, pitch, tick
    """

    self_view: PlayerView
    teammates: List[PlayerView] = field(default_factory=list)
    opponents: List[PlayerView] = field(default_factory=list)
    ball: BallView = field(default_factory=lambda: BallView(Vec2.zero(), Vec2.zero()))
    pitch: PitchView = field(
        default_factory=lambda: PitchView(-52.5, -34.0, 52.5, 34.0, 105.0, 68.0)
    )
    tick: int = 0

    @property
    def me(self) -> PlayerView:
        """Alias for self_view (Screeps-style: state.me)."""
        return self.self_view


@dataclass
class Action:
    """
    What this player wants to do this tick.
    - move: desired acceleration (Vec2). Applied each tick; velocity is clamped to player.speed.
    - kick_target: world position (Vec2) to kick the ball toward, or None.
      Only has effect when ball is in kick range (overlapping this player).
    """

    move: Optional[Vec2] = None
    kick_target: Optional[Vec2] = None

    def to_acceleration(self, default: Vec2) -> Vec2:
        """Return move if set, else default (e.g. zero)."""
        return self.move if self.move is not None else default


def default_action() -> Action:
    """Safe fallback when bot errors or times out."""
    return Action(move=None, kick_target=None)
