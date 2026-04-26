"""
2D vector math for deterministic simulation.
All operations are explicit and order-stable for replay consistency.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Tuple


@dataclass(frozen=True)
class Vec2:
    """Immutable 2D vector; hashable for use in dicts/sets."""

    x: float
    y: float

    def __add__(self, other: Vec2) -> Vec2:
        return Vec2(self.x + other.x, self.y + other.y)

    def __sub__(self, other: Vec2) -> Vec2:
        return Vec2(self.x - other.x, self.y - other.y)

    def __mul__(self, scalar: float) -> Vec2:
        return Vec2(self.x * scalar, self.y * scalar)

    def __rmul__(self, scalar: float) -> Vec2:
        return self * scalar

    def __neg__(self) -> Vec2:
        return Vec2(-self.x, -self.y)

    def __eq__(self, other: object) -> bool:
        if not isinstance(other, Vec2):
            return False
        return self.x == other.x and self.y == other.y

    def dot(self, other: Vec2) -> float:
        return self.x * other.x + self.y * other.y

    def length_sq(self) -> float:
        return self.dot(self)

    def length(self) -> float:
        return math.sqrt(self.length_sq())

    def normalized(self) -> Vec2:
        L = self.length()
        if L == 0.0:
            return Vec2(0.0, 0.0)
        return Vec2(self.x / L, self.y / L)

    def clamp_length(self, max_len: float) -> Vec2:
        if max_len <= 0.0:
            return Vec2(0.0, 0.0)
        L = self.length()
        if L <= max_len:
            return self
        return self.normalized() * max_len

    def reflect(self, normal: Vec2) -> Vec2:
        """Reflect this vector across the given unit normal (e.g. wall)."""
        n = normal.normalized()
        return self - n * (2.0 * self.dot(n))

    def to_tuple(self) -> Tuple[float, float]:
        return (self.x, self.y)

    @classmethod
    def zero(cls) -> Vec2:
        return cls(0.0, 0.0)
