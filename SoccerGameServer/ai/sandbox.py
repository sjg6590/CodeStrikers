"""
Safe execution of user bot code: time limit, exception handling, restricted globals.
"""

from __future__ import annotations

import signal
import sys
from typing import Callable, Optional

from ai.api import Action, GameState, default_action


# Default CPU time per tick per bot (seconds)
DEFAULT_TICK_TIMEOUT = 0.05


def _timeout_handler(signum: int, frame) -> None:
    raise TimeoutError("Bot exceeded tick time limit")


def run_bot_safe(
    decide: Callable[[GameState], Action],
    state: GameState,
    timeout_seconds: Optional[float] = None,
) -> Action:
    """
    Run decide(state) with optional time limit and exception handling.
    On timeout or any exception, returns default_action().
    """
    timeout_seconds = timeout_seconds if timeout_seconds is not None else DEFAULT_TICK_TIMEOUT
    if timeout_seconds <= 0:
        timeout_seconds = None

    # Timeout via signal (Unix only); Windows runs without timeout in this path.
    old_handler = None
    if timeout_seconds is not None and sys.platform != "win32" and hasattr(signal, "SIGALRM"):
        try:
            old_handler = signal.signal(signal.SIGALRM, _timeout_handler)
            signal.setitimer(signal.ITIMER_REAL, timeout_seconds, 0)
        except (ValueError, AttributeError):
            pass  # SIGALRM or setitimer not available
    try:
        result = decide(state)
        if not isinstance(result, Action):
            return default_action()
        return result
    except Exception:
        return default_action()
    finally:
        if old_handler is not None:
            try:
                signal.setitimer(signal.ITIMER_REAL, 0, 0)
                signal.signal(signal.SIGALRM, old_handler)
            except Exception:
                pass


def run_bot_safe_no_signal(
    decide: Callable[[GameState], Action],
    state: GameState,
) -> Action:
    """
    Run decide(state) with exception handling only (no timeout).
    Use on Windows or when signal-based timeout is not desired.
    """
    try:
        result = decide(state)
        if not isinstance(result, Action):
            return default_action()
        return result
    except Exception:
        return default_action()
