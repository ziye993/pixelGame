# 36. Spherical moon world: technical design and risk assessment

Status: **proposal, waiting for a user decision**. Nothing in the game has been changed yet.
Date: 2026-12-07.
Scope: replace PixDog's flat tile map with a permanent, fixed, spherical moon. The world must have a 10 km × 10 km (100 km²) playable surface and stylised low-poly terrain in the spirit of Thronefall. It must keep the existing block-style buildings, characters and monsters, and it must be baked once and then shipped as permanent assets.

Before any rewrite, this document records how the current architecture works, the alternatives, their cost and risk, a recommendation, and a phased plan with acceptance tests.

---

## 0. Summary

**Recommendation: Option D, a "true sphere with charted gameplay".**

- **Geometry.** The moon is a real sphere built as a cube-sphere. Its radius is **R ≈ 2,821 m**, which gives a total surface of exactly 100 km². You can walk all the way round it (about 17.7 km), and it has no map edges.
- **Collision and movement.** The client renders the terrain and uses it for real 3D collision, with radial gravity. Terrain, meshes, collision and site grids come from an **offline bake** and are never generated at runtime.
- **Server simulation.** The server never simulates on the sphere. Every place where the server already runs autonomous simulation (ship, monsters, turrets, Bots, shops) sits inside a **site chart**. A site chart is a small 2D tile grid, at most 500 × 500 tiles, laid onto an authored, flattened strategic site.
  - Inside a chart, the existing 2D integer simulation in `activity.rs` and `slice.rs` runs **unchanged**: milli-tiles, straight-line movement, wall slide, crowd avoidance, the ±20-tile leash, pads and ship placement.
  - Planarity error at that scale is at most 0.13% in distance, and it is absorbed into the baked plateau shape.
- **Open world.** Outside charts, the server only relays client-reported poses and sorts them into AOI buckets, as the client-trusted principle requires. It does no terrain work at all.

Why this option: the curved-horizon trick (Option C) needs almost all of the same asset, streaming and chunking work, yet still leaves a world with edges or a fake torus. D costs only a little more than C:

- frame maths
- a radial up-vector in the character controller and cameras
- chart-aware AOI

In return, D gives a real planet, and it leaves the monster and combat rules untouched. A full 3D or per-face server simulation (Options A and B) would mean re-implementing about 14,000 lines of rule-bearing Rust. That is high-risk, and it conflicts with "do not change monster, character, weapon or combat rules".

Rough effort for D, end to end: **about 8–12 engineer-weeks**, split into 5 phases. Each phase has its own acceptance gate. The first phase is a client-only spike, so the decision can be reversed cheaply.

---

## 1. What the current architecture assumes (findings)

| Area | Where | What it assumes today |
|---|---|---|
| World size | `server/src/map_import.rs:17` `ALLOWED_SIZES = [100, 300, 500, 1000]`; `slice.rs` `load_map` | Square maps of up to 1000 × 1000 tiles. 1 tile = 1 Godot metre (player `SPEED 2.5` tiles/s). |
| Terrain data | `slice.rs` `terrain: Vec<u8>` and `terrain_codes()` | One byte per tile: wall, water, brick, grass, tree, ore, crate. Flat, with no height. |
| Terrain to client | `client/main.gd:2669` `map_data["tiles"]`, `temporary_view.show_map` | **The whole map is sent as a string**, one character per tile. At 10 km that would be 100 MB, so this cannot carry over. |
| Client terrain | `presentation/arena_terrain.gd` | Built at runtime from tile codes in 16-tile chunks, as voxel blocks in MultiMeshes. Flat at y = 0. |
| Player movement and collision | `prediction/local_collision.gd`; server `slice.rs` `can_occupy` | 2D AABB-corner tests against tile codes and `cells`. Height exists only as `Fighter.elevation` / `climb` for climbing structures. Client-trusted. |
| Monster simulation | `activity.rs` `integrate_motion` (l.513), `avoid_crowd`, `separate_monsters` | 60 Hz integer milli-tiles. Straight line to the goal, wall slide on blocked tiles, spatial hash keyed on `(tile_x, tile_y)`. No pathfinding. |
| Ship, pads, leash | `activity.rs` `place_ship` (l.1257), `monster_pad` (l.1104), `lock_build_extent`, `in_build_area` | Ship lands on a random clear 3×3 tile. The Flying pad is at the map corner `(2,2)` and the Dog pad at `(2, ship_y+…)`, so both are **relative to the map's edges**. The build square is ±10…22 tiles. |
| Structures | `activity.rs` `ActivityStructure { x, y, z: u8 }` | A tile grid with 5 stacked levels, footprints and support collapse. Everything is axis-aligned to one global up. |
| AOI / replication | `interest.rs` `actor_grid: BTreeMap<(i32,i32),…>` | Sparse bucket grid in map tile space. |
| Vision / fog | `vision.rs` | 2D tile ray-march with a 120° cone and 30-tile range. Occluders come from tile names. |
| Cameras | `temporary_view.gd` `TOP_DOWN_HEIGHT 24`, `FOLLOW_CAMERA_OFFSET`, l.2405–2460 | World +Y is up everywhere. In top-down, screen-up = world +Z, so WASD is fixed to the world axes. |
| Building UI | `presentation/build_placement.gd`, `build_hologram.gdshader` | Snaps to the integer tile grid on a flat plane. |
| Map authoring | `map_import.rs` (PNG upload) and the second-edit tools | Flat PNG maps with a colour key per tile name. |

