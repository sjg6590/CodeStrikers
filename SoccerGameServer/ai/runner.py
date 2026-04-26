"""
Run AI bots each tick: build GameState per player, call decide(), convert to accelerations and kick targets.
"""

from __future__ import annotations

from typing import Callable, Dict, List, Optional, Tuple

from engine.vec2 import Vec2
from engine.ball import Ball
from engine.player import Player

from ai.api import (
    Action,
    BallView,
    GameState,
    PitchView,
    PlayerView,
    default_action,
)
from ai.sandbox import run_bot_safe, run_bot_safe_no_signal


def build_state_for_player(
    player: Player,
    players: List[Player],
    ball: Ball,
    pitch_min_x: float,
    pitch_min_y: float,
    pitch_max_x: float,
    pitch_max_y: float,
    tick: int,
) -> GameState:
    """Build read-only GameState for one player this tick."""
    self_view = PlayerView.from_player(player)
    teammates: List[PlayerView] = []
    opponents: List[PlayerView] = []
    for p in players:
        if p.player_id == player.player_id:
            continue
        pv = PlayerView.from_player(p)
        if p.team_id == player.team_id:
            teammates.append(pv)
        else:
            opponents.append(pv)

    ball_view = BallView.from_ball(ball)
    pitch = PitchView(
        min_x=pitch_min_x,
        min_y=pitch_min_y,
        max_x=pitch_max_x,
        max_y=pitch_max_y,
        width=pitch_max_x - pitch_min_x,
        height=pitch_max_y - pitch_min_y,
    )
    return GameState(
        self_view=self_view,
        teammates=teammates,
        opponents=opponents,
        ball=ball_view,
        pitch=pitch,
        tick=tick,
    )


def run_tick(
    players: List[Player],
    ball: Ball,
    pitch_min_x: float,
    pitch_min_y: float,
    pitch_max_x: float,
    pitch_max_y: float,
    tick: int,
    decide_by_team: Dict[Optional[str], Callable[[GameState], Action]],
    timeout_seconds: Optional[float] = 0.05,
    use_signal_timeout: bool = True,
) -> Tuple[List[Vec2], List[Optional[Vec2]]]:
    """
    Run all bots for this tick. Returns (accelerations, kick_targets) in player order.
    decide_by_team: team_id -> decide(state) -> Action. Use team_id None for players with no team.
    """
    accs: List[Vec2] = []
    kick_targets: List[Optional[Vec2]] = []
    zero = Vec2.zero()

    for player in players:
        state = build_state_for_player(
            player, players, ball,
            pitch_min_x, pitch_min_y, pitch_max_x, pitch_max_y,
            tick,
        )
        decide = decide_by_team.get(player.team_id)
        if decide is None:
            accs.append(zero)
            kick_targets.append(None)
            continue
        if use_signal_timeout and timeout_seconds:
            action = run_bot_safe(decide, state, timeout_seconds=timeout_seconds)
        else:
            from ai.sandbox import run_bot_safe_no_signal
            action = run_bot_safe_no_signal(decide, state)
        accs.append(action.to_acceleration(zero))
        kick_targets.append(action.kick_target)

    return accs, kick_targets


def run_match_with_bots(
    match: "engine.match.Match",
    decide_by_team: Dict[Optional[str], Callable[[GameState], Action]],
    timeout_seconds: Optional[float] = 0.05,
    use_signal_timeout: bool = True,
) -> None:
    """
    Run the full match by calling bots each tick and applying their actions.
    decide_by_team: team_id -> decide(state) -> Action.
    """
    from engine.match import Match
    if not match._initial_player_positions:
        match.snapshot_kickoff_positions()
    total_ticks = int(round(match.config.duration_seconds / match.config.dt))
    for _ in range(total_ticks):
        accs, kick_targets = run_tick(
            match.players,
            match.ball,
            match._min_x, match._min_y, match._max_x, match._max_y,
            match._tick_count,
            decide_by_team,
            timeout_seconds=timeout_seconds,
            use_signal_timeout=use_signal_timeout,
        )
        match.tick(player_accelerations=accs, kick_targets=kick_targets)


def run_match_with_bots_per_player(
    match: "engine.match.Match",
    decide_by_player: Dict[str, Callable[[GameState], Action]],
    timeout_seconds: Optional[float] = 0.05,
    use_signal_timeout: bool = True,
) -> None:
    """
    Run the full match with per-player decide functions.
    decide_by_player: player_id -> decide(state) -> Action
    """
    if not match._initial_player_positions:
        match.snapshot_kickoff_positions()
    total_ticks = int(round(match.config.duration_seconds / match.config.dt))
    zero = Vec2.zero()

    for _ in range(total_ticks):
        accs: List[Vec2] = []
        kick_targets: List[Optional[Vec2]] = []

        for player in match.players:
            state = build_state_for_player(
                player, match.players, match.ball,
                match._min_x, match._min_y, match._max_x, match._max_y,
                match._tick_count,
            )
            decide = decide_by_player.get(player.player_id)
            if decide is None:
                accs.append(zero)
                kick_targets.append(None)
                continue
            if use_signal_timeout and timeout_seconds:
                action = run_bot_safe(decide, state, timeout_seconds=timeout_seconds)
            else:
                action = run_bot_safe_no_signal(decide, state)
            accs.append(action.to_acceleration(zero))
            kick_targets.append(action.kick_target)

        match.tick(player_accelerations=accs, kick_targets=kick_targets)
