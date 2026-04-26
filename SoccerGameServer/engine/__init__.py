"""
Soccer simulation engine: deterministic physics, entities, collision, match loop.
"""

from engine.vec2 import Vec2
from engine.ball import Ball
from engine.player import Player
from engine.collision import resolve_collisions
from engine.match import Match, MatchConfig

__all__ = [
    "Vec2",
    "Ball",
    "Player",
    "resolve_collisions",
    "Match",
    "MatchConfig",
]
