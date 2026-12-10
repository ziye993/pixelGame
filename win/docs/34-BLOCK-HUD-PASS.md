# Block-style HUD pass

2026-12-01 · Windows development client

## Changes

- **Shared brick UI kit** (`client/ui/block_ui.gd`): plastic-brick panels with studs, key caps, glossy meters, pixel glyphs and outlined text. Every HUD piece below draws with it.
- **Player dock** (`player_hud.gd`): voxel portrait card with name, role, segmented health and satiety; armour bricks; centred 8-slot hotbar; Build / Backpack / Shop key tiles; frame-rate chip.
- **Profession card**: lists today's four roles with the current one lit. Sits below the minimap.
- **Event panel** (`activity_status.gd`): title, phase tag, objective rows (defences built, lander %, core energy) and a countdown from the server's `elapsedMs` and the phase ends in `server/src/activity.rs`. Short windows (<480 px) hide the secondary rows.
- **Squad panel** (`squad_panel.gd`, new): non-guardian participants from `playerMaxHp`. Health shows only for players in view.
- **Minimap**: brick frame, grid, build zone, ship, heading cone. Now shown to every player and scaled with the HUD. Monster dots and camera dragging remain guardian-only.
- **Compass, objective tag, action hint, notices, combat-condition rows**: restyled. Condition rows are now two lines, so long English text no longer overlaps.
- **Text**: English armour captions fixed ("Empty", "Lv N"). The spawn-protection countdown no longer throws a formatting error.

## Pre-existing breakages fixed so the client runs

- `ui/player_hud.gd`: a static function read a non-static variable, a parse error in Godot 4.7.2. `main.gd` therefore never loaded.
- `presentation/temporary_view.gd`: stale `MarketPlazaScript.NAMES` (now `NAME_KEYS`) and an untyped `action_key`.
- `project.godot`: Blender import disabled. Nothing loads `.blend` files, and headless import aborted without a Blender path.

## Tooling

- `tools/run-client-checks.bat` / `.ps1`: imports the project, then runs every `tests/check_*.gd` with a 120 s timeout. Writes `run/client-checks.log` and `run/client-checks-summary.txt`.
- `tests/run_check.gd`: launcher that loads each check after autoloads exist. Checks referencing `Locale` cannot compile under plain `--script` (godotengine/godot#111488). The check path is passed in `PIXELGAME_CHECK`.
- `tools/run-client-from-source.bat`: runs the client from source with the DevTools connection environment.
- `tools/build-server.bat`: installs Rust (GNU toolchain) if missing and builds `server/target/release`.

## Verification

- All 56 client checks run on Godot 4.7.2 (Windows).
  - Pass: every HUD-related check, including `check_hud_readability`, `check_activity_hud`, `check_player_vitals_ammo`, `check_combat_conditions` and `check_hurt_armor_feedback`.
  - Still failing, all outside the HUD files changed here and all failing or not compiling before this pass: `check_key_bindings`, `check_menu_safe_layout`, `check_shop_panel`, `check_loot_transfer_feedback`, `check_activity_controls`.
- Live game checked at 2560×1440 through DevTools' server and the source launcher.

## Known issues found, not fixed here

- English text elsewhere has machine-translation errors, e.g. pause menu title "Меню", "settings.ss", "Exit Polling", weapon switch "zapping".
- `tests/check_zz_diag_notices.gd` is a temporary diagnostic and can be deleted.
