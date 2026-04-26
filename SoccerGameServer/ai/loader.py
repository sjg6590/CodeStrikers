"""
Load user bot code and expose decide(state) -> Action.
Each bot file must define: def decide(state: GameState) -> Action
"""

from __future__ import annotations

import importlib.util
from pathlib import Path
from typing import Callable, Optional

from ai.api import Action, GameState


def load_bot(bot_path: str | Path) -> Callable[[GameState], Action]:
    """
    Load a bot module from a Python file.
    The file must define a function: decide(state: GameState) -> Action
    Returns the decide function.
    """
    path = Path(bot_path).resolve()
    if not path.is_file():
        raise FileNotFoundError(f"Bot file not found: {path}")

    name = f"bot_{path.stem}_{id(path)}"
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise ValueError(f"Could not load spec for {path}")

    module = importlib.util.module_from_spec(spec)

    # Inject only what we want the bot to see at load time (optional)
    # The sandbox will restrict what runs at execution time
    spec.loader.exec_module(module)

    if not hasattr(module, "decide"):
        raise ValueError(
            f"Bot file must define 'decide(state) -> Action'. File: {path}"
        )
    decide = getattr(module, "decide")
    if not callable(decide):
        raise ValueError(f"'decide' in {path} is not callable")
    return decide


def get_decide_from_code(code: str, name: str = "user_bot") -> Callable[[GameState], Action]:
    """
    Compile and load bot from source string (e.g. from editor).
    name is used for error messages and module identity.
    """
    spec = importlib.util.spec_from_loader(
        name,
        loader=None,
        origin=f"<{name}>",
        is_package=False,
    )
    if spec is None:
        raise ValueError("Could not create spec for inline bot")
    module = importlib.util.module_from_spec(spec)
    code_obj = compile(code, f"<{name}>", "exec")
    exec(code_obj, module.__dict__)
    if not hasattr(module, "decide"):
        raise ValueError("Bot code must define 'decide(state) -> Action'")
    decide = getattr(module, "decide")
    if not callable(decide):
        raise ValueError("'decide' is not callable")
    return decide
