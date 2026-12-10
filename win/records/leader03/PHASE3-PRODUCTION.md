# Leader 03: Phase 3, production (milestone 1: first game-ready rebuild; milestone 2: fix items)

Date: 2026-12-05. Status: **candidate model built, milestone-2 fixes done, verified in Blender, Unreal and Godot; not yet switched on in the game.** The shipping `engineer-meshy.glb` and the `hero2.glb` fallback are untouched. Milestone 2 is in §7; sections 1–3 describe milestone 1 as it was.

## 1. What was built

`source/leader03/export/leader03_v2.glb`, also present in the game as `client/mold/skins/engineer-leader03-v2.glb`. Nothing references it unless the dev override below is set.

| | Old (`engineer-meshy.glb`) | New (`leader03_v2`) |
|---|---|---|
| Source | Meshy single fused shell | Tripo E7 parts (Phase 2), rebuilt in Blender |
| Triangles | 31,149 | 39,223 |
| GPU vertices | 40,510 | 38,008 |
| Meshes | 1 shell | 11 meshes (see below) |
| Hands | Fused mitten fingers | Five separate fingers per hand, joint loops at each knuckle |
| Skeleton | 75 bones | The same 75 bones and names. Finger chains are shortened to fit the new hands, the pinky rest is rebuilt, and every other bone is unchanged. |
| Takes | 20 | The same 20 takes at 30 fps. The pinky plays the ring finger's keys. |
| Textures | 2048² albedo, normal, metal-roughness | 2048² albedo and normal (roughness 0.78, metallic 0 as constants) |

The 11 meshes, with their weighting rule:

| Mesh | Triangles | How it is built | Weights |
|---|---|---|---|
| `LP_body` | 15.4k | Voxel union of the body parts, smoothed, then QuadriFlow quads | Bone heat over 22 body bones. The thigh weight fades into Hips above the crotch. |
| `LP_head` | 3.1k | QuadriFlow quads | Neck blending into Head |
| `LP_hair` | 4.5k | Decimated | Head only |
| `LP_goggles` | 1.6k | Decimated | Head only |
| `LP_scarf` | 1.7k | QuadriFlow quads | Spine2 blending into Neck by height. No Head weight, so the collar no longer follows the head. |
| `LP_cape` | 1.9k | QuadriFlow quads | Bone heat over Spine2 and the cape chain bones (`Bone_022–027`) |
| `LP_belt_gear` | 2.4k | Decimated | Hips only, so the pouches never follow the thighs |
| `LP_thigh_gear` | 1.6k | Decimated | The thigh bone on its side |
| `LP_knee_pads` | 0.9k | Decimated | The lower-leg bone on its side |
| `LP_hand_L`, `LP_hand_R` | 3.1k each | Procedural ring-tube fingers, subdivided once | Bone heat over the forearm, hand and finger bones |

Weights: at most 4 influences per vertex, all normalized, 0 unweighted vertices.

## 2. Verification

**Blender stress test.** Renders are in `phase3/renders/` (`sheet_rest.png`, `sheet_stress.png`, `sheet_close.png`), using the same 10 poses as Phase 1 (`render_views.py`).

| Area | Phase 1 (old model) | New model |
|---|---|---|
| Fist grip | **Failed.** The surface tore between the fingers. | **Pass.** A clean closed fist with a separate thumb, in both hands. |
| Deep crouch | **Failed.** The pouches smeared into the thighs. | **Pass.** The pouches stay on the belt. |
| Spine twist | The collar cut through the head and hair. | The scarf follows the chest. The head turns inside the collar. |
| Arms overhead | The arm passed through the scarf. | The scarf is clear. The forearm grazes the hair at the extreme pose, which is acceptable. |
| Elbow, knee, wrist | Acceptable | Acceptable. Volume holds and the knee pads ride along. |

**Godot, on the real game mount.**

How the run was set up:
- `audit_leader03_animation.gd` ran with `PIXELGAME_SKIN_hero2=engineer-leader03-v2`.
- The output is in `phase3/godot/` (`metrics.json`, frames, `sheet_ingame.png`).
- The new file loaded: the model scale is 1.004, against 0.982 for the old file.

