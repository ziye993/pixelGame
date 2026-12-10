# 37 Flat World: 10 km × 10 km baked map

Status: playable in development (Dev Tools: "Open Flat World Server", then "Open Flat World Client").

## 1. What it is

`world_flat10k` is a conventional (not spherical) map, 10,000 × 10,000 tiles (1 tile = 1 m), generated offline:

- **Land:** an irregular main continent and three islands (about 35% of the map), traced from a hand sketch (`flat_world_bake/sketch.py`) and roughened with noise. The sea surrounds everything, so the outer edge cannot be reached. Sandy beaches line the coasts.
- **Rolling ground:** the walkable land itself rolls, like real terrain or PUBG maps: broad swells, rolling hills, small bumps, the rounded outcrops and foothills that climb towards the mountains (up to ~70 m). About 96% of walkable land is sloped (the bake fails above 10% flat); the 99.5th percentile slope is about 0.41 (22°). It falls to 0 at the sea, rivers, bridge ends, the activity arena and the summit foot, and is graded gentler under cities.
- **Relief:** highlands and mountain ranges from the sketch's contour areas (ridged noise, up to ~190 m above the ground). About 1100 rounded rock outcrops sit on the walkable ground instead: each keeps its summit height and falls away in a skirt shallow enough to walk (no wall cliff, no terraces).
- **Rivers:** three, each from a highland source to the sea, through gorges where they cross relief.
- **Bridges:** 7 river bridges (wooden decks) and 3 sea bridges (104 m, 430 m, 507 m; concrete with neon rails) linking the islands to the continent.
- **Cities:** 13 settlements, about 1000 buildings, joined by a smoothed road network (section 8).
- **Summit city:** Skyreach, on a round mountain 1.45 km south of the spawn, reached through a tunnel and a round lift (section 9).
- **Spawn:** (5000, 5000), inside the Neon Gate outpost ring, with two shops. One cluster (2×3 tiles) of **every resource type** (brick, grass, tree, iron, crate) lies 12–15 m from the spawn. About 12,000 further resource tiles are scattered across open land and in city caches. 99.79% of walkable ground is reachable from the spawn.

## 2. Gameplay model (walkable rolling ground, impassable relief)

The walkable ground has a height, baked in `ground.bin`. Gameplay stays 2D on the tile grid; the height is client presentation and client-side hit geometry (Client-Trusted Architecture, no server change):

- `ClientConfig.ground_at(x, y)` / `tile_to_world()` return the ground height while a baked world's terrain is in the tree (`flat_world_terrain.gd` installs it), and 0 on classic maps.
- Players, remote actors, resources, drops, debris and contact shadows stand on it; an actor's `elevation` (jump, climb) is relative to it.
- `local_combat.gd` hits the ground along the shot (sampled every 2 m), and obstacle and actor boxes stand on it. Shot heights on the wire (`flight`, projectile `elevation`) are world heights.
- Mouse picking, the sight ray and the cameras use `ClientConfig.ray_ground()`; the follow camera pulls in before dipping into a slope.
- The activity arena (bots, monsters, building, shops) is kept at 0, so the server's autonomous simulation is unaffected.

The terrain codes keep their existing meanings:

| code | meaning | flat-world use |
|---|---|---|
| 0 | ground | rolling land, valleys, bridge decks |
| 1 | wall | highlands, mountains and buildings (impassable). Walkable outcrops stay code 0 |
| 2 | water | rivers and the ocean (impassable) |
| 3–7 | resources | brick, grass, tree, iron, crate |

Players cannot climb mountains, ridge crests or the hillside-city plateaus: the client reports that relief top as 12 m above the ground (`FLAT_RELIEF_HEIGHT`), not the 1.6 m of a classic wall. Bullets stop against mountainsides. Rounded hills below about 36 m, including the rock outcrops, are ordinary ground height with a shallow skirt, so players walk up them. The summit stays the same.

## 3. Data (offline bake)

`win/tools/flat_world_bake/bake.py` (with `sketch.py` and `cities.py`):
- runs in about 40 seconds with numpy (`D:/APP/blender/5.2/python/bin/python.exe -I win/tools/flat_world_bake/bake.py` works);
- `--check` re-bakes and verifies byte-identical output;
- `overview.py` draws a top-down overview of the baked map to `run/flat-world-review/overview.png`.

It writes to `win/client/worlds/flat10k/` (that folder has a `.gdignore`, so Godot does not import the 10k PNG):

