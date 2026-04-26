"""
Midfielder bot: box-to-box — support attack and track back to defend.

Strategy:
- Hold the center of the pitch
- Chase the ball if no teammate is closer
- Pass (kick) toward an open teammate when in possession, else shoot
"""

from ai.api import Action, GameState, Vec2


def _closest_player_to_ball(players, ball_pos):
    best = None
    best_dist = float("inf")
    for p in players:
        d = (p.position - ball_pos).length_sq()
        if d < best_dist:
            best_dist = d
            best = p
    return best, best_dist


def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    # Am I the closest teammate to the ball?
    _, my_dist_sq = (ball.position - me.position), (ball.position - me.position).length_sq()
    closest_tm, closest_dist_sq = _closest_player_to_ball(state.teammates, ball.position)

    i_am_closest = my_dist_sq <= (closest_dist_sq if closest_tm else float("inf"))

    if i_am_closest:
        target = ball.position
    else:
        # Hold a central position, biased toward the ball's y
        center_x = 0.0
        center_y = ball.position.y * 0.4
        target = Vec2(center_x, center_y)

    to_target = target - me.position
    dist_sq = to_target.length_sq()
    move = to_target.normalized() * 4.0 if dist_sq > 0.5 else Vec2(0.0, 0.0)

    kick_target = None
    dist_to_ball_sq = (ball.position - me.position).length_sq()
    if dist_to_ball_sq < 2.0 ** 2:
        # Try to find an open forward teammate
        attacking_left = me.position.x < 0
        best_tm = None
        best_x = None
        for tm in state.teammates:
            if (attacking_left and tm.position.x > me.position.x) or \
               (not attacking_left and tm.position.x < me.position.x):
                if best_x is None or (attacking_left and tm.position.x > best_x) or \
                                      (not attacking_left and tm.position.x < best_x):
                    best_tm = tm
                    best_x = tm.position.x
        if best_tm:
            kick_target = best_tm.position
        else:
            # Shoot on goal
            goal_x = pitch.max_x - 5.0 if attacking_left else pitch.min_x + 5.0
            kick_target = Vec2(goal_x, 0.0)

    return Action(move=move, kick_target=kick_target)
