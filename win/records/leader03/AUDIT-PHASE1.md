# Leader 03 (skin `hero2`) — Phase 1 asset audit

Date: 2026-12-05. Status: **Phase 1 complete (audit only). No game asset or game code was modified.**

## 0. Environment verified (actually exercised, not assumed)

| Tool | Result |
|---|---|
| Blender 5.2.0 LTS | Live MCP addon OK (protocol 18; Meshy + Tripo generators on). Headless CLI `D:/APP/blender/blender.exe -b` used for every measurement below, so the user's live Blender session was not touched. |
| Unreal Engine 5.8 | MCP reachable, project open (`/Game/Characters`, `/Game/FirstPerson`, ...). Toolsets present: SkeletalMesh, ControlRig, Sequencer + ControlRig keying, PhysicsAsset, Fab search/install. Not yet used for production. |
| Godot 4.7.2 | `win/tools/godot/editor/Godot_v4.7.2-stable_win64_console.exe`; audit script ran on the real game mount. |
| Meshy.ai (Chrome) | Logged in, workspace loads (Cloudflare check cleared by itself). Prior engineer generations visible. |
| Tripo3D (Chrome) | Logged in, 1375 credits shown. |
| Missing | No system Python with PIL, no ffmpeg. Blender's bundled Python is used for scripts. ffmpeg (for audit videos) will go under `D:/APP`. |

## 1. What Leader 03 is in the game

- `client/presentation/voxel_character_art.gd`: skin index 4 = `hero2`; `MESHY_MODELS` points it to `mold/skins/engineer-meshy.glb` (Meshy remodel). `mold/skins/hero2.glb` (Tripo, 10k tris, 4 takes) is the fallback.
- The game does **not** play the Meshy takes directly. `_author_clips` / `_add_meshy_takes` rebuild **44 `combat/*` clips** from the 20 raw takes at load time (windowing, retiming, softening toward idle, mirroring, armed-arm overlays, in-place conversion).
- Playback and blends are in `presentation/temporary_view.gd` (`_set_player_animation`, `_play_player_action_animation`; blend 0.12 into moves, 0.25 into idle, `ACTION_BLEND_IN` 0.12, `ACTION_BLEND_OUT` 0.2). Mover speed 2.5 m/s run, 1.5 m/s walk; gait rate clamped 0.75–1.25.
- The hammer is mounted by `TemporaryView.set_local_weapon("hammer")` on `mixamorig_RightHand`, with a −68° face turn for this rig.

## 2. Mesh (`engineer-meshy.glb`)

Measured with `tools/leader03/audit_mesh_rig.py` and `audit_topology_welded.py` (JSON in `records/leader03/audit/`).

| Metric | Value | Verdict |
|---|---|---|
| Triangles | 31,149 (100% tris, 0 quads) | Density is fine for a hero. Triangle-soup topology does not follow the joints. |
| Vertices | 40,510 raw / 15,578 welded | The raw count is glTF UV-seam splitting. |
| Separate parts | **1 welded shell** | Hair, goggles, scarf, back cape, belt, pouches, knee pads and body are **one fused surface**. |
| Non-manifold / boundary edges (welded) | 9 / 6 | Nearly watertight; minor. |
| Vertex valence | 5–9 dominant, up to 14 | Irregular auto-remesh; no edge loops around the shoulders, elbows or knees. |
| Faces with a back-facing face within 3 mm | 42 | Small internal overlap; minor. |
| Materials / textures | 1 baked material; 2048² albedo, normal and metal-roughness | Fine for the target. |
| Height | 1.67 m (game rescales to 1.67) | OK |

Visual turnaround (`audit/sheet_rest.png`): the model is a **close, high-quality match** to `source/Brown-Green Engineer Character Turnaround Sheet.png` in its silhouette, hair, goggles, scarf, chevron cape, pouches and knee pads. The visual identity is strong. **The appearance is not the problem; the structure is.**

## 3. Skeleton

- 75 bones: the full Mixamo body, including 4-segment fingers on all five digits, plus 10 extra Meshy "SmartRig" bones.
  - `Bone_022–024` / `Bone_025–027`: two 3-bone chains off `Spine2` that drive the scarf tail and back cape (verified from vertex regions).
  - `Bone_010–013`: four single bones off `Spine` that drive the belt pouches.
- Joint placement fits the anatomy well (hips 0.78 m, knees 0.47 m, wrists at the glove cuffs).
- No twist bones and no weapon or attachment socket bone; the hammer binds to `RightHand`.
- Fingers: the bones exist and are named correctly, but see §4.

## 4. Skinning and deformation stress test

Stress renders: `audit/sheet_stress.png` (10 poses × 3 views), close-ups in `audit/sheet_close.png`. Poses are driven by world-space aiming (`render_views.py`). A first pass using guessed local axes was discarded as invalid.