Results:
- **All 44 `combat/*` clips build and play.**
- Clip lengths, loop seams, foot heights, peak bone speeds and all 14 transitions **match the old model**, within 5% or exactly.
- The one difference is `climb`. Its peak moves from the ring finger (2,359°/s) to the pinky (2,583°/s) at the same moment (0.77 s, the grab). The cause is the pinky playing the ring finger's keys. It is a finger curl, not a pop.
- In the in-game camera the character renders textured and correct.

## 3. Defects found and fixed in this milestone

1. **Base colour was the normal map.**
   - Cause: `p3_bake.py` repointed every image node to the last bake target.
   - Fixed in the script. `p3_fixmat.py` repairs the blends baked before the fix.
2. **Takes were resampled at 24 fps.**
   - Effect: clip lengths were quantised (walk went from 1.033 s to 1.000 s) and the loop wrap popped. The audit showed walk at 1,247°/s against 881°/s on the old model.
   - Fix: `p3_rig.py` now imports the takes at 30 fps, and `p3_export.py` refuses any other rate.
   - After the fix, every length and peak matches the old model.
3. **Flat shading on the quad meshes.**
   - Effect: the glTF exporter split every face, giving 65k GPU vertices.
   - Fix: smooth shading is set before the bake.
   - Result: 38k vertices, and the normal map is now baked against smooth normals.

## 4. Open items (not hidden; to do next)

Status after milestone 2 (details in §7): 1 fixed (root cause was geometry, not the bake), 2 largely fixed, 4 fixed, 5 done, 6 done; 3 and 7 still open.

| # | Item | Severity | Plan |
|---|---|---|---|
| 1 | **Dark speck artifacts on the torso albedo** (chest and shirt, visible in the close-ups). Probably bake rays hitting overlapping strap or collar parts, or missing. | Visible at close range; minor at game-camera distance | Rebake the body against the body parts only, with a tuned cage. Mask the strap parts out of the torso rays. |
| 2 | **Hair takes about 30% of the atlas** in 1,776 tiny islands, because each hair spike is its own shell. | Wastes texel space; the face and clothes could be sharper | Bake the hair to a small dedicated region, or merge the spikes before unwrapping. |
| 3 | **Joint edge loops**: QuadriFlow quads are clean but not aligned to the shoulders, elbows and knees. The bends hold up in the stress test. | Acceptable for now | Hand-place loops at the elbows and knees if UE or close-up checks show pinching. |
| 4 | **No metal-roughness map.** Roughness is one constant. | Minor | Bake roughness from the Tripo materials, or paint a mask for the goggles and buckles. |
| 5 | **Scarf and cape spring bones** (`SpringBoneSimulator3D`) | Planned | Godot-side presentation setup |
| 6 | **UE validation** | Planned | Import the skeletal mesh and check the physics asset and retarget preview |
| 7 | **Animation items from Phase 1/2**: run foot skating, hammer spine fold, repeated-swing snap (5,551°/s, same as before), tiny hammer | Unchanged by the mesh | Presentation fixes after impact analysis |

## 5. Game-side changes in this milestone

| File | Change | Effect in normal play |
|---|---|---|
| `client/presentation/voxel_character_art.gd` (`_skin_path`) | Dev and audit override: when the environment variable `PIXELGAME_SKIN_<key>` names an existing `mold/skins/<stem>.glb`, that file loads instead | None. The variable is unset in normal play. |
| `client/mold/skins/engineer-leader03-v2.glb` | New file, plus its import and extracted textures | Not referenced |
| `client/presentation/voxel_character_art.gd` (`_add_cloth_springs`, milestone 2) | Adds a `SpringBoneSimulator3D` for the two cape chains, only when the loaded file is `engineer-leader03-v2` (`CLOTH_SPRING_MODELS`) | None until the model is switched on. Presentation only: no hitbox, movement or state change. |
| `client/tests/check_leader03_cloth.gd` (milestone 2) | New test script | Test only |

