# Leader 03: why the shoulders and abdomen are see-through (investigation, 2026-12-05)

Question from the owner: were the holes caused by (1) the AI source never having complete body geometry, or (2) later Blender operations? Answer measured, not guessed: **both, in that order.** The source had no body under the clothes. QuadriFlow retopology then opened the top of the torso shell much wider. The fold fix added a little more. The old Meshy model had neither problem.

## 1. Reproduced in Godot

Script: `client/tests/capture_leader03_closeups.gd`. It takes close-ups on the real game mount, with the rifle, from the sides, three-quarter back, and above the gun. Output is in `phase4/holes/close/` and `sheet_close_godot.png`.

- `jump_0.3_R_shoulder.png`: you see straight into the dark hollow of the arm and shoulder.
- `idle_0.3_L_shoulder.png`: you see the inside wall of the torso shell beside the neck.

Why earlier checks missed it:
- **Mesh audits.** Every mesh is closed and manifold, with 0 boundary edges. A closed but hollow thin shell passes those checks.
- **Blender renders.** The T-pose and stress renders hide the openings behind the scarf, head and arms.
- **The game camera.** It sits behind the character, so the openings are rarely in view.

## 2. What the defect is

The torso is not a solid body. It is a thin hollow shell, 1–4 cm thick, with nothing inside. The empty interior connects to the outside through openings: around the shoulders and neck, at the armpits, and between the jacket pieces.

The probe is `tools/leader03/p4_hollow_probe.py`. It sends lines through the torso and lists every surface they cross.

| Line | Final model | Tripo source parts |
|---|---|---|
| Across the chest (z=1.03) | wall 2.4 cm, **23 cm empty**, wall 4 cm | part 33: wall 0.9 cm, gap, wall 1.5 cm, **23 cm empty**, part 15 wall |
| Front to back, abdomen (z=0.88) | wall 4.5 cm, **20 cm empty**, wall 2 cm | part 24: wall 4 cm, **21 cm empty**, wall 1.5 cm |
| Upper arms, x 0.17–0.42 | solid | solid (parts 9, 33, 40) |

The second probe is `tools/leader03/p4_cavity_mouths.py`. It casts 4,000 rays from points inside the torso and counts how many leave without crossing the body surface.

| Stage | from chest | from abdomen | from upper chest (shoulder level) |
|---|---|---|---|
| Old shipping model `engineer-meshy.glb` | 0% (solid) | 0% (solid) | 0% (solid) |
| Tripo source parts (the BODY group, 31 parts) | 14.2% | 3.5% | 0% (inside a solid part) |
| After the 4 mm voxel union (`body_voxel.blend`) | 13.7% | 3.4% | 0% |
| After QuadriFlow at 7.5k faces (`leader03_lowpoly_m1.blend`) | **22.6%** | 5.7% | **58.6%** |
| After `p3_fixfolds.py`, shipped (`leader03_rigged.blend`) | **26.1%** | 5.6% | **61.8%** |

With every other mesh included as well (head, scarf, cape, belt and so on), these rays leave the whole character, meaning the background shows through:
- **Tripo source:** 1.1% from the chest and 1.1% from the abdomen, through gaps at the front.
- **Final:** 2.1% from the chest (sides and back) and 0.1% from the abdomen.

Cross-sections are in `phase4/holes/slices_stages.png`. Rows, top to bottom: old Meshy, Tripo, voxel, QuadriFlow, final. Columns: shoulders, chest, abdomen, then side cuts at x=0.15 and x=0. The Tripo row and every row after it show a ring, not a filled section. The fill is a rough scanline, so ignore the streaks.

## 3. Cause, by stage

1. **The AI source (Tripo, segmented into 49 parts) has no body under the clothes.**
   - The generator models only the visible outer surface.
   - Segmentation cuts that surface into closed thin shells: jacket panels, straps, sleeves.
   - The source parts have almost no open edges (5 boundary edges over 31 body parts), so each part is "closed". Together they still form a hollow costume.
   - That costume already has gaps between pieces: 1.1% of rays escape the whole character.
2. **The voxel union kept the hollowness exactly** (13.7% against 14.2%). Voxelising a shell gives a shell.
3. **QuadriFlow at 7,528 faces opened it up.**
   - Its median edge is about 18 mm.
   - Around the shoulders and collar, the shell walls are 9–24 mm thick, close to the edge length.
   - Where a wall is thinner than an edge, QuadriFlow cannot keep both sides and merges or drops the wall.
   - Result: the top of the torso, solid at shoulder level in the source, became an opening (0% → 58.6%), and the chest opening grew from 14% to 23%.
4. **`p3_fixfolds.py` widened it slightly** (22.6% → 26.1%, and 58.6% → 61.8%).
   - Its "slits" (two walls facing each other) were in fact the inner and outer walls of this hollow shell.
   - Cutting them and filling the holes moved the walls apart.
   - I diagnosed the slits as folds at the time. That diagnosis was incomplete.

**My process error.** I took the Tripo parts as complete geometry. My acceptance checks tested closed and manifold, never solid, and never looked at the model from the side or top in close-up in Godot. The new probes and the close-up capture are now part of the acceptance checks.

## 4. Related finding: shooting direction (sections 1–2 of the owner's notes)

`client/presentation/temporary_view.gd: shot_solution()` takes the muzzle position as the origin, then aims at the camera's sight target. It never uses the barrel orientation. Any time the posed barrel is off the sight line (a jump, the run tilt), the projectile leaves the muzzle at that angle.

The server (`server/src/slice.rs`, from line 2285) spreads pellets around that aim direction. The shotgun fires 6 pellets.

The fix changes:
- the client shot data: barrel direction from the `_weapon_muzzle` basis, with deviation allowed
- the server: spread centred on the barrel direction
- the tests

This is networking and gameplay code, so it is a separate work item from the model.
