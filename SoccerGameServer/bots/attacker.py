"""
Attacker bot: aggressive forward — make runs, shoot on sight.

Strategy:
- Sprint toward the ball
- If behind the ball (further from opponent goal), make a forward run
- Shoot immediately when in range, prefer corners of the goal
"""

from ai.api import Action, GameState, Vec2


def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    attacking_left = me.position.x < 0
    goal_x = pitch.max_x - 3.0 if attacking_left else pitch.min_x + 3.0

    dist_to_ball_sq = (ball.position - me.position).length_sq()
    ball_ahead = (attacking_left and ball.position.x > me.position.x) or \
                 (not attacking_left and ball.position.x < me.position.x)

    if ball_ahead or dist_to_ball_sq < 10.0 ** 2:
        target = ball.position
    else:
        # Make a forward run into space ahead of the ball
        run_x = ball.position.x + (15.0 if attacking_left else -15.0)
        run_x = max(pitch.min_x + 5.0, min(pitch.max_x - 5.0, run_x))
        target = Vec2(run_x, me.position.y * 0.5)  # drift toward center

    to_target = target - me.position
    dist_sq = to_target.length_sq()
    move = to_target.normalized() * 5.0 if dist_sq > 0.25 else Vec2(0.0, 0.0)

    # Shoot: aim for near post (offset goal y to make keeper move)
    kick_target = None
    if dist_to_ball_sq < 3.0 ** 2:
        goal_y = 6.0 if me.position.y < 0 else -6.0  # aim far post
        kick_target = Vec2(goal_x, goal_y)

    return Action(move=move, kick_target=kick_target)
