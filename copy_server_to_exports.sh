#!/usr/bin/env bash
# Copy the built server executable(s) into the Godot export folders so butler
# will upload game + server together. Run this after:
#   1. Building the server:  cd SoccerGameServer && pyinstaller CodeStrikersServer.spec
#   2. Exporting the game from Godot (macOS and/or Windows)
# Then run butler push for each platform as usual.

set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
SERVER_DIST="$ROOT/SoccerGameServer/dist"
MACOS_EXPORT="$ROOT/SoccerGame/exports/desktop/macos"
WINDOWS_EXPORT="$ROOT/SoccerGame/exports/desktop/windows"

if [[ -f "$SERVER_DIST/CodeStrikersServer" ]]; then
  cp "$SERVER_DIST/CodeStrikersServer" "$MACOS_EXPORT/"
  echo "Copied CodeStrikersServer -> $MACOS_EXPORT/"
else
  echo "Skip macOS: $SERVER_DIST/CodeStrikersServer not found (build with pyinstaller on macOS)"
fi

if [[ -f "$SERVER_DIST/CodeStrikersServer.exe" ]]; then
  cp "$SERVER_DIST/CodeStrikersServer.exe" "$WINDOWS_EXPORT/"
  echo "Copied CodeStrikersServer.exe -> $WINDOWS_EXPORT/"
else
  echo "Skip Windows: $SERVER_DIST/CodeStrikersServer.exe not found (build with pyinstaller on Windows)"
fi

echo "Done. Run butler push for each platform when ready."
