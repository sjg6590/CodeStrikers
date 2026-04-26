# Soccer Simulation Server

Deterministic headless soccer simulation with replay export and **Screeps-style AI**: write code to control your players each tick.

## Start the server (for the game client)

From this folder, run:

```bash
python main.py
```

The server listens on **http://localhost:8000**. The Godot game (Team Builder) uses this URL by default. If the game shows "Server not running", start the server with the command above.

- **Optional:** `python main.py --host 0.0.0.0` — allow connections from other machines (e.g. game on another device).
- **Optional:** `python main.py --port 9000` — use a different port (then set the game’s server URL to `http://localhost:9000` if needed).

## Packaging for itch.io (server starts with the game)

So that players don’t have to start the server manually, you can bundle the server as an executable and ship it next to the game. The game will start the server when it launches and stop it when it closes.

1. **Build the server executable** (from this folder, with a venv that has dependencies installed):

   ```bash
   pip install -r requirements.txt
   pip install pyinstaller
   pyinstaller CodeStrikersServer.spec
   ```
   Use the same environment where `uvicorn` and `fastapi` are installed so PyInstaller can bundle them.

   - **Windows:** use `dist/CodeStrikersServer.exe`
   - **macOS / Linux:** use `dist/CodeStrikersServer` (no extension)

2. **Export the Godot game** (SoccerGame project) for your target platform.

3. **Upload to itch.io:** Put the **game executable** and the **server executable** in the **same folder** in your zip:
   - e.g. `CodeStrikers.exe` + `CodeStrikersServer.exe` (Windows)
   - or `CodeStrikers.app` and `CodeStrikersServer` (macOS)

   The game looks for `CodeStrikersServer` (or `CodeStrikersServer.exe` on Windows) next to its own executable and starts it automatically. When the player closes the game, the server is stopped.

## Structure

- **engine/** – Core simulation: Vec2, Ball, Player, collision, match loop
- **ai/** – Bot API (GameState, Action), loader, sandbox, runner
- **bots/** – Example bot scripts (chase ball, stand still)
- **api/** – Server/HTTP API (future)

## Run a match

```bash
cd SoccerGameServer && python run_match.py
```

- Default: team A uses `bots/chase_ball.py`, team B uses `bots/stand_still.py`; output `replay.json`.
- `python run_match.py --team-a bots/chase_ball.py --team-b bots/chase_ball.py` – both teams chase.
- `python run_match.py --no-bots` – hardcoded test movement (no AI).

## Build your own AI (Screeps-style)

Each bot is a Python file that defines:

```python
def decide(state: GameState) -> Action:
    ...
```

You get a read-only **GameState** each tick: `state.me`, `state.teammates`, `state.opponents`, `state.ball`, `state.pitch`, `state.tick`. Return an **Action** with:

- **move**: `Vec2` – desired acceleration (velocity is clamped to your player’s max speed).
- **kick_target**: `Vec2 | None` – world position to kick the ball toward when you’re in range.

Example (chase ball and kick toward goal):

```python
from ai.api import Action, GameState, Vec2

def decide(state: GameState) -> Action:
    me, ball, pitch = state.me, state.ball, state.pitch
    to_ball = ball.position - me.position
    if to_ball.length_sq() < 0.01:
        return Action(move=Vec2(0, 0))
    move = to_ball.normalized() * 3.0
    goal = Vec2(pitch.max_x - 5, 0) if me.position.x < 0 else Vec2(pitch.min_x + 5, 0)
    kick = goal if to_ball.length_sq() < 4 else None
    return Action(move=move, kick_target=kick)
```

Save as e.g. `bots/my_bot.py` and run:

```bash
python run_match.py --team-a bots/my_bot.py --team-b bots/chase_ball.py
```

- **Time limit**: each bot gets a small CPU budget per tick (e.g. 0.05 s); on timeout or exception it returns no move / no kick.
- **Loading from code**: use `ai.loader.get_decide_from_code(source_string)` to run code from an in-app editor (e.g. for a future web UI).

## Design

- **Deterministic**: Fixed timestep, same config + bot code → same replay.
- **Vec2**: 2D vector math for positions and velocities.
- **Ball**: Friction, wall bounce, collision with players; optional per-player kick direction.
- **Player**: Position, velocity, stats; movement via acceleration from bots.
- **Replay**: Per-tick snapshot of ball and all players as JSON.
