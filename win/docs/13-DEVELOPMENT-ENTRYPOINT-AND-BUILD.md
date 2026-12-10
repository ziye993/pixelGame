# Sole Development Entry Point and Build Requirements

## Runtime Requirements

Developers must start the game only through `win/PixelGameDevTools.exe`: click "Open Server" first, then click "Open Client." The tool fixes the following configuration, which must not be changed or replaced with command-line startup during routine development:

- Address: `127.0.0.1:17660`
- World ID: `map_20260731_121503`
- Source map: `win/assets/maps/map_20260731_121503.png`
- Temporary session: `win/run/server-session`
- Client: `win/client/build/pixelgame-client-current-player.exe`

"Open Spherical Map Client" opens the spherical moon test scene (`win/client/moon/moon_dev.tscn`, design doc 36). It runs from source with the bundled Godot. It is client-only: it needs no server, connects to nothing, and is independent of "Open Server" and "Open Client". It needs baked moon data; run `win/tools/moon_bake/bake.py` first. A separate spherical map server does not exist yet; it is planned for P3 of design doc 36.

"Open Flat World Server" and "Open Flat World Client" run the 10 km flat world (doc 37) beside the normal game. The server button runs `PixelGameServer.exe --flat-world`: port 17661, world `world_flat10k`, session `run/server-session-flat`, baked data from `client/worlds/flat10k`. The client button opens the normal game client from source against that port (`PIXELGAME_DEV_PORT=17661`, `PIXELGAME_WORLD=world_flat10k`); quick play spawns at the map centre (5000, 5000) beside one of every resource type. In that client, F7 (or L) toggles a development-only free-fly camera for looking over the map (doc 37 §6). "Open Server" / "Open Client" are unchanged and still use port 17660 and the fixed map. Note: the existing "Restart" button stops every `dev-server.exe`, including the flat one. Bake the world first with `win/tools/flat_world_bake/bake.py` (about 2 minutes).

`PixelGameServer.exe`, `PixelGameClient.exe`, and `PixelGameLauncher.exe` are internal compatibility wrappers, not development entry points. A Godot client started directly is refused entry to prevent it from connecting to a service without the fixed map.

## Build Order

The development client sends a `quickPlay` handshake. It automatically skips the lobby; the server places the player at the center of the map in the Alive state, removes the spawn countdown, and assigns the non-Guardian engineer role. The first connection automatically starts the construction phase. If an event is already running, it joins that event. The role panel does not open automatically; press F to open it. This behavior applies only to development clients started through DevTools.

Run from the repository root:

```powershell
cargo build --manifest-path win/server/Cargo.toml --release
& win/tools/godot/editor/Godot_v4.7.2-stable_win64_console.exe --headless --path win/client --export-release "Windows Desktop" "build/pixelgame-client-current-player.exe"
Copy-Item win/server/target/release/pixelgame-dev-tools.exe win/PixelGameDevTools.exe -Force
Copy-Item win/server/target/release/pixelgame-server.exe win/PixelGameServer.exe -Force
Copy-Item win/server/target/release/pixelgame-launcher.exe win/PixelGameLauncher.exe -Force
```

After building, run the headless check:

```powershell
& win/tools/godot/editor/Godot_v4.7.2-stable_win64_console.exe --headless --path win/client --script res://tests/check_modules.gd
```

If `dev-server.exe` is running, stop or restart it through the development tool before copying a build artifact with the same name. Do not start the service from different working directories, and do not use `map_test`.

### When export templates are not installed

`--export-release` needs Godot's Windows export templates in `%APPDATA%\Godot\export_templates\4.7.2.stable`. Do not pair an `--export-pack` `.pck` with the bundled editor binary as a stand-in runtime: tested on 2026-12-02, it intermittently reads corrupted `.import` remaps and drops models such as the structures, supply crate, and character skins.

Without templates, leave `win/client/build` empty. DevTools then runs the client straight from `win/client` with `tools/godot/editor/Godot_v4.7.2-stable_win64.exe --path client` and the same development environment, so it always uses the current code and assets. `tools/run-client-from-source.bat` does the same by hand.
