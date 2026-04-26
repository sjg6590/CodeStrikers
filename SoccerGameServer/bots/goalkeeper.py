"""
Goalkeeper bot: stay on the goal line and move to block shots.

Strategy:
- Stay near own goal (x = pitch edge)
- Track ball's y position to intercept
- Only rush the ball if it's very close to the goal
"""

from ai.api import Action, GameState, Vec2


def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    # Stay on our goal line (a few units in front of the net)
    if me.position.x < 0:
        goal_line_x = pitch.min_x + 4.0   # defending left goal
        danger_x = -30.0                   # rush if ball crosses this
    else:
        goal_line_x = pitch.max_x - 4.0   # defending right goal
        danger_x = 30.0

    # Clamp our y to stay within the posts (roughly ±9 units)
    post_half = 9.0
    target_y = max(-post_half, min(post_half, ball.position.y))
    target = Vec2(goal_line_x, target_y)

    # Rush the ball if it's threatening our goal
    ball_in_danger = (
        (me.position.x < 0 and ball.position.x < danger_x) or
        (me.position.x > 0 and ball.position.x > danger_x)
    )
    if ball_in_danger:
        target = ball.position

    to_target = target - me.position
    dist_sq = to_target.length_sq()

    move = to_target.normalized() * 3.5 if dist_sq > 0.25 else Vec2(0.0, 0.0)

    # Kick away from goal when we have the ball
    kick_target = None
    dist_to_ball_sq = (ball.position - me.position).length_sq()
    if dist_to_ball_sq < 2.0 ** 2:
        # Kick toward the center of the pitch (clear it)
        kick_target = Vec2(0.0, 0.0)

    return Action(move=move, kick_target=kick_target)