Two conclusions follow.

- **Everything is planar and integer-tiled, and much of it is tied to the map edges.** That covers pads, ship margins, Bot steering, shop placement and the map-border walls.
- **The server's map-bound work is all local.** The activity lives inside about ±50 tiles of the ship. A 10 km world is mostly travel and exploration space around a few hot spots. That is what makes charted gameplay workable.

---

## 2. Fixed numbers for the moon

Computed for a total surface of 100 km² (the script is in the session scratchpad; the formulas are standard):

| Quantity | Value |
|---|---|
| Radius R | **2,820.9 m** (circumference 17,725 m) |
| Horizon distance, eye at 1.7 m (standing) | 98 m |
| Horizon distance, third-person camera (about 4 m) | 150 m |
| Horizon distance, top-down camera (24 m) | 368 m |
| Surface drop below the tangent plane at 22 m (build square half-width) / 50 m / 100 m / 250 m | 0.09 m / 0.44 m / 1.77 m / 11.1 m |
| "Up" tilt at 50 m / 250 m from a site centre | 1.0° / 5.1° |
| Azimuthal-equidistant chart scale error at radius 250 m / 500 m / 1 km | 0.13% / 0.52% / 2.1% |
| Equi-angular cube-sphere face grid, 4096 × 4096 cells per face | cell edge 0.76–1.08 m, area ratio 1.41 (largest to smallest) |
| float32 precision at radius R | 0.34 mm |

What these numbers mean:

- **No large-world coordinates are needed.** At this radius, Godot's float32 is precise to well under a millimetre.
- **The horizon is close**, so view distance, streaming radius and draw calls are naturally small. This is a big performance win, but the moon will read as a "small planet". To be visible from far away, mountains have to rise above the horizon.
- **Inside a 500 × 500 site chart, planar maths is accurate to within 0.13%.** The existing integer simulation can run there as is.
- **A face-grid tile is not a metre.** Its edge varies by ±17% over a face. So face grids are only safe as *addresses* for storage, streaming and AOI. They must not be used as simulation spaces where speed or range is measured in tiles.

The total surface equals 100 km², but it is not a literal 10 × 10 km square: a square cannot be laid onto a sphere without distortion. The usable area is exactly 100 km². The six cube faces are each about 4.1 × 4.1 km on the surface. **Decision 1 (§9)** confirms this reading.

---

## 3. Options

### A. True sphere with global 3D gameplay coordinates

Every position becomes a 3D vector or a lat/long pair. Server movement, collision, crowd avoidance, leash, build grid, AOI and vision are all rewritten to work on the sphere.

- **Cost: very high.** All rule-bearing simulation would be rewritten: `activity.rs` (6.2k lines), `slice.rs` (7.6k), `interest.rs`, `vision.rs`, the protocol, client collision and prediction, and every test that checks exact milli-tile outcomes. Estimate: 4–6 months.
- **Risk: very high.** The monster, combat and build rules would be re-derived rather than preserved, which conflicts with the "don't change rules" constraint. Integer determinism is lost, since geodesic maths uses floats. Every existing test would need new expected values.
- **Benefit:** a uniform model, and the simulation could run anywhere on the planet.
- **Verdict:** rejected. It is disproportionate to the need.

### B. Cube-sphere chunks with per-face 2D tile grids as the gameplay space

Six 4096² face grids. Positions are stored as `(face, x_milli, y_milli)`. The simulation is 2D on each face, with seam-crossing rules (axis remap and heading rotation) at face edges.

- **Cost: medium–high.** Seams have to be handled in `integrate_motion`, in the crowd hash, in AOI and in vision rays. There are 8 cube corners where three faces meet and the grid has no consistent neighbours. 100 M tiles of terrain have to be held on the server, at least as bitmasks: about 12.5 MB per bit layer.
- **Risk: medium–high.** Tile size varies by ±17%, so monster speed, turret range and the build square measured in tiles change size depending on where the site is. Without correction factors in every rule, that is a rule change by geography. Corner and seam bugs are a classic source of long-tail defects.
- **Verdict:** keep it as the *address and storage* layer (see D), but not as the simulation space.

### C. Curved-horizon rendering trick over a planar 10 × 10 km map

Gameplay stays planar on a 10,000 × 10,000 tile map. A vertex shader bends all geometry down by d² / 2R around the camera, so the world looks like a small planet.