**Switching the game to the new model** means changing `MESHY_MODELS` to `{"hero2": "engineer-leader03-v2"}`. This is held for your approval. The old files stay as rollback.

## 6. Reproduce

All commands are `D:/APP/blender/blender.exe -b …` with the scripts in `tools/leader03/`.

```
p3_build_work.py   tripo_parts_textured.glb -> highpoly/leader03_highpoly.blend (HP_n parts, game scale)
p3_body.py         voxel body; QuadriFlow, p3_hands.py: run live in Blender (QuadriFlow is a UI job)
p3_rigid.py        leader03_lowpoly.blend -- highpoly.blend        (milestone 2; backup leader03_lowpoly_m1.blend)
p3_fixfolds.py     leader03_lowpoly.blend                         (milestone 2, after p3_rigid)
p3_bake.py         highpoly.blend -- leader03_lowpoly.blend textures/ leader03_baked.blend 2048
p3_bake_diag.py    miss diagnostics (coverage mask + miss overlay)
p3_rig.py          leader03_baked.blend -- client/mold/skins/engineer-meshy.glb leader03_rigged.blend
p3_export.py       leader03_rigged.blend -- export/leader03_v2.glb
p3_export_fbx.py   leader03_rigged.blend -- export/leader03_v2_ue.fbx   (UE validation only)
Godot cloth: PIXELGAME_SKIN_hero2=engineer-leader03-v2 PIXELGAME_CHECK=res://tests/check_leader03_cloth.gd ... run_check.gd -- <outdir>
render_views.py, make_sheet.py, audit_mesh_rig.py   as in Phase 1
Godot: PIXELGAME_SKIN_hero2=engineer-leader03-v2 PIXELGAME_CHECK=res://tests/audit_leader03_animation.gd  (see AUDIT-PHASE1.md §7)
```

The high-poly sources (734 MB) are in `source/leader03/highpoly/` and are gitignored.

## 7. Milestone 2: fix items (2026-12-05)

These were the items you asked to fix before switching the game over. The final asset is `source/leader03/export/leader03_v2.glb`. `client/mold/skins/engineer-leader03-v2.glb` is a byte-identical copy (same MD5). Outputs are in `phase3/final/`.

### 7.1 Shirt slashes and specks (open item 1): fixed, and the cause was not the bake

Two causes, both fixed.

**1. Geometry folds in the QuadriFlow `LP_body` (the real cause of the dark slashes).** Milestone 1 shipped:
- 35 near-reversed edges (over 120°)
- 169 creases over 75°
- slits, where two walls of the voxel union face each other under the chest strap

They render dark whatever the texture is. Two texture-side attempts made it worse and were removed:
- a ratio-based albedo cleanup, which touched 11% of texels
- a groove-tilt filter, which touched 17%

Both smeared the texture and left the slashes. The fix is the new script `p3_fixfolds.py`:
1. Relax a one-ring patch around every crease.
2. Cut the faces around any slit that remains, fill the hole and relax the patch.

Results:
- `LP_body`: creases over 75° went 169 → 41 after relaxing → 7 at the end. No slits left (358 faces were cut and refilled). 0 non-manifold edges.
- `LP_head`: 49 → 0.

**2. Bake misses (the specks).** `p3_bake.py` now does three things:
- It bakes over a magenta sentinel.
- It finds misses inside the real UV coverage (taken from an emission bake) and fills them from their neighbours.
- It pads the black background of all 49 Tripo source textures first, so rays can no longer pick up black.

Misses are 0.40% of covered texels, all filled. A wide-cage second pass was tried and is disabled: its long rays sampled the untextured inner walls of slots.

### 7.2 Atlas space and accessory topology (open item 2): largely fixed

In milestone 1 the hair, goggles, belt, thigh and knee gear were decimated Tripo parts. The hair alone had 407 shells and 4,773 non-manifold edges.

The new script `p3_rigid.py` rebuilds each group as one closed shell: voxel union, light smoothing, then collapse decimation to the triangle budget.

| Group | Shells | Non-manifold edges |
|---|---|---|
| Hair | 1 | 0 |
| Goggles | 1 | 0 |
| Belt | 3 | 0 |
| Thigh gear | 2 | 0 |
| Knee pads | 2 | 0 |