- **`tiles.png`:** 10000² 8-bit grayscale; the pixel value is the terrain code. 0.6 MB. The server and client both read it.
- **`heights.bin`:** 2501² int16 decimetres on a 4 m grid: the drawn surface (ground plus relief), plus river and sea depth. Presentation only.
- **`ground.bin`:** 2501² int16 centimetres on the same grid: the walkable ground height. Client only (presentation and client-side hits). City buildings, props and viaducts in `cities.json` are baked standing on it (a building at its lowest footprint corner).
- **`decor.bin`:** pines, broadleaf trees and rocks on relief. Presentation only.
- **`surface.png`:** 5000² 8-bit, one ground finish per 2 m block (natural, pavement, plaza, park, dirt, field, sand, rocky). Presentation only.
- **`roads.png`:** 5000² 8-bit road coverage (antialiased). Presentation only.
- **`cities.json`:** cities, buildings, street props, viaduct decks, the lift zones, the lift and the tunnel. Presentation only.
- **`manifest.json`:**
  - id, size, spawn, arena and shops;
  - bridges (`sea: true` on sea bridges), and the spawn resource kit;
  - a city summary, the lift, building and outcrop counts;
  - SHA-256 of each file and the `world_hash`;
  - the bake's validation results.

The bake validates its output and refuses to write a map that fails:
- the border must be water, every river must hold water at its midpoint and have a bridge, and every bridge end must be reachable;
- reachable ground must be at least 95%;
- the arena must be clear;
- at most 10% of walkable land may be flat (gradient below 0.02), and the 99.5th percentile slope must stay under 0.45;
- every resource type must be within 25 m of the spawn;
- the lift chamber must be reachable from the spawn, the summit must be a separate region, and both lift landings must be ground.

## 4. Server (Client-Trusted Architecture review)

A new op, `SliceOp::LoadWorld { id, dir, hash }`, loads `BakedWorld` (`server/src/baked_world.rs`). Only the directory and hash enter the replay log and `slice.json`. The 100 MB tile grid is reloaded from the baked files, never copied, and a hash mismatch refuses the load.

No new per-tick server work was added. The changes avoid work that would scale with the 10^8 tiles:

- **Sight:** relief is a static wall grid inside `Interest` (`set_static_walls`). `publish()` skips its all-tiles loop on baked worlds and rebuilds only the dynamic blockers: shops and resource cells.
- **Bounded randomness:** these stay in the 300 m arena around the spawn (`play_region`), not the whole map:
  - Bots (`pick_bot_tile`);
  - resource-regen bombs;
  - the activity (`PlanetDefenseActivity::place_ship_in`; monster pads offset by the arena origin).
- **No-fog dev view:** on baked worlds, resources and bombs are sent within 90 tiles of the viewer, not map-wide. Map-wide would be 13k cells, about 570 KB per update.
- **Map line:** carries `tiles: ""` and a `world: {id, hash, spawn, arena}` object. The client loads its own copy (Client-Trusted: the client already holds the data; nothing is streamed).

Measured with 8 attacking clients plus 3 bots:
- tick p50 6.7 µs, p99 0.14 ms, max 0.29 ms;
- loop p99 8.9 ms against the 16.7 ms budget;
- no late ticks;
- about 160 KB/s per client, close to the classic map.

## 5. Client