- **Cost: medium.** It still needs nearly the whole pipeline that D needs: baked chunked terrain, streaming, LOD, and no more `tiles` string. On top of that:
  - every material has to receive the bend, including StandardMaterial3D actors, VFX, particles, decals, the build hologram and the neon shaders;
  - raycasts, mouse picking, top-down aim and the build hologram all have to un-bend.
  - On the server: `ALLOWED_SIZES` grows, the terrain becomes chunked, and pads and ship placement still need rework, because map corners are 7 km apart.
- **Risk: medium.** Visuals and physics diverge: you aim at a bent picture of a flat world, so aim offsets show up at range, and top-down zoom-out exposes the trick. The world has hard edges (or torus wrap, which has no consistent globe or orbit view). It is **not** the "permanent spherical moon" that was asked for. It is a flat map in disguise.
- **Verdict:** documented as the fallback. It is cheaper by perhaps 1–2 weeks, but it delivers a different product.

### D. Hybrid: true sphere, charted gameplay (recommended)

The real sphere is used for geometry, rendering, client collision, gravity and cameras. Gameplay coordinates are always **local planar charts**: azimuthal-equidistant site charts where the server simulates, and face-address charts for the open world, where the server only relays.

- **Cost: medium.** Effort goes mostly into the pipeline and the client, which C also needs. On the server, the existing simulation is reused per chart; new work is chart bookkeeping, AOI keying, ship-site selection and the protocol.
- **Risk: medium–low for the rules**, because the simulation code is unchanged. Medium for the content pipeline and client performance; those risks are retired early by the phase 1 spike.
- **Limits:**
  - Server-driven actors (monsters, turrets, Bots) live only inside charts. The chart edge is their "map edge", exactly as the map edge is today.
  - Players can walk anywhere.

| | A | B | C | D |
|---|---|---|---|---|
| Real sphere, no edges | ✔ | ✔ | ✘ (edges or torus) | ✔ |
| Server simulation code reused | ✘ | partly | mostly | **✔ (per chart)** |
| Monster/combat rules preserved exactly | ✘ | ✘ (tile size varies) | ✔ | **✔** |
| Server terrain memory | full world | full world | full world | **charts only (a few MB)** |
| Client work (pipeline, LOD, streaming) | high | high | high (plus bend on every shader) | high |
| Aim/visual consistency | ✔ | ✔ | ✘ | ✔ |
| Rough effort | 4–6 months | 3–4 months | 7–10 weeks | **8–12 weeks** |

---

## 4. Recommended design (Option D) in detail

### 4.1 Coordinate frames

1. **World frame (client only).** Planet-centred Cartesian, in metres. The planet centre is the Godot origin (0, 0, 0). The surface sits at |p| ≈ R + h. Every client mesh, collider and camera lives here.

2. **Face address `(face 0..5, u_milli, v_milli)`.** Equi-angular cube mapping, 4096 cells per face edge. It is used for:
   - chunk IDs, streaming and LOD;
   - open-world pose transport;
   - AOI buckets;
   - addressing baked data.

   It is never used for speed or range rules. Conversion to and from the world frame is closed-form (tan/atan), and it is implemented identically in GDScript and Rust. Seam adjacency is a precomputed table of 24 edges and 8 corners.

3. **Site chart `(chart_id, x_milli, y_milli)`.** One per authored strategic site, buildable flat, market or Bot arena. It is an azimuthal-equidistant projection around the site centre, with x = east and y = south, matching today's +x/+y screen convention. It is 300 or 500 tiles square, so it fits the existing `ALLOWED_SIZES`.

   Inside a chart, **the plateau terrain is baked truly planar** along the tangent plane: the bake cuts or fills up to about 0.5 m at a 50 m radius. A 1-tile chart cell is therefore exactly a 1 m tile on a flat plane, and structures sit on one shared up-vector, the site normal.

   - Beyond the plateau, the chart's walk mask comes from the baked terrain: slopes steeper than about 40° and cliffs are blocked, water is code 2, trees are code 5.
   - Outside the chart square, tiles are `None`, which means blocked. That is exactly today's map edge.

**Rule of thumb:** whatever the server simulates is in chart coordinates. Whatever the client renders is in world coordinates. The client does the conversion, so the server stays light.

### 4.2 Impact on the server

The server keeps integer tiles and milli-tiles. No geodesic maths enters the simulation.

**Activity (`activity.rs`)**

