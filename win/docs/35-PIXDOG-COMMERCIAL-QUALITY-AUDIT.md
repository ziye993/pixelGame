# PixDog Commercial Quality Audit

2026-12-03 · Windows development client (Godot 4.7.2, GL Compatibility) · working tree on `fb3ab8e`

This audit re-baselines the project against the three-perspective brief (first-person, third-person, true 90° top-down) and the commercial-indie bar. It builds on the 2026-11-30 review (`17-PIXDOG-COMMERCIAL-QUALITY-ROADMAP.md`, overall 4.1/10) and Waves 1–16 plus the block HUD pass; it does not repeat their per-item findings.

## 1. How the evidence was gathered

| Source | What it covers |
| --- | --- |
| DevTools server + client, live | Server started through DevTools on `127.0.0.1:17660`, client launched from source. Control of the client window was not granted in this session, so no live HUD or menu captures were taken. |
| `tests/render_perspective_review.gd` (new) | Real engine renders of the fixed development map `map_20260731_121503.png` (100×100), at the map centre, with the production terrain, cells, characters, monsters and pickups, from each perspective. Output: `run/perspective-review/*.png`. |
| Source review | Camera, view-mode, input, terrain, renderer and environment code. |
| `--rendering-method forward_plus` render | Same frame under the Forward+ renderer, without changing the project. |

Captures referenced below: `first-before.png`, `follow-before.png`, `overhead-before.png`, `first-after.png`, `follow-after.png`, `topdown-after.png`, `follow-fplus.png`.

## 2. Verdict

The project has a recognisable neon-night voxel identity (sky, skyline, emissive trim, pink canopies, chibi soldiers, purple dragon) and good systemic depth. It was **not** a three-perspective game: only first-person and an over-the-shoulder camera were playable, and the only overhead camera was a −30° angled death/spawn view. The shared ground surface — the largest area on screen in every view — was a flat repeating teal checker with no contact shading. First-person presentation has two visible defects at close range.

## 3. Findings

Priority: **P0** blocks the brief or a commercial build · **P1** clearly below bar, visible every session · **P2** polish.
Views: FP first-person · TP third-person · TD top-down.

### PD-CAM-001 · No playable true top-down perspective · P0 · TD — **fixed this pass**
- **Current:** alive = first-person, F5 toggles shoulder. The overhead camera (`_camera_pitch = -30`, `CAMERA_HEIGHT = 14`, `CAMERA_NORTH = 16`) is used only while dead or choosing a spawn. `set_camera` clamps pitch to ±85°, and `look_at` with `UP` cannot express −90°, so a straight-down view was impossible (`topdown-before.png` is identical to `overhead-before.png`).
- **Problem / why below bar:** one of three official perspectives was missing.
- **Implemented:** see §5.1.
- **Risk:** input gates assume a captured mouse; solved by keeping capture and driving a virtual cursor.

### PD-ENV-001 · Ground reads as a flat repeating checker · P1 · FP TP TD — **done, see §5.8**
- **Current:** each tile is four sub-squares drawn from a 4-colour palette; the shader adds only 1/21 m grain. No macro variation, so 100×100 tiles look uniform from TD and mid-distance TP.
- **Why below bar:** commercial voxel games break repetition with macro colour fields, decals and edge wear; the eye reads uniform tiling as placeholder.
- **Implemented:** world-space macro variation (two octaves, moss/dust tint, snapped to the voxel pixel grid) and grit flecks in `voxel_terrain.gdshader`; lighter top chamfer.
- **Decals done (§5.8).** Still open: per-biome palettes (only one biome exists today).

### PD-ENV-002 · No contact shading where geometry meets the ground · P1 · FP TP TD — **done, see §5.7**
- **Current:** GL Compatibility has no SSAO/SSIL; walls and props look pasted onto the ground.
- **Implemented:** baked contact occlusion: ground quarter-tiles next to walls are darkened by edge/corner adjacency (`arena_terrain.gd`, `_quarter_occlusion`), and the bottom two courses of every wall are darker.
- **Cells done (§5.7), activity structures done (§5.9).**

