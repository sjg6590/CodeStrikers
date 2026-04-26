"""
Deterministic collision: ball–boundary (handled in Ball.step), ball–player (kick),
player–boundary (separate), optional player–player (simple push).
"""

from __future__ import annotations

from typing import List, Optional

from engine.vec2 import Vec2
from engine.ball import Ball
from engine.player import Player


def _distance_sq(a: Vec2, b: Vec2) -> float:
    dx = b.x - a.x
    dy = b.y - a.y
    return dx * dx + dy * dy


def resolve_ball_player(
    ball: Ball,
    player: Player,
    kick_direction: Optional[Vec2] = None,
) -> None:
    """
    If ball and player overlap, separate and resolve stable contact.
    kick_direction: if given (non-zero), kick the ball in this direction (normalized);
    otherwise use the collision normal.
    """
    delta = ball.position - player.position
    dist_sq = delta.length_sq()
    min_dist = ball.radius + player.radius
    min_dist_sq = min_dist * min_dist
    if dist_sq >= min_dist_sq:
        return
    if dist_sq == 0.0:
        # Deterministic fallback when centers overlap exactly.
        rel = ball.velocity - player.velocity
        if rel.length_sq() > 0.0:
            n = rel.normalized()
        elif kick_direction is not None and kick_direction.length_sq() > 0.0:
            n = kick_direction.normalized()
        else:
            n = Vec2(1.0, 0.0)
        dist = 0.0
    else:
        dist = dist_sq ** 0.5
        n = delta * (1.0 / dist)

    # Separate the ball out of penetration.
    overlap = min_dist - dist
    ball.position = ball.position + n * overlap

    # Resolve contact using relative velocity to avoid random direction flips.
    rel = ball.velocity - player.velocity
    vn = rel.dot(n)
    if vn < 0.0:
        restitution = 0.35
        rel = rel - n * ((1.0 + restitution) * vn)
        ball.velocity = player.velocity + rel

    # Optional kick intent nudges velocity toward a target direction.
    if kick_direction is not None and kick_direction.length_sq() > 0.0:
        kick_n = kick_direction.normalized()
        current_speed = ball.velocity.length()
        target_speed = max(current_speed, player.kick_strength)
        target_velocity = kick_n * target_speed
        kick_blend = 0.2
        ball.velocity = ball.velocity * (1.0 - kick_blend) + target_velocity * kick_blend


def resolve_player_boundary(
    player: Player,
    pitch_min_x: float,
    pitch_min_y: float,
    pitch_max_x: float,
    pitch_max_y: float,
) -> None:
    """Clamp player position to pitch and zero normal velocity at boundary."""
    r = player.radius
    px, py = player.position.x, player.position.y
    vx, vy = player.velocity.x, player.velocity.y
    if px < pitch_min_x + r:
        px = pitch_min_x + r
        vx = 0.0
    if px > pitch_max_x - r:
        px = pitch_max_x - r
        vx = 0.0
    if py < pitch_min_y + r:
        py = pitch_min_y + r
        vy = 0.0
    if py > pitch_max_y - r:
        py = pitch_max_y - r
        vy = 0.0
    player.position = Vec2(px, py)
    player.velocity = Vec2(vx, vy)


def resolve_player_player(a: Player, b: Player) -> None:
    """
    Simple elastic separation: if two players overlap, push them apart
    along the line between centers (equal mass, symmetric).
    """
    delta = b.position - a.position
    dist_sq = delta.length_sq()
    min_dist = a.radius + b.radius
    min_dist_sq = min_dist * min_dist
    if dist_sq >= min_dist_sq or dist_sq == 0.0:
        return
    dist = dist_sq ** 0.5
    n = delta.normalized()
    overlap = min_dist - dist
    half = overlap * 0.5
    a.position = a.position - n * half
    b.position = b.position + n * half


def resolve_collisions(
    ball: Ball,
    players: List[Player],
    pitch_min_x: float,
    pitch_min_y: float,
    pitch_max_x: float,
    pitch_max_y: float,
    kick_targets: Optional[List[Optional[Vec2]]] = None,
) -> None:
    """
    Run all collision resolution in a fixed order for determinism:
    ball–player (each player), then player–boundary (each), then player–player (pairs).
    kick_targets: optional list, one per player; if set, kick direction is (target - player.position).
    """
    for i, p in enumerate(players):
        kick_dir: Optional[Vec2] = None
        if kick_targets is not None and i < len(kick_targets) and kick_targets[i] is not None:
            to_target = kick_targets[i] - p.position
            if to_target.length_sq() > 0:
                kick_dir = to_target.normalized()
        resolve_ball_player(ball, p, kick_direction=kick_dir)
    for p in players:
        resolve_player_boundary(p, pitch_min_x, pitch_min_y, pitch_max_x, pitch_max_y)
    for i in range(len(players)):
        for j in range(i + 1, len(players)):
            resolve_player_player(players[i], players[j])