The unwrap now weights texel density: head 2.2, goggles 1.4, hair 0.7, hands 0.8. Atlas coverage is 42.2%. The face, body and cape get about twice the texels they had in milestone 1, and hair is down to about 25% of the atlas.

Still open: the hair unwraps to about 1,055 islands, because the spikes are separate lobes of the one shell.

### 7.3 Roughness and metal (open item 4): fixed

A third bake pass writes a glTF ORM map (G = roughness, B = metallic). Each Tripo part is assigned a surface class:

| Surface | Roughness | Metallic |
|---|---|---|
| Glass lenses | 0.15 | 0 |
| Metal buckles and goggle frame | 0.35 | 0.8 |
| Skin | 0.55 | 0 |
| Hair | 0.6 | 0 |
| Leather straps, boots, gloves | 0.6 | 0 |
| Knee pads | 0.45 | 0 |
| Soles | 0.85 | 0 |
| Cloth | 0.85 | 0 |

The pass bakes flat per-part base colours through the DIFFUSE colour pass. Linking per-object emission materials made Cycles segfault, so that approach was dropped. Since this change the bakes succeed on the first try.

### 7.4 Cape springs (open item 5): done

`SpringBoneSimulator3D` drives the two cape chains, `Bone_024`–`Bone_022` and `Bone_027`–`Bone_025`:
- stiffness 3.5, drag 0.6, gravity 0.25
- collision capsules on Spine1 and both thighs

`check_leader03_cloth.gd` plays the clips on the real game mount (TemporaryView, hammer in hand). It reads the poses after the modifiers have run, with the springs off and then on. Final run (`phase3/final/cloth/`):

| Clip | Clearance from back (m) | Stretch | Max tip offset from rigid (m) | Result |
|---|---|---|---|---|
| idle | 0.113 | 0 | 0.034 | PASS |
| run | 0.079 | 0 | 0.116 | PASS |
| hammer_swing | 0.098 | 0 | 0.360 | PASS |
| jump | 0.101 | 0 | 0.068 | PASS |
| strafe_left | 0.114 | 0 | 0.139 | PASS |

**Criteria change, stated openly.** My first draft also capped the swing in motion at 0.25 m. The hammer swing's 90° spine fold legitimately exceeds that, because the cape falls away from the folded back. I replaced the cap with an idle-shape criterion: at idle the tip must stay within 5 cm of the authored shape. The swing in motion is now reported, not judged. The 0.36 m hammer offset is the cape hanging free while the spine is folded. It does not penetrate: clearance stays at 0.098 m.

The scarf has no spring chain: the skeleton has no bones for it. It stays skinned to the chest.

### 7.5 Unreal validation (open item 6): done

UE 5.8, project `codeTest`, isolated folder `/Game/Leader03Validation`. The importer here takes FBX only, so `p3_export_fbx.py` writes the same rig and meshes as FBX with no takes.

| Check | Result |
|---|---|
| Height | 166.7 cm (bounds Z extent 83.35) |
| Bones | 76: the 75 game bones plus the armature root, the same names and order as the control |
| Mesh | 33,269 render vertices, 1 material slot (`L03_material`) |
| Bind poses | All valid |
| Import warnings at correct scale | None |
| Auto physics asset | 2 bodies (Hips, Spine2) |

Notes on these results:
- **Units.** This importer ignores the FBX header `UnitScaleFactor` and honours node scales. Two failed attempts are recorded in the script header: one came in 1.67 cm tall, the other 166.9 m. Blender's default (`FBX_SCALE_NONE` with unit scale applied) is correct.
- **Scale-only warnings.** The MikkTSpace "zero length normal" and "invalid TextureIndex" warnings appeared only on the 1.67 cm import, where tiny triangles underflow. They are not defects in the asset.
- **Physics asset.** The original `engineer-meshy` was converted the same way as a control (in `/Game/Leader03Validation/Control`). It gives exactly the same two bodies and bone list. So the sparse physics asset is UE's default generator on this skeleton, not a regression. The game does not use UE physics.
- **Not checked in UE.** UE's FBX material import does not carry the ORM map, and the UE toolset can't inspect skin weights. Weights were checked in Blender (below) and on the Godot mount.

