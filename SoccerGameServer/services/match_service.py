"""
Match service: spin up a match from player/team config, run it, return replay.
Supports per-player ai_source (each player can have their own bot code).
"""

from __future__ import annotations

from typing import Dict, List, Optional

from engine.vec2 import Vec2
from engine.player import Player
from engine.match import Match, MatchConfig

_DEFAULT_BOT_SOURCE = """
from ai.api import Action, GameState, Vec2

def decide(state: GameState) -> Action:
    ball = state.ball
    me = state.me
    pitch = state.pitch
    to_ball = ball.position - me.position
    dist_sq = to_ball.length_sq()
    move = to_ball.normalized() * 3.0 if dist_sq > 0.01 else Vec2(0.0, 0.0)
    goal_x = pitch.max_x - 5.0 if me.position.x < 0 else pitch.min_x + 5.0
    kick_target = Vec2(goal_x, 0.0) if dist_sq < 4.0 else None
    return Action(move=move, kick_target=kick_target)
"""


def _default_positions(team: str, count: int) -> list[Vec2]:
    positions = []
    sign = 1.0 if team == "team_a" else -1.0
    xs = [sign * x for x in [42.0, 38.0, 38.0, 38.0, 38.0, 28.0, 28.0, 28.0, 28.0, 18.0, 18.0]]
    ys = [0.0, -22.0, -8.0, 8.0, 22.0, -25.0, -10.0, 10.0, 25.0, -12.0, 12.0]
    for i in range(count):
        positions.append(Vec2(xs[i % len(xs)], ys[i % len(ys)]))
    return positions


def run_match(
    team_a: List[Dict],
    team_b: List[Dict],
    duration_seconds: float = 90.0,
    dt: float = 1.0 / 60.0,
) -> dict:
    from ai.loader import get_decide_from_code
    from ai.runner import run_match_with_bots_per_player

    config = MatchConfig(
        duration_seconds=duration_seconds,
        dt=dt,
    )
    match = Match(config)

    # Compile a decide fn per player; fall back to team-wide then default
    decide_by_player: Dict[str, object] = {}
    used_player_ids: set[str] = set()

    for team_id, players_data, positions in [
        ("team_a", team_a, _default_positions("team_a", len(team_a))),
        ("team_b", team_b, _default_positions("team_b", len(team_b))),
    ]:
        # Team-wide fallback: first player with ai_source, else default
        team_source = next(
            (p["ai_source"] for p in players_data if p.get("ai_source")),
            _DEFAULT_BOT_SOURCE,
        )
        team_decide = get_decide_from_code(team_source, name=f"{team_id}_default")

        for i, (p_data, pos) in enumerate(zip(players_data, positions)):
            raw_id = p_data.get("id")
            if raw_id is None or str(raw_id).strip() == "":
                pid = f"{team_id}_{i+1}"
            else:
                pid = str(raw_id).strip()
            if pid in used_player_ids:
                suffix = 2
                base = pid
                while f"{base}_{suffix}" in used_player_ids:
                    suffix += 1
                pid = f"{base}_{suffix}"
            used_player_ids.add(pid)
            player = Player(
                player_id=pid,
                position=pos,
                team_id=team_id,
                speed=float(p_data.get("speed", 6.0)),
                kick_strength=float(p_data.get("kick_strength", 14.0)),
                lineup_position=str(p_data.get("position", "")).strip() or None,
            )
            match.add_player(player)

            # Per-player bot (if provided), else team fallback
            src = p_data.get("ai_source", "")
            if src and src.strip():
                try:
                    decide_by_player[pid] = get_decide_from_code(src, name=pid)
                except Exception:
                    decide_by_player[pid] = team_decide
            else:
                decide_by_player[pid] = team_decide

    match.ball.position = Vec2(0.0, 0.0)
    match.ball.velocity = Vec2(4.0, 1.5)
    match.snapshot_kickoff_positions()

    run_match_with_bots_per_player(match, decide_by_player, timeout_seconds=0.05)

    return match.get_replay()