- **`connection/baked_world.gd`:** `BakedWorldTiles`. It reads the manifest and `tiles.png` and checks the hash against the server's. It answers `unicode_at()` / `length()` exactly like the classic tile String, so collision, combat, spawn preview and build placement work unchanged. Their `terrain` parameters are now untyped.
- **`presentation/flat_world_terrain.gd`:** the renderer.
  - Terrain is streamed in 128 m chunks around the camera focus, at three detail levels: 2 m, 8 m and 32 m vertices, with skirts so the joins between levels don't crack.
  - Beyond the chunks, one coarse 128 m whole-map mesh draws the horizon. `flat_world_far.gdshader` cuts a hole where chunks draw.
  - A water plane sits at −0.6 m.
  - River bridges are plank decks with rails and stone piers; sea bridges are concrete with tall piers and neon rails.
  - Decor is drawn with MultiMeshes in 512 m blocks, visible to 760 m.
  - A vertex touching any walkable tile is drawn at the ground height (or at its lift zone's height), so relief never covers ground a player can stand on. A wall vertex with no relief height (a building or parked car) stays on the ground too; relief is drawn at least 1 m above the ground beside it.
  - Every terrain level uses `flat_world_far.gdshader`, which paints the ground finish from `surface.png`, roads with glowing edges from `roads.png`, and varies open turf with world-space noise.
- **`presentation/flat_world_ground_decor.gd`:** grass tufts, flowers (some glowing), pebbles and crop rows on open ground, built per nearest 2 m-detail chunk, visible to 190 m.
- **`presentation/flat_world_city.gd`:** buildings and props merged into one mesh per 256 m cell, built nearest-first a few cells per frame; viaduct decks; the tunnel and the round lift. `flat_world_city.gdshader` draws procedural lit windows.
- **`presentation/flat_world_lift.gd`:** the lift ride (section 9).

## 6. Development fly camera (testing only, not part of the game)

In a flat-world client opened from Dev Tools, **F7** (or **L**, for keyboards whose function row needs Fn) toggles a free-fly camera (`presentation/dev_fly_camera.gd`) for looking over the map.

- **Controls:**
  - WASD flies in the direction the camera looks.
  - Space / C (or Ctrl) go up / down.
  - Shift is 4× faster.
  - The mouse looks around, and the wheel steps the base speed (5–320 m/s).
  - With no key held, the camera hovers in place.
- **Character and server:** the character stays where it stood and takes no input. Nothing is sent to the server, and F7 / L returns to the character.
- **Rendering while flying:** fog is thinned, and terrain streams around the camera.
- **Resources:** the server only reveals resources near the character, so far away you see terrain, rivers, bridges and trees but not resource blocks.
- **Scope:** the camera is created only when the map is a baked world and `PIXELGAME_CANONICAL_DEV_LAUNCH=1`. Normal play never has it.

The coarse terrain (32 m chunks and the horizon mesh) paints water from a mask: the high byte of the baked int16 heights. Rivers narrower than the mesh spacing therefore still draw as continuous lines.

## 7. Tests and review

- **Server:** `slice::tests::baked_flat_world_loads_publishes_and_replays`. It covers:
  - the hash check;
  - every resource type near the spawn;
  - the ocean border;
  - a map line with no tiles;
  - the arena region;
  - no full-map walk in `publish()`;
  - static sight walls;
  - snapshot size;
  - recover and replay equality.
- **Client:** `tests/check_flat_world.gd`. It covers:
  - the file hashes;
  - the grid codes;
  - the spawn kit;
  - local collision (never walking onto water or relief);
  - all bridges walkable end to end;
  - the arena drawn at y = 0, other walkable vertices drawn at the ground height that `ClientConfig` serves, at least 85% of sampled walkable ground sloped, the summit drawn at its lift height, and the cities built.
- **Visual review:** `tests/render_flat_world_review.gd -- follow|topdown|first|aerial|fly [tag]` (`fly` also checks that the camera flies and hovers while the character holds still), launched via `run_check.gd`. Output goes to `run/flat-world-review/`. Environment: `PIXELGAME_REVIEW_TILE`, `PIXELGAME_REVIEW_YAW`, `PIXELGAME_REVIEW_DIST` (aerial distance), `PIXELGAME_REVIEW_LIFT=auto|metres` (view as on the summit), `PIXELGAME_REVIEW_RIDE=0..1` (ride the lift; `1` rides up and down and fails if either landing is wrong).

## 8. Cities

All city work is presentation plus static tiles: solid building footprints, parked cars and viaduct pillars are baked as wall (code 1), so collision, sight and shots need no new code. Hillside cities are visual only, on flattened plateaus inside relief, with a viaduct down to the lowland.

| City | Style | Buildings |
|---|---|---|
| Neon Core | neon towers, glass, hologram plaza, elevated avenue | ~250 |
| Lantern Quay | riverside blocks, promenade | ~200 |
| Saltwind Harbor | warehouses, containers, cranes, lighthouse | ~155 |
| Ironworks | factories, tank farms | ~115 |
| Old Ferrow | old-town houses and shops, farmland | ~110 |
| Ashfall Ruins | ruins | ~60 |
| Neon Gate | outpost ring round the spawn arena | 36 |
| Skyreach | summit city (section 9) | 34 |
| Red Lantern Terraces, Starwatch | hillside | 34, 12 |
| Millbrook, Reedhollow, Pinecross | villages with fields | 12–18 |

Roads are routed by A* over an 8 m grid (bridges as links), then simplified and smoothed.

## 9. Summit city and the round lift

The summit is a walkable disc (radius 110 m) of code 0, enclosed by a 4 m wall ring and the mountain, so it is its own region: nobody walks up. The client draws it 120 m up through a lift zone (`cities.json` `lifts`).

A tunnel (8 m wide, roofed) leads from a portal at the mountain foot to a round chamber with the lift cabin. Stepping onto the cabin (within 2.2 m) starts a 7 s ride; at the top, stepping onto the gangway end rides back down.

- **During the ride:** movement input is held. The whole terrain node is lowered (`set_view_lift`) while the cabin rises, so the player, who always stands at y = 0, appears to go up. The player is carried across to the summit landing (or back to the tunnel).
- **On the summit:** the world stays lowered by 120 m while the local player is inside the summit disc.
- **Client-Trusted:** the client moves the player and keeps sending `clientPose` as usual; the server stores the pose as it does for any movement. There is no server change and no new message. The summit wall ring blocks sight, so valley and summit players do not see each other floating.
- The tunnel roof is drawn only for a camera below it, so a follow camera above the mountain still sees the player inside.