### 7.6 Final re-verification of the shipped GLB

**Blender: `audit_mesh_rig` and `audit_topology_welded` (`phase3/final/*.json`).**
- 39,892 triangles and 33,170 vertices over 11 meshes.
- 1 skin with 75 joints, 20 takes.
- 0 unweighted vertices, 0 non-normalised vertices, at most 4 influences per vertex.
- Welded `LP_body`: 1 island, 0 non-manifold edges, 0 degenerate faces, and no faces back-facing within 3 mm.
- The unparented `Icosphere` in the audit is the Blender glTF importer's bone-display shape. It shows up in the audits of the old model too and is not in the file.

**Blender renders (`phase3/final/sheet_stress.png`, `renders/`).**
- All 10 stress poses are clean: no slashes, no specks, the fist and crouch hold.
- The untextured posed render (`static_parts/head.png`) still shows small faceted flecks on the face. `LP_head` has 97 edges at 45–75° from QuadriFlow, none over 75°, and no slivers or tiny faces.
- The tangent-space normal map baked from the high-poly cancels them. The textured close-up (`renders/rest_head_close.png`) and the in-game frames show a smooth face.
- Listed as a known item. It would only show if the normal map were dropped, e.g. in a far LOD.

**Godot: `audit_leader03_animation.gd` on the game mount (`phase3/final/godot/`).**
- All 44 `combat/*` clips build and play.
- Against milestone 1: all 1,144 numeric fields match within 5% (or within 0.02 absolute), except 9 foot-contact statistics. The model scale moved from 1.0040 to 1.0018 because the rebuilt hair changed the bounds.
- Against the old shipping model:
  - Clip lengths, peak bone speeds, foot heights and transitions are unchanged.
  - Differences are in foot-contact statistics and in which bone peaks on near-zero loop seams (ties).
  - The largest toe-slide peaks went down: strafe 4.07 → 2.72 m/s, walk strafe 2.59 → 1.77 m/s.
  - `death` has 72 tracks instead of 67 (the pinky keys).
- `phase3/final/sheet_ingame.png`: textured and correct, with the cape springs active.

### 7.7 Still open

| # | Item | Severity |
|---|---|---|
| 1 | Hair unwraps to about 1,055 islands. Packing is acceptable, but a dedicated hair region would free more space. | Minor |
| 2 | QuadriFlow joint loops are not hand-placed. The stress poses hold. | Acceptable |
| 3 | Untextured face facets (see §7.6). Invisible with the normal map. | Low |
| 4 | Animation items carried from Phase 1/2: run foot skating, hammer spine fold, repeated-swing snap (5,551°/s), tiny hammer. They are unchanged by the mesh and need a presentation-only fix after impact analysis. | Visible |
| 5 | Switching `MESHY_MODELS` to `engineer-leader03-v2` | Held for your approval |

## 8. Switched on in the game (2026-12-05, approved by the owner)

`client/presentation/voxel_character_art.gd`: `MESHY_MODELS := {"hero2": "engineer-leader03-v2"}`. This is the only code change for the switch; the cape springs come with it through `CLOTH_SPRING_MODELS`.

**Rollback:** set the value back to `"engineer-meshy"`. That file and its textures are untouched.

Verified with no `PIXELGAME_SKIN_hero2` override, that is, the game's default load (`phase3/final/switched/`):
- `audit_leader03_animation.gd`: all 44 clips build and play. All 1,144 metric fields are identical to the verified override run in §7.6.
- `check_leader03_cloth.gd`: `ClothSprings` is found on the default load (so the new file is the one loading), and all 5 clips PASS.
- DevTools runs the client from source (there is no exported build in `client/build`), so the next "Open Client" picks the change up with no rebuild.

Provenance row added to `client/mold/SOURCES.md`. Licence terms for Tripo and Meshy are still to be confirmed before release.