| Area | Finding |
|---|---|
| Weights, general | Max 4 influences, all normalized, 0 unweighted vertices. |
| Shoulders, arms overhead | Volume mostly holds. The upper arm and hair pass **through the scarf**, because the scarf is part of the body shell. |
| Elbows (130° bend) | Acceptable; slight pinch at the sleeve band. |
| Wrists | Acceptable at 70°. |
| **Fingers / fist grip** | **Fails.** The glove fingers are fused; curling the finger bones tears the surface into jagged slivers between the fingers. No usable grip pose without rebuilding the hands. |
| **Hips / deep crouch** | **Fails.** The front belt pouches are pulled by the thigh bones and smear into the legs. |
| Knees | Acceptable; the knee pads ride along. |
| Spine twist and bend | Head and hair cut through the scarf collar (fused geometry). |
| Weight leakage | 2,726 vertices weighted more than 0.25 to `Head` lie more than 25 cm from the head bone. Most are the oversized hair. Some also reach the scarf collar, which is why the collar follows the head. |

## 5. Animations (measured in Godot on the real game mount, hammer in hand)

Script: `client/tests/audit_leader03_animation.gd` (read-only). Metrics: `audit/godot/metrics.json`. Strips: `audit/anim_*.png`, `audit/anim_front_a.png`, about 460 frames.

| Clip / transition | Finding | Evidence |
|---|---|---|
| `run` (and `armed_run`) | **Foot skating.** Planted-foot speed is 4.46 m/s against a 2.5 m/s mover; the gait rate clamp of 0.75 cannot close the gap. `walk` matches: 1.38 vs 1.5 m/s. | metrics.json `feet` |
| `hammer_swing` | The **spine folds**: at the strike the head drops to hip height and the face is hidden. The held **hammer is very small** for a "heavy" swing. Peak finger speed 5,860°/s at contact. | anim_front_a row 1, anim_melee row 1 |
| Repeated hammer swings | `temporary_view.gd` restarts with `seek(0.0)` and **no blend**, so the strike pose snaps to the wind-up (10,537°/s on `LeftForeArm` in one frame). | transitions |
| `run`→`hammer_swing`, `idle`→`hammer_swing` | Peaks of 8,500–9,100°/s within 0.05 s, about 5× the steady run peak. Possibly a real snap; still to confirm with a local-rotation metric. | transitions |
| Every other transition | Peaks 690–3,100°/s at +0.05 s. **Unverified.** These may be inflated, because the metric uses global rotations and the toe-tips and fingers inherit whole-limb motion. | transitions |
| Loops (run, walk, strafes, diagonals, idle) | Loop seams ≤ 0.1°: clean. | seam_deg |
| `idle` | 16 s calm idle, peak 36°/s; stable. | |
| `death` | Reads correctly; the legs flip up as the body lands. Not yet checked frame by frame. | anim_front_a row 4 |
| `climb` | Foot bones dip 6 cm below the floor while in place; the mover lifts the body, so this is expected. | |
| `land`, `jump`, `fall` | Read correctly at strip resolution; foot minimum y ≥ −0.004. | |

## 6. Classification

**A. Needs reconstruction**
1. Fused single shell: the scarf, cape, pouches, hair and goggles must become separate meshes with their own weights and bones, or the clipping in §4 cannot be fixed properly.
2. Hands: rebuild with separated fingers (glove cuff plus five digits) and joint loops.
3. Joint topology at the shoulders, elbows, hips and knees: retopologize to quad loops. The current triangle soup cannot be weight-painted cleanly.
4. Pouch rigging: pouches follow the pelvis or belt, never the thighs.

**B. Fixable without reconstruction**
1. `run` stride versus speed mismatch (retime or select a matching jog take).
2. `hammer_swing` spine fold (reduce the spine contribution, or author a new swing).
3. Repeated-swing snap (needs a crossfade on restart; this is presentation code, and I will analyse the impact before touching it).
4. Hammer visual scale and grip alignment (weapon asset, Leader 03 only).

**C. Keep unchanged**
- The visual design and texture set; the Mixamo bone names (`mixamorig_*`, which the game code requires); the existing take names and `MESHY_TAKES` mapping contract; the loops, which are clean; idle, walk, land and fall.

**D. Unknown, needs experiments**
1. Whether the transition peaks in §5 are real snaps (switch the metric to local rotations and add a visual frame check).
2. Whether Meshy or Tripo can output this character already split into parts while keeping this visual fidelity (Phase 2).
3. Whether Meshy's animation library has a lower-speed jog and a better heavy two-hand swing.
4. Whether Godot can drive the scarf and cape chains with physics (SpringBone or SkeletonModifier) without changing gameplay.

## 7. Reproduce

```
blender -b --factory-startup --python tools/leader03/audit_mesh_rig.py -- <glb> <out.json>
blender -b --factory-startup --python tools/leader03/audit_topology_welded.py -- <glb> <out.json>
blender -b --factory-startup --python tools/leader03/render_views.py -- <glb> <outdir> turnaround|stress|close
set PIXELGAME_CHECK=res://tests/audit_leader03_animation.gd  (optional: PIXELGAME_AUDIT_CAM=front, PIXELGAME_AUDIT_CLIPS=a,b, PIXELGAME_AUDIT_NO_TR=1)
Godot_v4.7.2-stable_win64_console.exe --path client --script res://tests/run_check.gd -- <outdir> 8
```
