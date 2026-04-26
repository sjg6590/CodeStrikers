"""
Replay storage: save and load match replays from disk.
"""

from __future__ import annotations

import json
import uuid
import sys
from pathlib import Path
from typing import Optional

# When run as PyInstaller bundle, store replays next to the executable
if getattr(sys, "frozen", False):
    _base = Path(sys.executable).parent
else:
    _base = Path(__file__).resolve().parent.parent
REPLAYS_DIR = _base / "replays"


def _ensure_dir() -> Path:
    REPLAYS_DIR.mkdir(parents=True, exist_ok=True)
    return REPLAYS_DIR


def save_replay(replay_data: dict) -> str:
    """Persist replay dict to disk. Returns the replay_id."""
    replay_id = str(uuid.uuid4())
    path = _ensure_dir() / f"{replay_id}.json"
    with open(path, "w") as f:
        json.dump(replay_data, f)
    return replay_id


def load_replay(replay_id: str) -> Optional[dict]:
    """Load replay by id. Returns None if not found."""
    # Basic sanitisation: strip path separators
    safe_id = Path(replay_id).name
    path = REPLAYS_DIR / f"{safe_id}.json"
    if not path.exists():
        return None
    with open(path) as f:
        return json.load(f)


def list_replays() -> list[str]:
    """Return all replay IDs on disk."""
    if not REPLAYS_DIR.exists():
        return []
    return [p.stem for p in sorted(REPLAYS_DIR.glob("*.json"))]
