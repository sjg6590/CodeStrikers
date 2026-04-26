# Server stuck on "Starting server..."

## 0. Is the server actually running?

When the game shows "Starting server...", open **Activity Monitor** (or run `ps aux | grep CodeStrikers` in Terminal):

- **If CodeStrikersServer does not appear:** The game isn’t starting the server. Common causes:
  1. **macOS quarantine** (if you downloaded the game): the server binary may be blocked when the game tries to run it. In Terminal, go to the folder that contains `CodeStrikers.app` and `CodeStrikersServer`, then run:
     ```bash
     xattr -d com.apple.quarantine CodeStrikersServer
     ```
     (If you get “No such xattr”, the file isn’t quarantined; try the next step.)
  2. **Code signing**: macOS may block one app from running an unsigned binary. In the **same folder**, run:
     ```bash
     codesign -s - CodeStrikersServer
     ```
     This ad-hoc signs the server so macOS allows it to run when launched by the game.
  3. **Path/permissions**: Ensure `CodeStrikersServer` is in the **same folder as** `CodeStrikers.app` and is executable (`chmod +x CodeStrikersServer`).
- **If CodeStrikersServer appears:** The server is running but the game isn’t detecting it. The game now tries **HTTP first**, then after ~5 seconds a **TCP connection** to 127.0.0.1:8000. If both fail, check firewall: **System Settings → Network → Firewall** (or **Security & Privacy → Firewall**) and allow the game to accept incoming/outgoing connections if prompted.

## 1. Confirm the server runs on its own

In **Terminal**, go to the **same folder as your game** (the folder that contains `CodeStrikers.app` and `CodeStrikersServer`), then run:

```bash
cd /path/to/folder/with/app/and/server
./CodeStrikersServer
```

You should see uvicorn start (e.g. "Uvicorn running on http://127.0.0.1:8000"). If it crashes or prints an error, fix that first (e.g. Python/runtime issue, missing libs).

Press Ctrl+C to stop it.

## 2. What the game does now

The game starts the server executable directly (no shell). If the server still doesn’t appear in Activity Monitor, try the quarantine and codesign steps in section 0, then re-export and test again.

## 3. macOS: custom entitlements (if still stuck)

If the app still can't start the server or connect to it, add a **custom entitlements file** so the game is allowed to open network connections and run the helper:

1. The project already includes `export/macOS.entitlements` with network client and unsigned-executable-memory allowed.

2. In Godot: **Project → Export → macOS** → open the **Options** for the macOS preset → under **Code Signing → Entitlements**, set **Custom File** to `res://export/macOS.entitlements`.

3. Export again and test.

`com.apple.security.network.client` allows the game to connect to localhost. The other key can help when the game runs an unsigned executable (the server).

## 4. Check the timeout

The game waits up to **20 seconds** for the server to respond. If the server starts slowly, you might see "Server took too long to start" instead of staying on "Starting server...". If you see that message, the server is either not starting or not binding to 127.0.0.1:8000—use step 1 to confirm it runs in Terminal.