- No changes to movement, crowd avoidance, leash, combat or structures. The activity receives a chart grid in place of a map grid.
- `configure_ship` / `place_ship` take a **chart** as their map. `width` and `height` are the chart size, and `is_clear` is the chart's walk/build mask. Site choice: a seeded pick among the authored `strategic` sites in the world manifest (12–24 sites). Within the site, the existing random clear-tile search stays as it is, but the bake guarantees that the plateau holds the largest build extent (±22) plus the pad margins.
- `monster_pad`: the Flying pad `(2,2)` and the Dog pad `(2, …)` become **chart corners**, not world corners. In a 300-tile chart that is about 150 tiles from the ship, the same as a 300-tile map today. No rule constant changes. Whether a 300- or 500-tile chart is used per site is a content choice (**Decision 3**).
- Leash ±20 around the pads: unchanged.
- Blocked lander perimeter: unchanged, in chart tiles.
- **Monster movement on hills.** The server stays 2D. Height is presentation only: the client samples the baked heightfield under the monster's chart → world position. Flyers hover `FLYER_HOVER` above that height.
- **Straight lines in rugged terrain.** Straight-line movement with wall slide can get stuck behind concave cliffs. This is mitigated by **content**, not code: each site is authored with open approach lanes, and a bake validator runs the real Rust `integrate_motion` from each pad to the ship and to the build-square edge, and fails the bake if a pad cannot reach. A baked per-site flow field would be a behaviour change, so it is only offered as **Decision 5**.

**Room and slice (`slice.rs`)**

- `load_map(id, w, h, terrain)` is reused with chart data: the terrain bytes come from the baked chart file instead of the PNG decode. `cells_from_codes`, `place_shops`, `fresh_economy`, Bot steering and `placeable_ground` all keep working on the chart grid.
- In practice a room becomes **"the moon + one active chart"**. Players outside the chart are poses in face addresses. The server applies them without terrain checks, which is already the client-trusted rule for player movement.
- Bots exist only inside the active chart, because they need server-side navigation.
- Shops and resource regeneration also stay inside charts. Authored, world-wide shop placement is a later content step.
- The `tiles` string is no longer sent to the client. The server sends `{world_id, world_hash, chart_id}`. The client loads the identical baked chart from its own assets and **refuses to join if the hash differs**. That check is how "every client sees the same world" is guaranteed.

**AOI (`interest.rs`)**

- The bucket key changes from `(x, y)` to a global AOI cell: `(face, cu, cv)` in 32 m cells.
- Neighbour lookup goes through the seam table.
- In-chart poses are converted to face addresses by one closed-form mapping per pose update. That is a few dozen flops per player per update, which is negligible, and it is recorded as the justification required by `CORE-PRINCIPLE` rule 2.
- Alternatively, the client can send both addresses. This is the default proposal, which keeps the server at a table lookup.

**Vision (`vision.rs`)**

- Inside charts: unchanged.
- Open world: range-only AOI, with no occlusion ray-march. The horizon itself hides everything beyond about 100–370 m.
- This changes how fog behaves outside sites, so it is **Decision 4**.

**Map import (`map_import.rs`) and the PNG editor**

- These stay for development and test rooms on flat maps. They do not author the moon.

**Persistence**

- Structures persist as `(chart_id, x, y, z)`.

### 4.3 Gravity and the up-vector

- Gravity is radial: `up(p) = normalize(p)`, with a constant magnitude equal to the current gravity value. Gameplay feel is therefore unchanged.
- **Player.** `CharacterBody3D.up_direction` is set to `up(p)` every physics frame. The body basis is re-orthonormalised by rotating the previous basis onto the new up (minimal rotation, i.e. parallel transport). This avoids any pole singularity.
- **Inside a chart**, every actor and structure uses the **site normal** as up, so a stack of blocks is perfectly vertical, as today. The step at the plateau edge is invisible, because the tilt is at most 1° at 50 m.
- **Actors received from the network** are placed at `world(chart or face pos) + up × height`, oriented by the same frame.
- **Projectiles** fly as straight 3D segments in the world frame, as they do today in the flat frame. Inside a chart the frame is planar, so server-side turret shots stay consistent with the client.

### 4.4 Cameras

Both cameras are re-expressed in a **local frame** (east, up, north) at the focus point. That frame is parallel-transported frame to frame, not derived from a global north, so it never flips at the poles.

- **Top-down.** The camera sits `TOP_DOWN_HEIGHT` along local up, tilted toward local south. "Screen-up = +Z" becomes "screen-up = local north". WASD maps through the same frame. Inside charts, local north is chart −y, so controls are identical to today.
  - At 24 m height the horizon is 368 m away and the curvature is just visible at the screen top: a gentle planet look.
  - Zoom-out (if added later) reveals the globe naturally, with no trick to break.
- **Third-person / first-person.** The follow offset is applied in the player's local frame. `_follow_camera_fraction` keeps its raycast obstruction test, now against terrain colliders as well. Pitch is clamped against local up.
- **Mouse aim on the top-down plane.** The aim plane (`TOP_DOWN_AIM_HEIGHT` above the feet, l.2439) becomes the tangent plane at the player. Inside a chart this is exactly today's plane.
- **Fog and sky.** `WORLD_FOG_DENSITY` gets retuned, and the far plane is set from the horizon distance. The existing neon night-sky shader is reused, plus an optional Earth or star skybox for the moon feel.

