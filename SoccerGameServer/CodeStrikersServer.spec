# PyInstaller spec: build a single executable for the SoccerGameServer.
# Run: pyinstaller CodeStrikersServer.spec
# Output: dist/CodeStrikersServer (or CodeStrikersServer.exe on Windows)
# Ship this next to the Godot game executable for itch.io so the game can auto-start it.

# -*- mode: python ; coding: utf-8 -*-

block_cipher = None

a = Analysis(
    ['main.py'],
    pathex=[],
    binaries=[],
    datas=[],
    hiddenimports=[
        # Project
        'api', 'api.server', 'api.routes',
        'engine', 'engine.vec2', 'engine.ball', 'engine.player', 'engine.collision', 'engine.match',
        'ai', 'ai.api', 'ai.loader', 'ai.runner', 'ai.sandbox',
        'services', 'services.match_service', 'services.replay_service',
        # Uvicorn (must include top-level 'uvicorn' and submodules used at runtime)
        'uvicorn',
        'uvicorn.run',
        'uvicorn.logging',
        'uvicorn.loops',
        'uvicorn.loops.auto',
        'uvicorn.loops.asyncio',
        'uvicorn.protocols',
        'uvicorn.protocols.http',
        'uvicorn.protocols.http.auto',
        'uvicorn.protocols.http.h11_impl',
        'uvicorn.protocols.websockets',
        'uvicorn.protocols.websockets.auto',
        'uvicorn.lifespan',
        'uvicorn.lifespan.on',
        'uvicorn.lifespan.off',
        # Starlette (used by uvicorn/FastAPI)
        'starlette',
        'starlette.routing',
        'starlette.responses',
        'starlette.requests',
        'starlette.applications',
        'starlette.middleware',
        'starlette.middleware.base',
        'starlette.middleware.cors',
        'starlette.exceptions',
        'starlette.staticfiles',
        # FastAPI
        'fastapi',
        'fastapi.applications',
        'fastapi.routing',
        'fastapi.responses',
        # HTTP/ASGI
        'httptools',
        'httptools.parser',
        'h11',
        'anyio',
        'anyio._backends',
        'anyio._backends._asyncio',
        'sniffio',
    ],
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=[],
    win_no_prefer_redirects=False,
    win_private_assemblies=False,
    cipher=block_cipher,
    noarchive=False,
)

pyz = PYZ(a.pure, a.zipped_data, cipher=block_cipher)

exe = EXE(
    pyz,
    a.scripts,
    a.binaries,
    a.zipfiles,
    a.datas,
    [],
    name='CodeStrikersServer',
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=True,
    upx_exclude=[],
    runtime_tmpdir=None,
    console=True,   # Show console so server logs are visible (optional: set False for no window)
)
