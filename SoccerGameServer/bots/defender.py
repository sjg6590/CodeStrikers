"""
Defender bot: hold a defensive line and intercept the ball when it comes close.

Strategy:
- Hold position on our defensive third
- If ball enters our zone, move to intercept it
- Clear the ball upfield when possessed
"""

from ai.api import Action, GameState, Vec2


def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    # Determine which side we defend
    defending_left = me.position.x < 0
    defensive_third_x = pitch.min_x * 0.5 if defending_left else pitch.max_x * 0.5

    # Our home position: hold a line at the defensive third, spread by y
    home_x = defensive_third_x
    home_y = me.position.y  # keep our lane

    # Threat threshold: ball is in our defensive half
    ball_in_our_half = (
        (defending_left and ball.position.x < 0) or
        (not defending_left and ball.position.x > 0)
    )

    if ball_in_our_half:
        target = ball.position
    else:
        target = Vec2(home_x, home_y)

    to_target = target - me.position
    dist_sq = to_target.length_sq()
    move = to_target.normalized() * 3.5 if dist_sq > 0.5 else Vec2(0.0, 0.0)

    # Kick upfield (away from our goal) when on the ball
    kick_target = None
    dist_to_ball_sq = (ball.position - me.position).length_sq()
    if dist_to_ball_sq < 2.0 ** 2:
        # Kick toward opponent half
        kick_x = pitch.max_x - 5.0 if defending_left else pitch.min_x + 5.0
        kick_target = Vec2(kick_x, 0.0)

    return Action(move=move, kick_target=kick_target)