### 4.5 Collision and navigation

**Players (client-trusted)**

- **Terrain:** Godot physics, Jolt, with one `ConcavePolygonShape3D` per 32 m collision tile, built only around the player (radius about 64 m) from the baked collision mesh.
- **Steepness:** `floor_max_angle` makes steep terrain unwalkable.
- **Water:** blocked by a baked water mask.
- **Trees and rocks:** baked capsule or box colliders.
- Inside a chart, `LocalCollision`'s tile tests still handle structures, cells and shops exactly as today. The terrain part of the tile test is replaced by physics outside charts and kept inside, where the chart mask equals the terrain.

**Monsters and Bots (server, inside charts)**

- 2D chart masks, as today.
- Slopes are walkable unless steeper than the walk threshold. Height never enters the server.

**Group movement**

- Unchanged: straight lines, slide and crowd avoidance.
- Navigability is guaranteed by the bake validator.
- A baked flow field per site is optional (Decision 5).

### 4.6 Building placement

- Building is only possible inside charts, on baked `buildable` plateau cells (a mask layer). Snapping, footprints, the five z-levels and collapse all stay chart-tile maths.
- `build_placement.gd` converts the cursor ray hit to chart tiles: the hit is tested against the site tangent plane, then converted from world to chart.
- The hologram is drawn in the chart frame (site-normal up).
- Ship, lander perimeter and supply drops: chart tiles, unchanged.

### 4.7 Networking and protocol (in `win/shared/`, server and client together)

- **Pose:** `{frame: chart_id | face_id, x, y, h, aim, …}`. `h` replaces `elevation` as height above the frame surface. `climb` stays.
- **Optional:** the client-computed AOI cell `(face, cu, cv)`, sent with the pose so the server never converts.
- **Map handshake:** `{world_id, world_hash, chart_id, chart_size}` replaces the `tiles` string.
- **Structures, cells, drops, projectiles:** in chart coordinates, as today.
- **Payloads:** sizes stay the same or shrink, because the big terrain string disappears.

### 4.8 Asset pipeline (baked once, then permanent)

**Canonical data, committed to the repo.** The world is a pure function of these:

1. `moon/world.json`: radius, seed, noise layer parameters, sea level, palette, list of sites.
2. `moon/stamps.json`: hand-placed edits. These are plateaus (site flats), mountains, ridges, valleys, cliffs, river and lake carves, and roads, each with position, radius, shape and height.
3. `moon/faces/<f>/sculpt.r16.png`: hand-sculpted height deltas.
4. `moon/faces/<f>/paint.png`: biome and vegetation paint masks.

**Bake (`tools/moon_bake/`, Python with numpy, deterministic).** It runs with Blender's bundled Python (`D:/APP/blender/5.2/python/bin/python.exe`) or any Python 3.11 with numpy. Steps:

1. **Base noise per face.** Domain-warped fBm for hills, ridged noise for mountains, a low-frequency continent mask for plains versus highlands, and a few large basins for water. Sampled at 4 m (1025² vertices per face).
2. **Apply stamps and sculpt deltas.** Then flatten site plateaus exactly onto their tangent planes.
3. **Stylise.** Terrace quantisation (1–2 m steps on hills, sharp cliff bands), light thermal erosion, and slope classification. This gives the Thronefall look: big flat facets, crisp cliffs, chunky vegetation.
4. **Classify** into masks: walkable, buildable, water, cliff, biome ID, vegetation density.
5. **Scatter vegetation** deterministically. Low-poly cartoon trees, rocks and grass clumps (made in Blender, about 100–400 tris each, palette vertex colours) become per-chunk instance lists oriented to local up.
6. **Emit:**
   - **Render chunks.** 128 m chunks, 6 × 32² = 6,144 chunks. Each has LOD0 at 4 m, LOD1 at 8 m and LOD2 at 16 m, plus edge skirts. Meshes are flat-shaded with vertex colour and saved as compressed Godot `.res` (16-bit positions).
   - **A whole-planet proxy** at 32 m for the horizon silhouette and an orbit/map view.
   - **Collision meshes** at 4 m, in 32 m tiles.
   - **Site charts:** `chart_<id>.bin` holding the u8 terrain codes the server already understands, plus walk/build/sight layers and a height layer for the client.
   - **The manifest** with SHA-256 per file and a `world_hash`.
7. **Validators.** The bake fails on any of:
   - non-planar site plateaus;
   - an unreachable pad → ship lane (run through the real Rust sim);
   - a non-buildable build square;
   - cracks at seams;
   - a size budget exceeded;
   - any byte difference on a second identical bake (determinism).

**Hand-refine tools**

