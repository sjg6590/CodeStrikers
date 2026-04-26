"""
Example bot: chase the ball and kick toward opponent goal.
Use this as a template for your own AI. Each tick you receive GameState and return Action.
"""

from ai.api import Action, GameState, Vec2


def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    # Opponent goal is the other end of the pitch (assume we attack toward +x or -x)
    # If our team is on the left (negative x), goal is +pitch.max_x; else -pitch.min_x
    my_x = me.position.x
    if my_x < 0:
        goal_center = Vec2(pitch.max_x - 5.0, 0.0)
    else:
        goal_center = Vec2(pitch.min_x + 5.0, 0.0)

    to_ball = ball.position - me.position
    dist_to_ball_sq = to_ball.length_sq()

    # Acceleration magnitude (tune to feel good)
    accel = 3.0
    if dist_to_ball_sq < 0.01:
        move = Vec2(0.0, 0.0)
    else:
        move = to_ball.normalized() * accel

    # When close to ball, kick toward goal
    kick_target = None
    if dist_to_ball_sq < 2.0 * 2.0:  # within ~2 units
        kick_target = goal_center

    return Action(move=move, kick_target=kick_target)
