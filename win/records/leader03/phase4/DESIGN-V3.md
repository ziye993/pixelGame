# Leader 03 v3: design and rebuild record

Made under the design authority the user gave in the Leader 03 issues list, section 5: make Leader 03 slimmer, including weapon size, gear and holding poses, in keeping with the PixDog style.

## What changed from v2

- **Silhouette.** The figure is slimmer: role 4 now stands 1.670 m tall and 0.864 m deep, the depth set by the cape (`v3/lineup_v3.png`). See `design/concept_vs_v2.png` and `design/lineup_sheet.png`.
- **Solid body.** The body is solid, with gear modelled as separate parts. The side holes at the shoulder and abdomen (`HOLES-INVESTIGATION.md`) came from a shell-only body showing between gear pieces. v3 closes the torso as one welded volume:
  - Cavity test: 0 of 4000 rays escape at the chest, abdomen and upper chest (`v3/cavity.log`).
  - Every one of the 16 meshes is a single island with 0 non-manifold edges. Each hand has 6 shells: the palm plus 5 fingers. Total 36,198 triangles (`v3/audit_topology.json`).
- **Rig.** Leader 03 keeps the same skeleton and the same 44 animation clips (`v3/audit_leader03_animation`). Weights: 0 unweighted vertices (`source/leader03/v3/rig.log`, `RIG_OK`).
- **Cloth.** The cape and scarf spring check passes on all 5 clips (`v3/check_leader03_cloth.log`).
- **Weapons.** Long guns are shown at 0.8× in third person, matching the slimmer arms (`HOLD-AND-BARREL.md`, §2).

## Files

Paths are from the repository root: `source/` sits next to `win/`.

| What | Where |
|---|---|
| Baked source | `source/leader03/v3/leader03_baked_v3.blend` and `v3/textures` (`BAKE_OK`, bake misses 0.896%) |
| Rigged source | `source/leader03/v3/leader03_rigged_v3.blend` |
| Shipped model | `win/client/mold/skins/engineer-leader03-v3.glb` (from `source/leader03/export/leader03_v3.glb`) |
| Selection | `win/client/presentation/voxel_character_art.gd`: `MESHY_MODELS["hero2"] = "engineer-leader03-v3"` |

**Rollback.** Set `MESHY_MODELS["hero2"]` back to `"engineer-leader03-v2"` or `"engineer-meshy"`. Both files are kept. For weapon size, remove `"hero2"` from `HELD_GUN_SCALE`.

## Open points

- The Meshy and Tripo licence terms for the plan in use were not verified from inside this session. Check them before a commercial release.
- `check_step00.py` could not be run: there is no system Python on this machine.
