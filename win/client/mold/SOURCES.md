# Imported 3D model sources

| Project models | Source model(s) | Source | Author | License | Attribution |
| --- | --- | --- | --- | --- | --- |
| `terrain_ground`, `terrain_wall`, `cell_crate`, `cell_brick`, `cell_grass`, `cell_iron`, `drop`, `shop_wall`, `shop_floor`, `shop_door` | `floor`, `fence-fortified`, `box`, `resource-stone-large`, `grass-large`, `rock-b`, `chest`, `structure-metal-wall`, `structure-floor`, `structure-metal-doorway` | https://kenney.nl/assets/survival-kit (archive retrieved from https://opengameart.org/content/survival-kit) | Kenney / Kenney.nl | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | No; optional credit: Kenney / www.kenney.nl |
| `player_local`, `player_remote`, `player` | `tripo_convert_c81009c9-3b01-461d-8413-8087608d5c1b.glb` | User-provided Tripo3D export | Project owner / Tripo3D export | Project owner must retain the applicable Tripo3D asset rights | Not specified |

The source pack's `License.txt` states that its contents can be used for personal,
educational, and commercial projects, and that credit is not required. Each imported
model keeps its required `Textures/colormap.png` beside the model. This table is the
attribution record for future distribution; no mandatory attributions are pending.

## Official player model and local replacement boundary

`player_system` resolves to the packaged Tripo3D GLB and is always the first key
used for both the local player and remote players. It is the official presentation
that every player must see. `player_local`, `player_remote`, and `player` remain in
the catalog only as backwards-compatible fallbacks when `player_system` cannot be
loaded; they cannot override a valid official system skin.

The packaged model exposes `idle.001`, `climb.001`, `swim.001`, and `run.001`.
The client intentionally plays only idle and run, matching movement state while
leaving world position to the existing authoritative movement/prediction code. The
animations are treated as in-place animations; root translation is not used.

## Meshy-generated neon props (2026-12-02)

| Project models | Files | Source | Author | License | Attribution |
| --- | --- | --- | --- | --- | --- |
| `medical_printer`, `construction_terminal`, `market_food_stall`, `market_medical_stall`, `market_armor_stall`, `structure_wreck`, `ammo_box` | `activity/*_meshy.glb` | Generated from original text prompts in the project owner's Meshy account (Agent: text-to-image concept, then Smart Topology textured mesh, 3k–8k triangles) | Project owner / Meshy AI output | Generated with the workspace licence set to Private; usage rights follow the owner's Meshy plan terms | Not required by the owner's plan; confirm before release |

No project art, screenshots, or concept images were uploaded to Meshy for these. The previous untextured block versions are kept beside them under their original names and can be restored by editing `index`.

## Meshy-generated weapons (2026-12-02)

| Project models | Files | Source | Author | License | Attribution |
| --- | --- | --- | --- | --- | --- |
| `weapon_pistol`, `weapon_smg`, `weapon_rifle`, `weapon_sniper`, `weapon_shotgun`, `weapon_slug_shotgun`, `weapon_activity_medic_smg`, `weapon_activity_medic_heal_pistol`, `weapon_activity_heavy_gatling`, `weapon_activity_engineer_laser` | `activity/weapon_*_meshy.glb` | Original text prompts in the project owner's Meshy account (side-view concept, then Smart Topology textured mesh, about 4k triangles), re-oriented with `client/tests/align_weapon.gd` (barrel +Y, sights −Z, grip at origin) | Project owner / Meshy AI output | Generated with the workspace licence set to Private; usage rights follow the owner's Meshy plan terms | Not required by the owner's plan; confirm before release |

The knife, engineer hammer, and technician grenade keep their block models because melee contact probes are built around those shapes. The previous block guns stay beside the new ones and can be restored in `index`.

## Meshy character remodels (2026-12-03)

| Project skin | File | Source | Author | License | Attribution |
| --- | --- | --- | --- | --- | --- |
| `hero2` (engineer) | `skins/engineer-meshy.glb` | Meshy multi-view image-to-3D (Meshy 7) from the project's own turnaround sheet `pixelGame/source/Brown-Green Engineer Character Turnaround Sheet.png` (front / right / back crops), remeshed to ~31k triangles, auto-rigged (humanoid) and exported as GLB with the Mixamo skeleton template and 20 motions (12 library, 8 Text to Motion) | Project owner / Meshy AI output | Generated with the workspace licence set to Private; usage rights follow the owner's Meshy plan terms | Not required by the owner's plan; confirm before release |

Unlike the earlier props and weapons, these were built from uploaded project concept art (the owner's own reference sheets). Library motions: Idle, Walking, Running, Regular Jump, Climbing Up Wall, Gunshot Reaction, Standing Reload, Shot and Fall Backward, Rifle Aim Turn Right, Walk Forward While Shooting, Right-hand Sword Slash (knife), Heavy Hammer Swing (engineer hammer). Generated with Meshy Text to Motion (Motion Prime, prompts written for this project): Strafe Run Left/Right (only the right take is used; the left is its mirror), Jog Forward Left/Right, Jog Back Left/Right, Jog Backward, Jump Land Recover. Motion Prime terms: not for use or display in the EU, UK or South Korea — check before a release there. `voxel_character_art.gd` maps them onto the game's `combat/*` clips (`MESHY_TAKES`, `MESHY_GAITS`). The previous Tripo `hero2.glb` stays beside it and is used again if the remodel is removed.

## Leader 03 rebuild (2026-12-05)

The game loads `hero2` from `skins/engineer-leader03-v2.glb`. `skins/engineer-meshy.glb` stays in place for rollback (`MESHY_MODELS` in `presentation/voxel_character_art.gd`).

| Project skin | File | Source | Author | License | Attribution |
| --- | --- | --- | --- | --- | --- |
| `hero2` (engineer) | `skins/engineer-leader03-v2.glb` (+ `_leader03_albedo/normal/orm.png`) | Rebuilt in Blender. The textured parts come from Tripo, generated from the project's own engineer turnaround sheet. Body and hands were remeshed with QuadriFlow, the accessories voxel-rebuilt, and textures baked to a 2048 atlas. Skeleton, weights and the 20 motion takes are carried over from `engineer-meshy.glb` (Meshy). The pipeline is described in `records/leader03/PHASE3-PRODUCTION.md`. | Project owner / Tripo AI and Meshy AI output | Usage rights follow the owner's Tripo and Meshy plan terms | Not verified here: confirm the Tripo and Meshy plan terms before release |
