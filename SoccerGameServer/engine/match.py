"""
Match loop: fixed timestep tick, collision resolution, goal detection, replay log.
Deterministic: same config and initial state → same replay.
"""

from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Dict, List, Optional, Tuple

from engine.vec2 import Vec2
from engine.ball import Ball
from engine.player import Player
from engine.collision import resolve_collisions

# Standard FIFA goal width: 7.32 m → half = 3.66 m
_DEFAULT_GOAL_WIDTH = 7.32
# Kickoff pause: number of ticks to hold after a goal before resuming
_KICKOFF_PAUSE_TICKS = 60  # 1 second at 60 Hz


@dataclass
class MatchConfig:
    """Pitch and simulation parameters."""

    pitch_width: float = 105.0
    pitch_height: float = 68.0
    dt: float = 1.0 / 60.0          # 60 ticks per second
    duration_seconds: float = 10.0
    ball_friction: float = 0.98
    ball_bounce: float = 0.8
    goal_width: float = _DEFAULT_GOAL_WIDTH  # total goal width (meters)
    kickoff_pause_ticks: int = _KICKOFF_PAUSE_TICKS
    collision_substeps: int = 3


@dataclass
class GoalEvent:
    """Recorded goal event."""
    tick: int
    side: str          # "left" or "right"
    scorer: str        # team_id of the team that scored
    score: Tuple[int, int]  # (team_a, team_b) score at moment of goal


