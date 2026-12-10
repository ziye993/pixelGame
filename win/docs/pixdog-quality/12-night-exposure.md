# Wave 12 · Night exposure and hazard signals

PD-WLD-002 has adjusted terrain materials and environmental accent lights, and it has a locked-camera OpenGL before-and-after comparison. A player blind test of the 10 images is still open. The current evidence covers one ship-zone terrain and also keeps a 1440p live frame as the pre-change reference.

## Why it changed

- In the 1440p live spawn frame, bright green grass blocks and pink-brown paving fill the open ground between the ship's feet. A similar background in the extraction frame weakens the edge of the orange fire zone. See [the official client after spawn](evidence/wave-11/live-spawn-after.jpg) and [the official client during extraction](evidence/wave-2/live-extraction-final.jpg).
- Water in the ship zone has continuous blue-white reflections and shares a cool highlight with the vehicle supplies and the build lines. The old fixture can show a continuous highlight edge along the water from an unobstructed camera. See [ship-zone flame fixture](evidence/wave-2/fixture-ship-and-fire.png) and [zone-edge fixture](evidence/wave-2/fixture-pvp-edge.png).
- The wall's original brown-gray sits close to the paving luminance. Local magenta and cyan wall bands and orange light strips then compete with gameplay markers for brightness. In the live frame the wall cap is covered by the character and the ship's feet at the same time. This round checks the wall-cap silhouette from a locked camera on its own.

## Implementation parameters

- The ground base uses gray-green `#30463E` through `#40594D`. Paving uses a gray-blue layer from `#384C60` through `#485969`. Bridge wood changes from `#9C7158` to `#756658`, brightened 4% per step, capped at 12%. Walkable surfaces still use the original paving, grass stems, and bridge-block shapes, and the original land, water, and occlusion coordinates. [Scene terrain](../../client/presentation/arena_terrain.gd)
- Wall bodies keep the purple-leaning brick face. Wall caps use a blue-gray layer from `#5E7289` through `#738296`. Wall light strips use `#477887` or `#765474`. Indicator lights use `#856948`. City light strips, gatehouse neon, and gameplay markers each keep their existing materials. [Scene terrain](../../client/presentation/arena_terrain.gd)
- Grain on the terrain top and weather-texture strength are reduced 52%. The top-surface brightness multiplier drops from 1.06 to 0.99. Side walls keep grain, bevels, and material layers. [Terrain material](../../client/presentation/voxel_terrain.gdshader)
- Water uses a deep-blue base and a cyan-gray shallow layer. Highlight coefficients on the base color and the emission color drop from 0.27 and 0.30 to 0.16 and 0.12. The specular coefficient drops from 0.55 to 0.25. Roughness rises from 0.45 to 0.63. The shader still draws the existing water blocks and keeps the low-frequency square ripples. [Water material](../../client/presentation/voxel_water.gdshader)
- Global Filmic exposure 0.88 and environment energy 0.38 stay at the current values. The fixture also changes one of those parameters to check the four sets .83, .93, .32, and .40. Every comparison showed that pulling the environment materials in first is more controllable. Fire rings, build lines, and permissions still come from the existing activity presentation calls. [Ground activity signals](../../client/presentation/activity_ground_marks.gd)

## Render comparison

Windows, Godot 4.7.2, OpenGL Compatibility, RTX 4070 Ti. The camera is fixed at 65 degrees, on the same 32×32 test terrain, the same character, and the same activity snapshot. 1440p uses the scene's default shadows. 960×540 turns MSAA and the key-light shadow off. The low-quality file records a low-settings sample of the same scene.

- [2560×1440 before](evidence/wave-12/night-1440-baseline.jpg) and [2560×1440 after](evidence/wave-12/night-1440-after.jpg).
- [960×540 low-settings comparison](evidence/wave-12/night-960-low-ab.jpg) still shows the fire ring, the cyan dashed line, the wall cap, and the water-edge step onto the bridge.
- [1440p desaturated comparison](evidence/wave-12/night-1440-grayscale-ab.jpg) can separate the round hazard edge, the dashed line, and the square cover by silhouette. The character and the supply model stay brighter than the ground.

sRGB luminance proxy from the raw PNG is `Y′ = 0.2126·R + 0.7152·G + 0.0722·B`, range 0–255. Every region is mapped proportionally onto the original width and height. For resampling, the rectangles below are recorded on 596×335 as `(left, top, right, bottom)`.

- Paving `(537,182,567,196)` median 169.1 → 127.5. Relative to the P95 luminance of the character's high-chroma pixels `(246,148,277,173)`, the paving brightness ratio fell from 0.79 to 0.60. At 960×540 low settings it fell from 0.76 to 0.57. Character samples include only pixels whose maximum channel is greater than 115 and whose maximum-minus-minimum channel difference is greater than 75. This ratio describes the visible bright clothing region at the locked camera.
- Grass `(173,287,229,320)` median 155.6 → 110.1. Water `(446,204,481,208)` 229.7 → 108.9. Bridge deck `(465,224,536,240)` 192.7 → 167.9. Wall cap `(120,145,222,151)` 136.8 → 158.2. Wall brick `(125,168,230,212)` 97.7 → 99.4, which gives a stable top edge.
- Fire-ring `(295,223,386,272)` warm-pixel P95 was 197.2 → 197.2. Cyan dashed-line sample `(126,268,173,279)` P95 was 201.5 → 200.6. Warm means `R > 1.19G`, `R > 1.2B`, and `R > 135`. Cyan means `B > R+22`, `G > R+26`, and `G > 125`.
- Center box `(222,130,374,218)` pixels with `Y′ ≥ 153` include the character and gameplay signals. This conservative upper bound was 25.43% → 3.06%, under the card's 8% target. The 960×540 low-settings sample was 0.95% → 0.95%. The revised center-box upper bound across five 1440p exposure and environment samples is 2.94%–3.18%. Before the revision it was 21.45%–29.34%. Keeping the original exposure holds character and signal brightness better.

Run the fixture in the real graphics mode. The parameter is an independent output directory. Each run writes 5 comparison PNGs at 2560×1440 and 1 PNG at 960×540. The render window can sit off screen.

```powershell
$godot = (Resolve-Path 'win/tools/godot/editor/Godot_v4.7.2-stable_win64_console.exe').Path
$nightOutput = Join-Path $env:TEMP 'pixdog-night-exposure'
& $godot --path win/client --windowed --resolution 32x32 --position -12000,-12000 --disable-vsync --script res://tests/render_night_exposure.gd -- $nightOutput
```

Passed `check_activity_ground_marks`, `check_build_placement`, `check_deployment_framing`, `check_spawn_preview`, and `check_combat_render_clearance`. This evidence set did not measure user blind-test recognition, multiple maps and camera states inside a new production package, long-run frame rate, or integrated-GPU performance. Next, collect 10 desaturated images with no character labels on the same blind-test card, record how often tested players identify hazards, equipment, and humanoids, and compare that with the 90% target.
