# PixelGame Windows

> **Core principle: Client-Trusted Architecture.** The client does as much game logic and computation as it reasonably can, and the server stays light so PixDog scales with player count. Do not add server-side processing or validation without weighing its load and checking whether the client can do the work. Every developer and AI agent must read `docs/CORE-PRINCIPLE-CLIENT-TRUSTED-ARCHITECTURE.md` before changing code.

This is the only active production project: a native Windows multiplayer world with a trusted Godot 4 client. The Rust server maintains and synchronizes shared world state. The former React/Phaser browser demo at the repository root is no longer part of the project.

## Directory Layout

- `client/`: Godot 4 client and export configuration.
- `server/`: Rust world server, launcher, and development tools.
- `assets/`: Color definitions and default maps required to start the server.
- `mold/`: Model assets for the Godot presentation layer.
- `shared/`: Versioned network and configuration contracts.
- `baseline/`: Records of the authoritative sources for confirmed gameplay rules.
- `docs/`: Architecture, milestone acceptance criteria, and release boundaries.
- `tests/`: Baseline contract checks.

## Local Development

The release and locally exported executables are located in this directory. Start `PixelGameServer.exe`, confirm that the local service is listening on `127.0.0.1:17660`, and then start `PixelGameClient.exe`. See `RUN-GAME.txt` for details.

During development, run the following from the server directory:

```powershell
cd win/server
cargo test
```

Run the baseline contract check from the repository root:

```powershell
py -3 win/tests/check_step00.py
```

## Documentation Entry Point

Read `docs/00-WORKSPACE-AND-AI-RULES.txt` and `docs/01-TARGET-ARCHITECTURE.txt` first. The numbered milestone documents record completed boundaries and acceptance evidence. They are migration history and must not be mixed with documentation from the removed browser demo.
