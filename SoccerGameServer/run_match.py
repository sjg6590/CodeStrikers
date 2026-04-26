#!/usr/bin/env python3
"""
Run a local match and output JSON replay.
- Without args: run with built-in AI bots (Screeps-style: each team controlled by a bot script).
- With --no-bots: run with deterministic test movement (no AI).

Usage:
  python run_match.py              # AI bots from bots/chase_ball.py vs bots/stand_still.py
  python run_match.py --no-bots   # Original hardcoded accelerations
  python run_match.py --team-a bots/chase_ball.py --team-b bots/chase_ball.py  # Both chase

Output: replay.json in the current directory.
"""

import argparse
import sys
from pathlib import Path

# Ensure project root is on path
sys.path.insert(0, str(Path(__file__).resolve().parent))

from engine.vec2 import Vec2
from engine.ball import Ball
from engine.player import Player
from engine.match import Match, MatchConfig


def setup_teams(match: Match, config: MatchConfig) -> None:
    """Place 11v11: team_a (home) right half, team_b (away) left half."""
    half_w = config.pitch_width / 2.0
    half_h = config.pitch_height / 2.0
    team_a_positions = [
        Vec2(42.0, 0.0),
        Vec2(38.0, -22.0), Vec2(38.0, -8.0), Vec2(38.0, 8.0), Vec2(38.0, 22.0),
        Vec2(28.0, -25.0), Vec2(28.0, -10.0), Vec2(28.0, 10.0), Vec2(28.0, 25.0),
        Vec2(18.0, -12.0), Vec2(18.0, 12.0),
    ]
    for i, pos in enumerate(team_a_positions, start=1):
        match.add_player(Player(
            player_id=f"home_{i}",
            position=pos,
            team_id="team_a",
            speed=6.0,
            kick_strength=14.0,
        ))
    team_b_positions = [
        Vec2(-42.0, 0.0),
        Vec2(-38.0, -22.0), Vec2(-38.0, -8.0), Vec2(-38.0, 8.0), Vec2(-38.0, 22.0),
        Vec2(-28.0, -25.0), Vec2(-28.0, -10.0), Vec2(-28.0, 10.0), Vec2(-28.0, 25.0),
        Vec2(-18.0, -12.0), Vec2(-18.0, 12.0),
    ]
    for i, pos in enumerate(team_b_positions, start=1):
        match.add_player(Player(
            player_id=f"away_{i}",
            position=pos,
            team_id="team_b",
            speed=5.0,
            kick_strength=12.0,
        ))


def run_with_bots(match: Match, team_a_bot: Path, team_b_bot: Path) -> None:
    from ai.loader import load_bot
    from ai.runner import run_match_with_bots

    decide_a = load_bot(team_a_bot)
    decide_b = load_bot(team_b_bot)
    decide_by_team = {
        "team_a": decide_a,
        "team_b": decide_b,
    }
    run_match_with_bots(match, decide_by_team, timeout_seconds=0.05)


def run_without_bots(match: Match) -> None:
    def accelerations(tick: int):
        t = tick % 90
        if t < 45:
            return [Vec2(-0.15, 0.0)] * 11 + [Vec2(0.12, 0.0)] * 11
        return [Vec2(0.05, 0.0)] * 11 + [Vec2(-0.05, 0.0)] * 11

    match.run(player_accelerations_cb=accelerations)


def main() -> None:
    parser = argparse.ArgumentParser(description="Run soccer match and write replay.json")
    parser.add_argument("--no-bots", action="store_true", help="Use hardcoded movement instead of AI bots")
    parser.add_argument("--team-a", type=Path, default=Path("bots/chase_ball.py"), help="Bot script for team A")
    parser.add_argument("--team-b", type=Path, default=Path("bots/stand_still.py"), help="Bot script for team B")
    parser.add_argument("--duration", type=float, default=10.0, help="Match duration in seconds")
    args = parser.parse_args()

    config = MatchConfig(
        pitch_width=105.0,
        pitch_height=68.0,
        dt=1.0 / 60.0,
        duration_seconds=args.duration,
    )
    match = Match(config)
    match.ball.position = Vec2(0.0, 0.0)
    match.ball.velocity = Vec2(8.0, 3.0)
    setup_teams(match, config)
    match.snapshot_kickoff_positions()

    if args.no_bots:
        run_without_bots(match)
    else:
        base = Path(__file__).resolve().parent
        team_a = base / args.team_a if not args.team_a.is_absolute() else args.team_a
        team_b = base / args.team_b if not args.team_b.is_absolute() else args.team_b
        run_with_bots(match, team_a, team_b)

    out_path = Path(__file__).parent / "replay.json"
    match.write_replay_json(out_path)
    replay = match.get_replay()
    print(f"Replay written to {out_path}")
    print(f"Frames: {len(replay['frames'])}")
    score = replay['metadata']['final_score']
    print(f"Final score: team_a {score['team_a']} - team_b {score['team_b']}")
    for g in replay['goal_events']:
        print(f"  Goal tick={g['tick']}: {g['scorer']} ({g['side']} goal) score={g['score_after']}")


if __name__ == "__main__":
    main()
