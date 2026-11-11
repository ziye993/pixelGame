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