### PD-REN-001 · Renderer ceiling: GL Compatibility · P1 · all — **fixed (Forward+), see §5.4**
- **Current:** `rendering_method="gl_compatibility"`. No SSAO, SSIL, SDFGI, volumetric fog, TAA, screen-space reflections on the canal water.
- **Evidence:** the project renders under Forward+ with no shader errors (`follow-fplus.png`), but the environment is tuned for Compatibility, so it washes out (exposure, ambient and fog all need retuning).
- **Proposal:** decide the minimum hardware. If it allows Vulkan/D3D12, move to Forward+ and retune once; this is the single largest lighting upgrade available. If it does not, keep investing in baked AO and decals (this pass).
- **Risk:** project-wide visual retune; every art wave's tuning must be re-checked; performance budget changes. Decision (2026-12-03): switch to Forward+.

### PD-FP-001 · First-person hand renders as a torn, pale shard · P0 · FP — **fixed, see §5.5**
- **Current:** the full-body first-person mode strips the head and renders the character's own arm; at the bottom of the frame the forearm/hand is a stretched pale polygon (`first-after.png`, bottom centre).
- **Why below bar:** the hand is in every FP frame at the closest range; a broken mesh here reads as a bug.
- **Proposal:** a dedicated FP arms mesh (gloved voxel hands, 2–3× the body's texel density) attached to the weapon socket, with the body arms hidden for the local camera only; or fix the skin weights on the forearm and keep the near plane from clipping it.
- **Affected:** `first_person_body_ik.gd`, `minecraft_style_models.gd`, skins in `mold/skins`.

### PD-FP-002 · Weapon is held dead-centre, barrel pointing up the screen · P1 · FP — **fixed, see §5.5**
- **Current:** the rifle sits in the middle of the frame with its top rail reaching the crosshair; it reads as aiming down sights at all times and occludes targets at the centre of the screen.
- **Proposal:** a hip pose offset to the lower right (about 18–22% from the right edge, sight line below centre), with ADS as the centred pose; per-weapon offsets in the existing `FIRST_PERSON_DETAILED_*` tables.
- **Risk:** shot origin uses the muzzle; `shot_solution` already aims from the muzzle at the camera's sight target, so moving the hip pose does not change hit results.

### PD-TD-001 · Character silhouette is small from 24 m · P1 · TD — **rings done, see §5.6**
- **Current:** after this pass the local player is about 30 px tall at 1600×900, ringed and with a facing chevron. Remote players and monsters have no ring.
- **Proposal:** team rings for all players (red/blue team colour, already in `colors.json`), threat rings for monsters, and an option for TD-only character scale ×1.25 on visuals (does not affect collision).

### PD-TD-002 · Tall cells hide players from above · P1 · TD — **done, see §5.7**
- **Implemented:** tree crowns within 2.4 m of the local player fade to 62% transparency in TD.
- **Done (§5.7):** remote players, monsters and the lander.

### PD-HUD-001 · HUD layout is shared by all perspectives · P1 · TD — **fixed, see §5.6**
- **Current:** the block HUD (pass 34) is centred for FP/TP. In TD the centre of the screen is the player, and the minimap duplicates much of what TD already shows.
- **Proposal:** TD HUD preset: smaller minimap, hotbar at bottom centre, vitals bottom left, no centre reticle (the cursor reticle already follows the mouse).
- **Done in §5.6**, verified with the real HUD rendered over each view.

### PD-ENV-003 · Canal water has no shoreline · P2 · all — **done, see §5.7**
- Water meets ground with a hard vertical cut. Add a 1-voxel foam/wet-edge band on adjacent ground tiles (same adjacency mask approach as PD-ENV-002).

### PD-ENV-004 · Grass cells read as loose paper shards · P2 · FP TP — **done, see §5.7**
- The teal grass cells are a handful of large flat triangles (`follow-after.png`, left). Replace with layered voxel tufts or alpha-tested cards in the same palette.

### PD-ART-001 · Reference brief vs. established direction · decision
- The supplied reference images are daylight, warm, and dense with medieval-town props. The project's confirmed direction (`16-NEON-VOXEL-ART.md`) is neon night. Per your note, the references set the **quality bar** (prop density, material richness, readable top-down composition), not the setting. The roadmap keeps the neon-night identity.

## 4. Prioritised roadmap

| # | Item | Pri | Views | Status |
| --- | --- | --- | --- | --- |
| 1 | True 90° top-down perspective (F6), cursor aim | P0 | TD | Done (§5.1) |
| 2 | FP hand and forearm artefacts | P0 | FP | Done (§5.5) |
| 3 | FP hip pose + per-weapon offsets | P1 | FP | Done (§5.5) |
| 4 | Ground macro variation + baked contact AO | P1 | all | Done, first pass |
| 5 | Switch to Forward+ with SSAO/SSIL, MSAA, soft shadows | P1 | all | Done (§5.4) |
| 6 | Team / threat rings for all actors in TD | P1 | TD | Done (§5.6) |
| 7 | TD HUD preset (+ minimap orientation fix) | P1 | TD | Done (§5.6) |
| 8 | Cell contact shadows, shoreline band, grass tufts | P1/P2 | all | Done (§5.7) |
| 9 | Ground decal set (cracks, puddles, lane paint, debris) | P1 | all | Done (§5.8), generated pixel art |
| 10 | Canopy/ship fade for remote actors | P2 | TD | Done (§5.7) |
| 11 | FP left-hand support on the handguard | P1 | FP | Done (§5.5) |

## 5. Work completed in this pass

### 5.1 Top-down perspective (PD-CAM-001)
- **Files:** `presentation/temporary_view.gd`, `main.gd`.
- **F6** toggles top-down and returns to the view it came from; **F5** keeps its established first ↔ shoulder toggle (from top-down it drops to first person). A single three-way F5 cycle was tried first and rejected: it broke the established "shoulder → F5 → first person" behaviour that four existing checks encode (`check_player_presentation`, `check_deployment_flow`, `check_reconnect_flow`, `check_combat_render_clearance`). F6 is registered as a reserved key in `input/key_bindings.gd` with English and Japanese labels. The choice survives death, respawn and reconnect (`_deployment_top_down`, `_resume_top_down`).
- The render camera is placed with `Basis.looking_at(Vector3.DOWN, Vector3.BACK)`: exactly −90°, screen-up = world +Z, so W/A/S/D keep the same screen directions as the legacy overhead view. Height 24 m, FOV 40°, eased look-ahead toward the cursor (30% of the offset, max 4.5 m).
- Top-down runs on the third-person pipeline: body, weapon mount, animation and the **eye-level aim ray** are the shoulder ones, so `shot_solution`, hit checks and the server contract are unchanged. Only presentation differs.
- The mouse stays captured; relative motion drives a virtual cursor (`reticle_position` returns it, so the existing reticle follows). The body turns to the cursor; pitch aims at chest height with a 6 m minimum reach so close aim still carries on to targets behind.
- Movement in top-down is along fixed screen axes (twin-stick convention).
- Readability: cyan ground ring, facing chevron and fading aim beam under the local player; street-level fog drops from 0.021 to 0.004 while in top-down; nearby tree crowns fade.
- `ground_point()` uses the top-down cursor, so ground-targeted actions follow the mouse.
- **Check:** `tests/check_top_down_view.gd` — F5/F6 transitions, exact −90°, camera above player, fog swap, body and shot turn toward the cursor, reticle follows, respawn keeps the preference.

### 5.3 Regression result
Full client suite (`tools/run-client-checks.ps1`) plus targeted re-runs after the F6 change: the four checks above pass again; `check_top_down_view` passes. Still failing, unchanged from the pre-pass baseline: `check_activity_controls`, `check_key_bindings` (same 10 errors with and without the F6 entry), `check_loot_transfer_feedback`, `check_shop_panel`. The Python baseline contract (`check_step00.py`) was not run: no Python interpreter is installed on this machine.

### 5.2 Ground surface (PD-ENV-001, PD-ENV-002)
- **Files:** `presentation/voxel_terrain.gdshader`, `presentation/arena_terrain.gd`. Geometry, tile codes and collision are unchanged.

### 5.6 Top-down rings and HUD preset (PD-TD-001, PD-HUD-001)

**Rings** (`temporary_view.gd`, `_update_top_down_rings` / `top_down_ring_targets`):
- Every other player and every live monster wears a ground ring in top-down only. Each ring sits under its owner; for flyers, it sits on the ground below them, like a shadow.
- Colour comes from the same side rule the health bars use, so the two readouts always agree:
  - free-for-all and free roam: other players are rivals (red);
  - activity: teammates are blue, guardians red, and a guardian's own pack uses its pack colour;
  - ceasefire: everything is white.
- Hostiles also carry four outward ticks, so threat reads by shape, not only by colour (colour-blind safe). Players get a facing notch. Ring size scales with the monster (dog 0.62 m, flyer 0.72 m, heavy 1.15 m; player 0.46 m).
- Visual only: no hit, network or gameplay state is read or written beyond what the health bars already read.

**HUD preset** (`temporary_hud.set_top_down`, set by `main.gd` every frame from the view mode):
- **Compass:** the heading strip is hidden, because the top-down camera never turns and the strip would be frozen. The objective pointer (ship direction and distance) stays. It also now appears straight after a respawn into top-down; before, it waited for a level camera heading that top-down never provides.
- **Minimap:** compact (132 instead of 180 at 1× scale), and the profession card moves up under it.
- **Minimap orientation (bug fix):** the minimap is north-up with +X to the right, while the top-down camera shows world +Z at the top and +X to the left — a 180° turn. In top-down the minimap now turns to match the screen. The player arrow follows body facing (`facing_bearing()`), and guardian click-to-focus maps through the same turn.
- **Unchanged:** the vitals card (bottom left), hotbar (bottom centre) and action keys (bottom right) already matched the proposal. The centre reticle already follows the cursor in top-down.

**Evidence:** `topdown-rings-ffa.png`, `topdown-rings-activity.png`, `topdown-hud.png`, `topdown-map-zoom.png`; third-person HUD unchanged in `follow-hud.png`. `check_top_down_view` now also covers:
- side colours in free-for-all, activity and ceasefire;
- no ring for dead monsters;
- rings hidden outside top-down;
- the compact minimap and profession-card layout;
- minimap orientation in both modes;
- bearing conventions.

The full suite gives 55 pass and the same four failures as before.

### 5.7 Ground detail and top-down cover fade (PD-ENV-002/003/004, PD-TD-002)

- **Shoreline** (`arena_terrain.gd`, `_shore`): each ground tile next to water (including the perimeter canal) gets three pieces:
  - a wet darker band on the ground;
  - a stone bank lip that hides the hard vertical cut down to the waterline;
  - a thin glowing foam line on the water.
  These are visual only: tile codes and collision are unchanged.
- **Cell contact shadows** (`temporary_view.gd`, `_ground_cell_contact`):
  - Every runtime map cell (crate, brick, grass, tree, iron) gets a soft square contact shadow, so props sit on the ground in both renderers and from straight above.
  - The shadow is a child of the cell, so it leaves when the cell is destroyed.
- **Grass cells** (`_voxel_bush`): the flat teal shards are replaced with a stepped voxel bush in the same teal palette, with darker leaves low, lighter on top, and upright blade tips.
  - It keeps the catalogued 0.4 m height and a full-tile footprint, so cover, collision and projectile blocking are unchanged.
  - The `cell_grass` model stays in the catalogue.
- **Ground tufts** (`_tufts`): seeded voxel grass clumps on about a third of open turf tiles. A few have a flower.
  - There are none next to walls or shores.
  - Tufts and shore pieces render in their own batch with no shadow casting.
- **Cover fade** (`_fade_top_down_canopies`, `top_down_occluded_points`):
  - In top-down, tree crowns near any player or monster turn see-through, not only near the local player.
  - The lander turns see-through while anyone stands under its hull.
  - Only nodes whose state changes are touched each frame.

**Cost** (1080p, RTX 4070 Ti, Forward+): turning the new ground detail on and off under identical conditions costs 0.03 ms in top-down and 0.18 ms in third-person. With the game client closed, the totals are 2.09 ms (top-down) and 2.70 ms (third-person) mean.

**Evidence:**
- `topdown-bush3.png`, `follow-bush3.png`, `bush-compare3.png` (old grass cell above, new below);
- `topdown-contactdbg.png` (contact shadows tinted red for the check);
- `topdown-shipfade.png` (lander faded over a soldier);
- `check_top_down_view` now also covers crown fade over another player, restoring the crown when that player leaves, and restoring it on leaving top-down.

The full suite gives 55 pass and the same four failures as before.

### 5.8 Ground decals (PD-ENV-001)

- **Art:** `ground_decals.gd` generates the decal art in code from fixed seeds, so there's no imported art and no Meshy spend.
  - Generated rather than modelled because they're flat pixel-art textures, which Meshy (a 3D generator) is a poor fit for.
  - The atlas is 4 × 4 cells of 32 px, one cell per metre of ground: chunky pixels on the voxel grid.
  - 12 kinds: three cracks, two puddles with neon reflection glints, a worn lane dash, a drain cover, two rubble scatters, a stepped burn, cherry petals and moss.
- **Placement** (`arena_terrain.gd`, `_ground_marks`): by rule, not per-tile noise, and seeded per tile so every client sees the same marks.
  - **Wall feet:** cracks 26%, rubble 18%.
  - **Waterline:** puddles 12%, moss 18%.
  - **Streets:**
    - dashed amber centre line on the seam between the two lanes, never inside junctions;
    - drain covers 3%, cracks 6%, puddles 4%, burns 2%.
  - **Open turf:** sparse cracks, rubble, petals, moss and burns (15% in total).
  - Rotation is in 90° steps only, so pixels stay on the grid.
- **Rendering** (`ground_decal.gdshader`):
  - The marks are flat lit quads, one batch per terrain chunk, with no shadows and no depth writes. They darken in shadow and fog like the ground.
  - Puddles get low roughness, and their reflection pixels glow faintly.
  - The quads work in both Forward+ and the Compatibility fallback; Godot's Decal node is not supported in Compatibility.
- **Evidence:**
  - `topdown-marks3.png`, `first-marks2.png`, `follow-marks1.png`;
  - `topdown-marks-compat.png` (Compatibility fallback).
- **Test:** the new `check_ground_marks` covers:
  - every atlas kind drawn, with no bleed into the cell border;
  - marks only on ground tiles;
  - lane dashes present and never in junctions;
  - identical placement across builds;
  - all 12 kinds used;
  - no shadow casting.
- **Suite:** 56 pass, including the new check, and the same four failures as before.

### 5.9 Contact shadows for activity structures (PD-ENV-002, closing item)

- **Coverage:**
  - Built activity structures now sit on the same soft square contact shadow as map cells, sized to their footprint (2× for the defence gun and armour-piercing cannon).
  - Stacked structures get the shadow at their own base level.
  - Holographic blueprints get none.
- **Structural fix:**
  - Contact shadows, including the cell shadows from §5.7, moved out from under the props into one `ContactShadows` container.
  - Each shadow is keyed by its owner. It is removed when a structure is retired, dismantled or swapped from blueprint to built, and pruned when a cell goes.
  - This keeps shadow quads out of anything that walks a prop's meshes: hit flashes, crown fades, and the break-apart effect that turns every mesh of a destroyed structure into a falling block.
- **Evidence:** `topdown-structs.png`, `follow-structs.png`. The render script now takes `PIXELGAME_REVIEW_STRUCTURES=1`.
- **Test:** the new `check_contact_shadows` covers:
  - a shadow for cells and built structures;
  - the 2×2 shadow size and centring;
  - no shadow on blueprints;
  - shadows never parented under the prop;
  - shadows removed with their props.
- **Suite:** 57 pass, and the same four failures as before.

## 6. Acceptance criteria

**First-person:** no broken or clipping geometry in the lower third at any weapon; centre 10% of the screen unobstructed at hip; muzzle flash, recoil and reload readable on every weapon.
**Third-person:** avatar silhouette readable against every ground material; camera never clips walls (existing `_follow_camera_fraction`); weapon in hand in every state.
**Top-down:** camera forward exactly (0, −1, 0) (automated); local player, remote players and monsters identifiable within 300 ms at 1080p; facing readable; no actor fully hidden by geometry; HUD does not cover the 60% centre region.
**Shared:** same palette, materials and VFX in all views; no regression in the client check suite; frame time at 1080p on the minimum spec within the budget in `17-…ROADMAP.md`.

### 5.4 Renderer switch to Forward+ (PD-REN-001)
Decided 2026-12-03: the minimum hardware allows Vulkan/D3D12.
- **`project.godot`:** `rendering_method="forward_plus"` (Mobile on mobile), `rendering_device/fallback_to_opengl3=true`, MSAA 4× (crisp on voxel edges, no TAA smear on pixel textures), 8192 directional shadow atlas, soft shadow filter quality 3, SSAO quality 2, SSIL quality 1.
- **Colour space (the main retune):** under Forward+ the scene first rendered washed out (`follow-fplus1.png`). Cause: per-instance and vertex colours are authored as sRGB hex and Forward+ lights in linear space, while Compatibility had used them as-is. Fixed at the source, not with exposure hacks:
  - `presentation/authored_color.gdshaderinc` converts sRGB→linear except under `RENDERER_COMPATIBILITY`; used by `voxel_terrain`, `dragon_flame` and `neon_sign`.
  - The six vertex-coloured `StandardMaterial3D`s (activity ground marks, terrain lights, melee trail, neon motes, spawn preview, voxel paint) set `vertex_color_is_srgb` outside Compatibility.
  - `source_color` uniforms and imported GLB textures were already correct.
- **Environment** (`temporary_view.gd`, `_tune_for_renderer`, Forward+ only): SSAO (radius 1.1, intensity 2.2), SSIL (radius 3.5, intensity 0.75), ambient 0.38→0.30, glow HDR threshold 0.85 so only emissive paint blooms, contrast 1.06 / saturation 1.08, sun PSSM 4 splits with 64 m distance (the top-down camera is 24 m up), soft sun angle 0.6°.
- **Fallback:** the Compatibility tuning is untouched and applies automatically on GPUs without Vulkan/D3D12 (`follow-compat-fallback.png` matches the earlier look).
- **Evidence:** `first-fplus3.png`, `follow-fplus2.png`, `topdown-fplus3.png`.
- **Frame time** (`PIXELGAME_REVIEW_FRAMES=300`, 1920×1080, vsync off, RTX 4070 Ti, centre of the fixed map):

| View | Compatibility mean / p95 | Forward+ mean / p95 |
| --- | --- | --- |
| Third-person | 3.08 / 4.38 ms | 4.07 / 5.11 ms |
| Top-down | 1.96 / 3.03 ms | 3.39 / 4.60 ms |

  A low-end GPU (e.g. GTX 1050-class or an integrated GPU) has not been measured. If one misses the frame budget, the first things to scale down are SSIL, then SSAO quality, then MSAA.
- **Regression:** full client suite after the switch: 55 pass (including `check_top_down_view`); the only failures are the four pre-existing ones listed in §5.3. Note that the suite runs headless, so it checks logic, not rendering; rendering was checked with the renders above.

### 5.5 First-person hands and hip pose (PD-FP-001, PD-FP-002)
**Diagnosis.** New review options isolate the artefact: `PIXELGAME_REVIEW_HIDE=weapon|body` and `PIXELGAME_REVIEW_INSPECT=side|front|close` (the first-person rig stays live, rendered from an outside camera).
- The "torn, pale shard" was the character's own **forearm and hand**, a few centimetres in front of the lens. The gun was held at eye height directly under the camera (a permanent aim-down-sights), so the forearm filled the bottom of the frame, clipped and end-on (`first-noweapon.png` shows it with the gun hidden).
- The stretched chibi arms (`ARM_REACH` 1.35) could not reach the grip from that pose. The IK clamps to arm length, so the hands stopped at the **stock's butt plate** instead of the pistol grip (`first-inspect-close.png`). The guns' own alignment is correct: their origins sit at 30–40% of their length, on the pistol grip.
- The skins' rest hands are open, so the fingers splayed out through the receiver as peach spikes.

**Changes**
- **Hip pose** (`temporary_view.gd`): `FULL_BODY_RIG_SHOULDER` (0.15, −0.30, 0.03) → (0.21, −0.30, 0.06) with turn (106°, 3°, −6°). The gun rides in the lower right with its muzzle converging on the crosshair, close enough to the body for the hand to close on the pistol grip. Melee keeps its tuned position and turn (`_place_rig_shoulder`).
- **Per-gun first-person scale:** pistols 1.35 → 1.12; gatling 0.52 → 0.82 (it was shrunk to keep its drum off the old centred crosshair).
- **Grip** (`first_person_body_ik.gd`): index, middle, ring and pinky curl into a grip (set from the rest pose every frame, never compounded, and reset when first-person ends). The thumb stays straight along the receiver.
- **Upper sleeves:** shoulder and upper-arm triangles are stripped from the local first-person mesh along with the head, so a sleeve can never fill the lens at any look angle.
- **Shadow:** a shadow-only twin of the full body now casts the local player's shadow, so it has a head and arms again. Before this pass the first-person shadow was headless.
- **Aim is unchanged:** `shot_solution` already fires from the muzzle toward the camera's sight target, so moving the gun does not move hits.

**Evidence:** `fp-weapons-sheet.png` (first pass) and `fp-weapons-sheet2.png` (shipped) show all 12 weapons at 1080p-equivalent framing; `first-final-rifle.png`, `first-thumb0.png` (shotgun); third-person unchanged in `follow-fpfix.png`.

**Support hand (follow-up):** the left hand now closes on the handguard of every two-handed gun. `first_person_body_ik.gd` measures each held weapon once (bounds in grip space) and targets 42% of its forward length, just under the barrel line. Only in the local first-person body, the left arm stretches just enough to reach (1.35×–2.3× bone offsets). Its upper arm is already trimmed from the first-person mesh, so the player sees only a forearm reaching in from the lower left. The palm turns up under the handguard with the fingers wrapping across it. Pistols get a cupped two-hand hold at the grip. Knife and hammer are unchanged. Remote players and third-person keep normal arm lengths; the local shadow twin shares the skeleton, so the first-person shadow shows the longer arm. Remodelling the character was not needed. Evidence: `fp-lefthand-sheet.png` (12 weapons), `first-lh2-left.png` (outside view of the grip), `follow-lh-check.png` (third-person unchanged).
- **Regression:** full client suite: 55 pass, including `check_first_person_head`, `check_player_presentation`, `check_weapon_mount_transition`, `check_combat_render_clearance` and `check_melee_presentation`. Only the four failures listed in §5.3 remain, all present before this work.
