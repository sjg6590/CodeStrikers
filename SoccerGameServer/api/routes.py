"""
API routes: match runner and replay fetcher.
"""

from __future__ import annotations

from typing import List, Optional

from fastapi import APIRouter, BackgroundTasks, HTTPException
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from services.match_service import run_match
from services.replay_service import save_replay, load_replay, list_replays

router = APIRouter()


# ------------------------------------------------------------------
# Request / response models
# ------------------------------------------------------------------

class PlayerConfig(BaseModel):
    id: str = ""
    speed: float = 6.0
    kick_strength: float = 14.0
    position: Optional[str] = None
    ai_source: Optional[str] = None  # Python source for bot decide()


class MatchRequest(BaseModel):
    team_a: List[PlayerConfig] = Field(default_factory=list)
    team_b: List[PlayerConfig] = Field(default_factory=list)
    duration_seconds: float = Field(default=90.0, ge=1.0, le=600.0)

    def model_post_init(self, __context) -> None:
        # Fill teams to 11 if fewer players provided
        while len(self.team_a) < 11:
            self.team_a.append(PlayerConfig())
        while len(self.team_b) < 11:
            self.team_b.append(PlayerConfig())


class MatchResponse(BaseModel):
    replay_id: str
    replay_url: str
    final_score: dict
    goal_events: list


# ------------------------------------------------------------------
# Routes
# ------------------------------------------------------------------

@router.post("/match/run", response_model=MatchResponse, summary="Run a match and get replay")
def post_match_run(req: MatchRequest) -> MatchResponse:
    """
    Simulate a full match between two teams and return a replay URL.
    Each team needs up to 11 player configs; missing players are filled with defaults.
    """
    team_a = [p.model_dump() for p in req.team_a]
    team_b = [p.model_dump() for p in req.team_b]

    try:
        replay = run_match(
            team_a=team_a,
            team_b=team_b,
            duration_seconds=req.duration_seconds,
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Match simulation failed: {e}")

    replay_id = save_replay(replay)

    return MatchResponse(
        replay_id=replay_id,
        replay_url=f"/replays/{replay_id}",
        final_score=replay["metadata"]["final_score"],
        goal_events=replay["goal_events"],
    )


@router.get("/replays/{replay_id}", summary="Fetch a replay by ID")
def get_replay(replay_id: str):
    """Return the full JSON replay for a given replay_id."""
    data = load_replay(replay_id)
    if data is None:
        raise HTTPException(status_code=404, detail=f"Replay '{replay_id}' not found.")
    return JSONResponse(content=data)


@router.get("/replays", summary="List all replay IDs")
def get_replays_list():
    """Return a list of all available replay IDs."""
    return {"replays": list_replays()}


@router.get("/health", summary="Health check")
def health():
    return {"status": "ok"}


# ------------------------------------------------------------------
# Bot validator
# ------------------------------------------------------------------

class BotValidateRequest(BaseModel):
    source: str


@router.post("/bot/validate", summary="Validate bot source code")
def post_bot_validate(req: BotValidateRequest):
    """
    Try to compile and load the bot. Returns ok=true or error message.
    Does NOT execute the bot, only checks syntax + presence of decide().
    """
    from ai.loader import get_decide_from_code
    try:
        get_decide_from_code(req.source, name="validate")
        return {"ok": True}
    except SyntaxError as e:
        return {"ok": False, "error": f"SyntaxError line {e.lineno}: {e.msg}"}
    except Exception as e:
        return {"ok": False, "error": str(e)}
