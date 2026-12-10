# Leader 03: Phase 2, controlled experiments

Date: 2026-12-05. Status: **experiments complete; Phase 3 direction proposed.** No game asset or game code changed. The only code edit is to the read-only audit test, `client/tests/audit_leader03_animation.gd` (transition measurement fix). All outputs are under `records/leader03/phase2/`.

Input for every generator: the user's own turnaround sheet `source/Brown-Green Engineer Character Turnaround Sheet.png`, cropped with `tools/leader03/crop.py` into `phase2/input/front.png`, `side.png` and `back.png`. The generators do not use any third-party art.

## 1. Experiments run

| # | Route | What was done | Measured result |
|---|---|---|---|
| E1 | **Blender only: split the current model** (`separation_test.py`) | Split the fused shell by the existing scarf, cape (`Bone_022–027`) and pouch (`Bone_010–013`) weight regions | Scarf and cape: 1,344 faces, **4.0 m of open cut** in 5 loops. Pouches: 1,045 faces, **4.7 m of open cut** in 6 loops. There is no body surface under either, so every cut leaves a hole that must be modelled and texture-painted by hand. The weights also do not trace the part edges (the scarf collar is weighted to Head and Neck). Feasible, but most of the work is hand-filling and hand-painting. |
| E2 | **Meshy image-to-3D, A-pose** (API through the Blender add-on; 30 credits) | Front view, `pose_mode=a-pose` | Visually faithful to the sheet: A-pose, gloves with thumbs, pouches, scarf, cape, knee pads, cleaner hair. **1 fused shell**, 1.97 M triangles, 1.30 m tall. Same structural problem as today's model. `phase2/meshy_apose.glb` |
| E3 | **Meshy remesh, quad, 30k** | E2 → `/remesh`, `topology=quad` | 29k quads (58k triangles in GLB). **Still 1 island.** The automatic quad flow does not follow the joints. `phase2/meshy_apose_quad30k.glb` |
| E4 | **Meshy API auto-rig** | E3 → `/rigging`, `height_meters=1.67` | **24 bones**, no finger bones, non-Mixamo names (`Spine01`, `neck`, `headfront`), no scarf or cape chains. A regression from the current 75-bone rig. Comes with walking and running takes. `phase2/meshy_apose_rigged.glb` |
| E5 | **Tripo multi-view + Generate in Parts (Detailed)** (web studio, free trial) | Front, left and back views | **48 separate parts**: scarf, back cape, goggles (strap and both lenses), belt, chest strap, every pouch, knee pads, shin bands, boots, gloves and sleeves are each their own object. Hair is split down the middle into two parts, which need merging. 4.9 M triangles, untextured (parts mode disables texture). Parts are **open cuts** of one surface: scarf 1.37 m of open boundary, torso 1.16 m, head and hair 2.37 m (at the generator's 1 m height). `phase2/tripo_parts_detailed.glb` |
| E6 | **Tripo Part completion** | E5 → generative part completion ("completes all parts into clean, closed meshes") | **Every part checked is closed.** Scarf, cape, torso, upper arm, pouch, forearm, head and belt each have **0 boundary and 0 non-manifold edges**. With the cape removed, the back torso underneath is a complete surface. 5.17 M triangles. Part numbers are reassigned by completion, so mapping parts by number from E5 is wrong; map them by position. **Hands are still one block per hand** with fused fingers and only the thumb separate. `phase2/tripo_parts_completed.glb`, renders in `phase2/renders_tripo_completed*/` |
| E7 | **Tripo texture on the completed parts** | E6 → texture from the front, left and back sheet views, 4K (20 credits) | **The best visual result of all routes.** Goggles, green eyes, cheek bandages, scarf, chest strap, buckled pouches, chevron cape, knee pads and boots all match the sheet. The **49 parts survive** texturing. Each part has its **own material and its own small texture** (128–1024 px): an atlas bake is needed. Still 5.13 M triangles, so retopology is needed. Hands still have fused fingers. `phase2/tripo_parts_textured.glb`, `phase2/renders_tripo_textured/sheet.png` |

## 1b. Comparison

| Criterion (from the brief) | Current model (Phase 1) | Blender only (E1) | Meshy A-pose (E2–E4) | **Tripo parts + completion + texture (E5–E7)** |
|---|---|---|---|---|
| Visual fidelity to the sheet | High | High (unchanged) | High | **High, slightly better faces and hair** |
| Separate scarf, cape, pouches, hair, goggles | No (1 shell) | Only by cutting; leaves 8.7 m of holes to fill by hand | No (1 shell) | **Yes: 49 parts, each closed** |
| Body surface under the parts | n/a | Missing | Missing | **Present** |
| Hands with separate fingers | No | No | No (mitten with thumb) | **No (mitten with thumb)**: rebuild needed on every route |
| Game-ready triangle count | 31k ✓ | 31k ✓ | 1.97 M; 58k after remesh | 5.1 M ✗: retopology needed |
| Joint edge loops | No | No | No (auto quad) | No: retopology needed |
| Rig | 75 bones with fingers ✓ | Reuse ✓ | 24 bones, no fingers ✗ | None: rig in Blender to the same Mixamo names |
| Texture layout | 1 atlas, 2048² ✓ | Repaint the hidden areas | 1 atlas | 49 small textures: bake to one 2048² atlas |
| Credits spent | – | 0 | 30 + remesh + rig (Meshy) | trial + 20 (Tripo: 1,375 → 1,355) |

## 1c. Recommendation for Phase 3 (Approach D, hybrid)

Use **E7 (Tripo parts, completed and textured) as the high-poly source** and rebuild it as a game asset in Blender:

1. Merge the two hair halves. Group the 49 parts into about 12 game meshes: body and skin, head and hair, goggles, scarf, cape, belt and pouches, straps, knee pads, gloves, boots. Delete fully hidden interior faces.
2. Retopologize each group to about 30–40k triangles in total, with edge loops at the shoulders, elbows, wrists, hips and knees. Use Tripo's Retopology tool or Meshy remesh as a starting point, then fix the joints by hand in Blender.
3. Rebuild the gloves with five separate fingers, keeping the sheet's fingerless-glove look.
4. Bake the 49 textures and the high-poly detail into one 2048² albedo, normal and metal-roughness set. That matches today's budget.
5. Rig to the **same Mixamo bone names** as today's 75-bone skeleton: full fingers, the scarf and cape chains, and pouch bones parented to the hips, never the thighs. The existing Meshy takes and the `MESHY_TAKES` contract can then be retargeted unchanged.
6. Validate the skeleton and deformation in UE; take the Godot acceptance with the Phase 1 audit scripts on the in-game mount. Add the scarf and cape spring bones in Godot.
7. Ship as a **new versioned file** next to `engineer-meshy.glb`. The old file and the `hero2.glb` fallback stay untouched until the new one passes acceptance.

Separately, the animation fixes (repeated-swing crossfade, hammer spine fold, forward jog stride, hammer scale) are presentation-only and do not depend on the new mesh.

## 1d. Licensing

Every model above was generated from the user's own turnaround sheet with the user's own Meshy and Tripo accounts. The generations are the account holder's assets under each service's terms for paid or credit generations. No third-party models, textures or animations were used. Before shipping, record the Tripo and Meshy terms in force on the account (Tripo privacy setting during generation: "Sharing Only").

## 2. Animation-side findings (Phase 1 open items closed)

**The transition spikes in Phase 1 were a measurement artifact.** The audit awaited real frames to save its render captures, and the AnimationPlayer kept advancing on wall-clock time during each wait, so every transition showed a spike at +0.05 s. The audit now advances the AnimationPlayer manually (`ANIMATION_CALLBACK_MODE_PROCESS_MANUAL`) and also measures **local** bone rotation with the fingers, toes and Meshy helper bones excluded (`phase2/transitions/metrics.json`).

| Transition | Local peak (°/s) | When | Verdict |
|---|---|---|---|
| `idle`/`run` → `hammer_swing` | 4,328 (`RightForeArm`) | +0.35 s | **Not a snap.** This is the swing's own strike, at the same speed as the clip alone. |
| `hammer_swing` → `hammer_swing` (restart) | **5,584 (`RightArm`)** | **+0.00 s** | **Real snap.** About 93° in a single frame, because `seek(0)` restarts with no blend. |
| All other 11 transitions | 171–1,126 | +0.017 s, blend start | Normal crossfades: a 0.10–0.12 s blend across a large leg angle. No higher than the running clips themselves. |

**Run foot skating, cause.** `combat/run` is the full-length Meshy `Running` take (a sprint), played at rate 1.0 with no stride window (`_add_meshy_takes`: `_clip(run, ..., run.length)`). The directional jogs use measured strides (1.4–1.5 m per 0.8 s, about 1.8 m/s) and match much better. To fix it, use a forward **jog** take with a measured stride, as the diagonals already do. That needs a new Meshy animation (Meshy web, currently blocked by the Cloudflare check) or a retime of the `Running` window. Presentation only.

**Scarf and cape physics.** Godot 4.7 ships `SpringBoneSimulator3D`, which can drive the `Bone_022–027` chains without touching gameplay. To verify in Phase 3.

## 3. Blockers

- **Meshy web workspace** shows a Cloudflare "Verify you are human" checkbox. I may not click it; the user can. Needed only for Meshy web-only features (SmartRig with fingers, the text-to-motion animation library, Split). The Meshy API works through the Blender add-on key.
- The Tripo API key in the Blender add-on has **no balance** ("Insufficient balance"). The Tripo **web** account has 1,375 credits and works.