- **Blender, via MCP.** A Blender script imports a face region (or a site's surroundings) as a mesh with the current bake applied. The artist sculpts, and the script writes the difference back as `sculpt.r16.png` (deltas only), so re-baking never loses hand work. Site plateaus, cliffs and roads are edited as empties and curves that round-trip to `stamps.json`.
- **Godot.** A small editor-only "moon inspector" scene shows the baked moon with chart, walk and build overlays, for review and for the `render_perspective_review.gd`-style renders.

**Sizes (estimate, to be measured in phase 1)**

| Data | Size |
|---|---|
| Canonical data | under 15 MB |
| Render chunks, all LODs | about 80–120 MB uncompressed, about 35–50 MB packed |
| Collision | about 40 MB, or generated from LOD0 at load and cached |
| Charts | about 0.5–1 MB each |

Baked chunk `.res` files are **build artifacts**, regenerated from the canonical data by the bake. They are not committed. Only the canonical data and the manifest hash are committed.

### 4.9 Chunking and LOD

- **Quadtree per cube face** (CDLOD-style):
  - LOD0 out to about 250 m;
  - LOD1 out to about 600 m;
  - LOD2 beyond that;
  - the planet proxy is always loaded.
- **Horizon culling.** A chunk whose bounding sphere lies wholly below the camera's horizon cone is not drawn. Because R is small, this removes most of the planet. Expected chunks drawn: about 40–120.
- **Streaming.**
  - Load runs in a background thread with `ResourceLoader.load_threaded_request`, budgeted at N chunks per frame (the same pattern as `MONSTER_BUILDS_PER_UPDATE`).
  - Collision tiles stream on a smaller radius.
  - Vegetation MultiMeshes go per chunk, with distance fade at about 200 m.
- **Seams.** Skirts hide LOD cracks. Face seams share edge vertices bit-exactly, which the bake validator checks.
- **Charts** use the same chunk meshes. The plateau is just flat terrain. The PixDog block style lives on in structures, characters, monsters and selected site props, which keeps the contrast of a low-poly world with block actors.

### 4.10 Art direction

- **Thronefall-like low poly.** Large flat-shaded facets, a limited palette per biome, stepped terraces and cliffs, chunky cartoon trees, and gentle colour variation per face.
- **Water** is a stylised flat-shaded sea or lakes at a baked sea level, with a sphere-shell water mesh per chunk. The existing `voxel_water.gdshader` look can be adapted.
- **Strategic areas.** Each site gets a readable silhouette (mesa, crater, valley fort, river crossing) and open approach lanes.
- **Moon flavour** (crater rims, pale regolith highlands, dark maria plains) mixes with the requested vegetation and water. The exact palette is an art call for phase 5.

---

## 5. Client-trusted compliance and server load

| Work | Where | Justification |
|---|---|---|
| Terrain collision, gravity, slopes, steps | client | Player movement and collision are client-owned. The server never touches terrain outside charts. |
| Chart ↔ world ↔ face conversion | client | The client sends a frame-tagged pose, plus the AOI cell if it is cheaper to do so. |
| Monster, turret and Bot simulation | server, chart only | It is autonomous and shared, as today, with the same cost per monster. No new per-frame terrain work. |
| AOI bucketing | server | It already exists. The new key is a table lookup, with no per-tick cost growth. |
| Terrain data | server | Holds only the active chart (≤ 250 KB per layer), not 100 M tiles. |
| Map transfer | removed | The `tiles` string is gone. A hash check replaces it. |

The design **adds no new per-tick server processing**. The only new server-side step is an O(1) pose → AOI-cell lookup, and only if the client does not send the cell. This justification is recorded here, as rule 2 requires.

---

## 6. Risk register

| # | Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|---|
| R1 | Straight-line monsters stall on authored terrain | Medium | High | Lanes are authored. The bake validator runs the real Rust sim. Flow field only if Decision 5 approves it. |
| R2 | Client performance (chunks, physics, vegetation) on lower-end PCs | Medium | High | Horizon culling, aggressive LOD and a small collision radius. Phase 1 sets a frame-time budget gate. |
| R3 | Download and repo size | Medium | Medium | Canonical data in git; chunk packs as build artifacts, packed. Measured in phase 1. |
| R4 | Pole, seam or corner defects (camera flips, cracks, AOI gaps) | Medium | Medium | Parallel-transported frames. A seam table shared between Rust and GDScript, with identical test vectors. Phase 1 renders at a seam, a corner and a pole. |
| R5 | "Small planet" feel: a 98 m horizon while standing may feel cramped | Medium | Medium | Mountains break the horizon. Third-person height is tuned. If it is rejected, raise R and make part of the moon unreachable (Decision 1, alternative). |
| R6 | Gameplay drift at the chart edge: players can leave the activity area, monsters cannot | High (by design) | Medium | Decision 2: a soft activity boundary, or allow it. The rules themselves are unchanged. |
| R7 | Existing features tied to flat maps (PNG import, second edit, map-corner pads) | Certain | Low–Medium | They stay for development rooms. Moon content goes through the bake. |
| R8 | Hand-refined edits lost on re-bake | Low | High | Edits are stored only as stamps and sculpt deltas. The bake is deterministic, with a hash test. |
| R9 | Fog/vision behaviour changes outside charts | Certain if open-world fog is range-only | Low | Decision 4. |
| R10 | Thronefall-*like* style turning into a copy | Low | Medium | Use only its general traits (flat facets, terraces, limited palette). All meshes and palettes are original. |

---

## 7. Phased plan with acceptance tests

Each phase ends at a gate. Nothing in later phases starts before the gate passes.

**P1. Geometry spike, client only (about 1.5–2 weeks).**
- A minimal bake: a low-res moon (8 m), 2 sites, water, a few vegetation types.
- A Godot loader with chunk streaming, LOD and horizon culling.
- A radial-gravity test walker, and both cameras in a local frame.
- No server or protocol changes. The existing game is untouched; this lives behind a dev scene.
- **Acceptance:**
  - (a) Renders via a `render_moon_review.gd` script (modelled on `render_perspective_review.gd`): top-down and third-person at a site, a face seam, a cube corner and a pole, with no cracks and no camera flips.
  - (b) A headless check: the walker circles the planet along a great circle and returns within 0.5 m.
  - (c) Frame time within budget on the dev machine with all LODs and vegetation: a target to be agreed, for example under 8 ms of GPU time for terrain.
  - (d) Size report for the full-resolution extrapolation.

**P2. Bake pipeline and hand-refine tools (about 2–3 weeks).**
- Full-resolution bake, stamps and sculpt deltas, the Blender round-trip, chart extraction, all validators, the manifest and hash.
- **Acceptance:**
  - (a) Two bakes are byte-identical.
  - (b) A Blender sculpt edit survives a re-bake.
  - (c) Each site passes planarity (≤ 1 cm off its plane) and the build-square check.
  - (d) The pad → ship straight-line reachability check, using the real `integrate_motion` via a small Rust test binary, passes for every site.
  - (e) A seam vertex equality check passes.

**P3. Server charts and protocol (about 1.5–2 weeks).**
- Chart loading through `load_map`, ship site selection from the manifest, pads relative to the chart, frame-tagged poses, AOI keys, the world-hash handshake, and structure persistence by chart.
- **Acceptance:**
  - (a) All existing `cargo … test` suites pass **unchanged**. This is the proof that the rules were not touched.
  - (b) New tests:
    - the chart ↔ face ↔ world round-trip with shared Rust/GDScript vectors;
    - the AOI neighbours across a face seam and a corner;
    - the ship lands on an authored site;
    - pads lie inside the chart;
    - the leash and BuildUp behave the same on a chart as on a same-size flat map, by comparing the monster trajectory against an equivalent flat map tick for tick.
  - (c) No server tick-time regression in the existing `AOI_MEASURE` / load test.

**P4. Client integration (about 2–3 weeks).**
- Replace `arena_terrain` for moon rooms.
- Physics collision outside charts, with `LocalCollision` kept inside.
- Actor, monster and structure presentation through chart → world with height sampling.
- Top-down aim on the tangent plane.
- Build placement on charts.
- The join hash check.
- **Acceptance:**
  - (a) Godot checks pass through `run_check.gd`: the frame transforms, top-down aim against a known ray, build snapping on a chart, and hash mismatch refusing to join.
  - (b) Render reviews of a full activity: ship, pads, monster groups crossing hills, turrets, both cameras.
  - (c) A dev server and client session: walk from a site across a face seam and back; monsters, the leash and building behave as on a flat map.

**P5. Content and polish (about 2+ weeks, ongoing).**
- The full 100 km² authored with all biomes (mountains, hills, valleys, cliffs, plains, water, vegetation, buildable flats, 12–24 strategic sites).
- Tuning of the palette, LOD distances and performance.
- **Acceptance:** the content checklist per biome and site; performance and size budgets met; user review via renders.

---

## 8. What stays exactly the same

- Monster, character, weapon and combat rules and constants.
- The 60 Hz tick, the integer milli-tile simulation, crowd avoidance, the leash, the lander perimeter.
- Block-style structure models, characters, monsters, and their animation and hit feel.
- Client-trusted ownership of player movement, aim and hits.
- Flat PNG maps, kept for development and test rooms.

## 9. Decisions requested from the user

1. **Planet size.** Make the whole moon the playable area (R ≈ 2.82 km, 100 km² total, no edges, about a 100 m horizon while standing). This is recommended. *Alternative:* a larger moon (for example R ≈ 8 km) with a 10 × 10 km reachable region, which gives a wider horizon but needs a boundary.
2. **Activity boundary.** During an activity, monsters cannot leave the site chart (it is their map edge, as today). Should players be able to leave it freely, or should there be a soft activity boundary (warning, then push-back)?
3. **Chart size per site:** 300 tiles (recommended for most sites; matches today's 300 map) or 500 tiles (for the largest sites).
4. **Open-world fog.** Range plus horizon only outside sites (recommended, with no server ray-march), or keep cone vision world-wide. The second needs about 12.5 MB of world sight mask on the server, plus seam-aware rays.
5. **Monster navigation.** Keep straight-line movement and guarantee lanes by content (recommended, no rule change), or approve a baked per-site flow field later (a behaviour change).
6. **Go-ahead for P1**, the client-only spike, about 1.5–2 weeks and reversible. Nothing in the live game changes until P3.

---

## 10. P1 results (2026-12-07)

The user approved Option D and P1 on 2026-12-07. Decisions 1–5 were not answered separately. P1 uses the recommended defaults: the whole moon is playable, R = 2,820.9 m. Nothing in the live game, server or protocol changed.

### What was built

| Piece | Path |
|---|---|
| Canonical moon (parameters and hand stamps: 2 strategic plateaus, 3 mountains including a pole island, 1 lake) | `win/assets/moon/world.json`, `win/assets/moon/stamps.json` |
| Deterministic bake: noise, stamps, terraces, biomes, vegetation scatter, manifest and hashes | `win/tools/moon_bake/bake.py` |
| Baked output (512 cells per face, 8.65 m at the face centre) | `win/client/moon/baked/` |
| Cube-sphere maths, matching the bake: face address, transport, frames, surface step | `win/client/moon/moon_geometry.gd` |
| Baked-data loader with hash verification and height queries | `win/client/moon/moon_data.gd` |
| Chunk streaming (LOD0/1/2), horizon culling, skirts, water, vegetation MultiMeshes, collision near the walker | `win/client/moon/moon_world.gd` |
| Radial-gravity walker | `win/client/moon/moon_walker.gd` |
| Top-down and third-person cameras in a local frame | `win/client/moon/moon_camera_rig.gd` |
| Dev scene (WASD, Shift, Q/E, Tab, 1–5) with block-style PixDog props on the site planes | `win/client/moon/moon_dev.tscn`, `moon_dev.gd` |
| Checks and render review | `win/client/tests/check_moon_geometry.gd`, `check_moon_walker.gd`, `render_moon_review.gd` |

Two baking notes:

- The baked files are 7 MB and live under `res://`, so the client can load them. Per §4.8, the canonical files are the source of truth. Whether the baked output is committed or regenerated in the build is still to be decided before P2.
- P1 meshes chunks from the baked heights when they load. This is a pure decode with no noise. Shipping pre-meshed `.res` chunks is a P2 size and time trade-off.

### P1 acceptance

| Gate | Result |
|---|---|
| (a) Renders at a site, a face seam, a cube corner and the pole, in top-down and third-person, plus orbit (`win/run/moon-review/*.png`) | Pass. No cracks at the seam or the corner, no camera flip at the pole. The sky is turned to local up, so the curved horizon reads correctly everywhere. |
| (b) Great-circle return | Pass. Three full circles (17.7 km each), through a site, both poles and a cube corner, miss the start by 1.2–6.2 cm. |
| Seams | Pass. 12,360 shared seam vertices, 0 position gap, 0 height mismatch. |
| Transport | Pass. Forward alignment stays ≥ 0.9999999 straight over the pole. |
| Physics walker (headless) | Pass. At a site, a seam, a corner and the pole, it lands within 1 cm, walks 2.5 m/s, and never sinks more than 1 cm. It crosses the face 4 → 0 seam on collision that streams across faces. |
| Determinism | Pass. `bake.py --check` gives identical hashes on two bakes, and they match the baked manifest. Clients refuse data whose hashes do not match the manifest. |
| (c) Frame time (RTX 4070 Ti, 1600×900, Forward+) | Pass. Mean frame 1.1–1.3 ms, p95 ≤ 1.8 ms, GPU 0.4–0.45 ms. 19–84 chunks drawn of 1,536. Moon load: 0.5 s. |
| (d) Size | At P1 resolution: 6.95 MB of baked data and 110,748 vegetation instances. At the 4.3 m target (1024 cells per face): 18.9 MB of canonical heights and biomes. Pre-meshed flat-shaded chunks would be about 1 GB uncompressed, so meshing on load (or indexed and compressed meshes) is the way forward. |

### What P1 did not cover

- The great-circle check exercises the surface-step maths (`Geo.step`), not 17.7 km of physics walking. The physics walker is checked over short walks and one seam crossing.
- Frame time was measured on a high-end GPU only. The low-end budget is still open (R2).
- At full resolution there are 4× the chunks (6,144). The per-frame GDScript chunk loop (now about 1536 iterations) should then become a quadtree or a staggered update.
- A camera below sea level (the walker on the seabed) turns horizon culling off. P4 makes water block walking (§4.5), which removes this case.
- The look is a first pass: flat biome colours, simple vegetation, no shoreline foam or cliff detail. Art polish is P5.
- No server work was done. That is P3.