class Match:
    """
    Single match: ball, players, fixed timestep updates, goal detection, and replay frames.

    Goal convention (matching run_match.py default team setup):
        team_a attacks toward +x  →  scores by putting ball in RIGHT goal (side="right")
        team_b attacks toward -x  →  scores by putting ball in LEFT  goal (side="left")
    """

    def __init__(self, config: Optional[MatchConfig] = None) -> None:
        self.config = config or MatchConfig()
        self.ball = Ball(friction=self.config.ball_friction)
        self.players: List[Player] = []
        self._frames: List[dict] = []
        self._tick_count = 0

        # Score: [team_a_goals, team_b_goals]
        self.score: List[int] = [0, 0]
        self.goal_events: List[GoalEvent] = []

        # Kickoff state: ticks remaining in post-goal pause
        self._kickoff_pause_remaining: int = 0
        # Store kickoff positions so we can reset after a goal
        self._initial_ball_position: Vec2 = Vec2.zero()
        self._initial_ball_velocity: Vec2 = Vec2.zero()
        self._initial_player_positions: List[Vec2] = []
        self._initial_player_velocities: List[Vec2] = []

        # Pitch bounds (center at origin)
        self._min_x = -self.config.pitch_width / 2.0
        self._max_x = self.config.pitch_width / 2.0
        self._min_y = -self.config.pitch_height / 2.0
        self._max_y = self.config.pitch_height / 2.0

        # Goal half-width for collision/bounce logic
        self._goal_half_width: float = self.config.goal_width / 2.0

    # ------------------------------------------------------------------
    # Setup helpers
    # ------------------------------------------------------------------

    def add_player(self, player: Player) -> None:
        self.players.append(player)

    def snapshot_kickoff_positions(self) -> None:
        """
        Call this after all players have been added and ball positioned, but before
        the first tick.  Stores positions used to reset after each goal.
        """
        self._initial_ball_position = Vec2(self.ball.position.x, self.ball.position.y)
        self._initial_ball_velocity = Vec2(self.ball.velocity.x, self.ball.velocity.y)
        self._initial_player_positions = [Vec2(p.position.x, p.position.y) for p in self.players]
        self._initial_player_velocities = [Vec2(p.velocity.x, p.velocity.y) for p in self.players]

    def _reset_to_kickoff(self) -> None:
        """Reset ball and all players to their initial positions for kickoff."""
        self.ball.position = self._initial_ball_position
        self.ball.velocity = self._initial_ball_velocity
        for p, pos, vel in zip(
            self.players,
            self._initial_player_positions,
            self._initial_player_velocities,
        ):
            p.position = pos
            p.velocity = vel
        self._kickoff_pause_remaining = self.config.kickoff_pause_ticks

    # ------------------------------------------------------------------
    # Core tick
    # ------------------------------------------------------------------

    def tick(
        self,
        player_accelerations: Optional[List[Vec2]] = None,
        kick_targets: Optional[List[Optional[Vec2]]] = None,
    ) -> Optional[GoalEvent]:
        """
        One simulation step. Returns a GoalEvent if a goal was scored this tick, else None.

        During the kickoff pause after a goal, players can still move but the ball is
        held at centre until the pause expires (bots can't score instantly on reset).
        """
        dt = self.config.dt
        accs = player_accelerations or [Vec2.zero() for _ in self.players]
        if len(accs) < len(self.players):
            accs = accs + [Vec2.zero()] * (len(self.players) - len(accs))

        scored_event: Optional[GoalEvent] = None

        if self._kickoff_pause_remaining > 0:
            # Post-goal pause: move players but freeze ball
            for p, acc in zip(self.players, accs):
                p.step(dt, acc)
            self._kickoff_pause_remaining -= 1
        else:
            # Normal tick (substepped) to reduce ball tunneling through players.
            substeps = max(1, int(self.config.collision_substeps))
            sub_dt = dt / float(substeps)
            goal_side: Optional[str] = None
            for _ in range(substeps):
                for p, acc in zip(self.players, accs):
                    p.step(sub_dt, acc)

                goal_side = self.ball.step(
                    sub_dt,
                    self._min_x, self._min_y, self._max_x, self._max_y,
                    bounce_coef=self.config.ball_bounce,
                    goal_half_width=self._goal_half_width,
                )

                resolve_collisions(
                    self.ball, self.players,
                    self._min_x, self._min_y, self._max_x, self._max_y,
                    kick_targets=kick_targets,
                )
                if goal_side is not None:
                    break

            if goal_side is not None:
                # Determine which team scored
                # "right" goal → team_a scored; "left" goal → team_b scored
                if goal_side == "right":
                    self.score[0] += 1
                    scorer = "team_a"
                else:
                    self.score[1] += 1
                    scorer = "team_b"

                scored_event = GoalEvent(
                    tick=self._tick_count,
                    side=goal_side,
                    scorer=scorer,
                    score=(self.score[0], self.score[1]),
                )
                self.goal_events.append(scored_event)
                self._reset_to_kickoff()

        # Record frame (always, even during pause)
        frame = {
            "tick": self._tick_count,
            "ball": self.ball.to_replay_dict(),
            "players": [p.to_replay_dict() for p in self.players],
            "score": [self.score[0], self.score[1]],
        }
        if scored_event is not None:
            frame["goal"] = {
                "side": scored_event.side,
                "scorer": scored_event.scorer,
            }
        self._frames.append(frame)
        self._tick_count += 1

        return scored_event

    # ------------------------------------------------------------------
    # Run helpers
    # ------------------------------------------------------------------

    def run(
        self,
        player_accelerations_cb: Optional[Callable[[int], Optional[List[Vec2]]]] = None,
    ) -> None:
        """
        Run match for config.duration_seconds.
        player_accelerations_cb(tick_index) -> list of Vec2 per player (optional).
        """
        # Snapshot kickoff if not done yet
        if not self._initial_player_positions:
            self.snapshot_kickoff_positions()

        total_ticks = int(round(self.config.duration_seconds / self.config.dt))
        for _ in range(total_ticks):
            accs = None
            if player_accelerations_cb is not None:
                accs = player_accelerations_cb(self._tick_count)
            self.tick(accs)

    # ------------------------------------------------------------------
    # Replay output
    # ------------------------------------------------------------------

    def get_replay(self) -> dict:
        """Build full replay dict (metadata + frames + goal events)."""
        winner = "draw"
        if self.score[0] > self.score[1]:
            winner = "team_a"
        elif self.score[1] > self.score[0]:
            winner = "team_b"

        return {
            "metadata": {
                "pitch_width": self.config.pitch_width,
                "pitch_height": self.config.pitch_height,
                "goal_width": self.config.goal_width,
                "ball_radius": self.ball.radius,
                "dt": self.config.dt,
                "duration_seconds": self.config.duration_seconds,
                "total_ticks": len(self._frames),
                "final_score": {"team_a": self.score[0], "team_b": self.score[1]},
                "result": {
                    "winner": winner,
                    "is_draw": winner == "draw",
                },
            },
            "goal_events": [
                {
                    "tick": g.tick,
                    "side": g.side,
                    "scorer": g.scorer,
                    "score_after": list(g.score),
                }
                for g in self.goal_events
            ],
            "frames": self._frames,
        }

    def write_replay_json(self, path: str | Path) -> None:
        """Write replay to a JSON file."""
        path = Path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        with open(path, "w") as f:
            json.dump(self.get_replay(), f, indent=2)
