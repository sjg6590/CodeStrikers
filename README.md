# CodeStrikers

Prototype 2D code-driven soccer simulation built with:
- Godot (client/gameplay + replay viewer)
- Python/FastAPI (local match simulation server)

Live game page: https://honeybunzttv.itch.io/codestrikers

## What it does

CodeStrikers lets you:
- Build Team A and Team B lineups
- Configure per-player bot logic
- Send a match request to the local server
- Watch the generated replay in-game

## Repository layout

- `SoccerGame/` - Godot project (Team Builder, replay scenes, UI)
- `SoccerGameServer/` - Python simulation server and bot runtime
- `copy_server_to_exports.sh` - helper to place built server binary into export folders
- `BUTLER_WORKFLOW.md` - itch.io packaging/publish notes

## Quick start (local development)

1) Start the server:

```bash
cd SoccerGameServer
python main.py
```

Server URL defaults to `http://localhost:8000`.

2) Open and run the Godot client:
- Open `SoccerGame/` in Godot 4.x
- Run the project

3) In Team Builder:
- Fill both teams
- Press Start Match

## Player instructions (desktop builds)

### macOS

1. Unzip the release folder.
2. In the same folder as `CodeStrikers.app`, start `CodeStrikersServer` (double-click or run `./CodeStrikersServer` in Terminal).
3. Launch `CodeStrikers.app`.
4. Build teams and press Start Match.

If macOS blocks launch, use System Settings > Privacy & Security > Open Anyway.

### Windows

1. Unzip the release folder.
2. In the same folder as `CodeStrikers.exe`, start `CodeStrikersServer.exe`.
3. Launch `CodeStrikers.exe`.
4. Build teams and press Start Match.

If SmartScreen appears, click More info > Run anyway.

## Packaging and publishing

See `BUTLER_WORKFLOW.md` for the full process.

Typical steps:
1. Build server executable(s) with PyInstaller
2. Export game from Godot
3. Run `./copy_server_to_exports.sh`
4. Push with butler to itch channels

## Current status

This project currently targets desktop builds (macOS/Windows).  
Web deployment would require hosting the Python server remotely and using a web-exported client that connects to that hosted API.

## License

No license file has been added yet.  
If you want others to reuse code, add a license (for example MIT) in a `LICENSE` file.

