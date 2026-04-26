"""
Minimal example bot: do nothing. Useful as an opponent or to test the runner.
"""

from ai.api import Action, GameState


def decide(state: GameState) -> Action:
    return Action(move=None, kick_target=None)
