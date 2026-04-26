# itch.io + butler workflow (game + bundled server)

So the game and server are both in the same folder when you push, the server must be copied into each export folder **before** you run `butler push`.

## 1. Update code and build the server

- Edit game (Godot) and/or server (Python) as needed.
- Build the server for each platform you ship:
  - **On macOS:**  
    `cd SoccerGameServer && pip install pyinstaller && pyinstaller CodeStrikersServer.spec`  
    → use `dist/CodeStrikersServer` for the Mac export.
  - **On Windows:**  
    Same commands in `SoccerGameServer`  
    → use `dist/CodeStrikersServer.exe` for the Windows export.  
  (If you only have one OS, build there and push that channel; build the other on a different machine or CI later.)

## 2. Export the game from Godot

- **Project → Export →** choose **macOS** → Export → e.g. `SoccerGame/exports/desktop/macos/...`
- **Project → Export →** choose **Windows Desktop** → Export → e.g. `SoccerGame/exports/desktop/windows/...`

## 3. Copy the server into the export folders

From the **CodeStrikers** repo root, run:

```bash
./copy_server_to_exports.sh
```

This copies:

- `SoccerGameServer/dist/CodeStrikersServer` → `SoccerGame/exports/desktop/macos/`
- `SoccerGameServer/dist/CodeStrikersServer.exe` → `SoccerGame/exports/desktop/windows/`

(Only copies files that exist, so you can run it after building only one platform.)

So when you butler push, each export folder already contains both the game and the server.

## 4. Push with butler

Push the **folder** that contains the game (and now the server) for each platform, e.g.:

```bash
butler push SoccerGame/exports/desktop/macos  your-itch-user/code-strikers:macos
butler push SoccerGame/exports/desktop/windows your-itch-user/code-strikers:windows
```

Replace `your-itch-user/code-strikers` with your itch game project.

**macOS and .dmg:** If Godot exports a single `.dmg` file, the game runs from inside the dmg when the user opens it. The server must be **inside** the dmg next to the `.app` for the game to find it. So either: (a) export macOS as a **folder** (if your preset has that option) so you get `CodeStrikers.app` in a folder, copy the server into that folder, then push the folder with butler; or (b) after exporting the .dmg, mount it, copy `CodeStrikersServer` into the mounted volume next to the .app, then unmount and push the updated dmg.

## Summary

1. Build server (pyinstaller) for macOS and/or Windows.  
2. Export game from Godot for macOS and/or Windows.  
3. Run `./copy_server_to_exports.sh`.  
4. Run `butler push …` for each platform.

Then itch.io has the server next to the game for each channel, and the game can start it automatically.
