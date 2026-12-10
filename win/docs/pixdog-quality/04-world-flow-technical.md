# World scenes, game flow, and technical release

This chapter is the implementation plan. Effect parameters and test budgets on each task are first-pass production targets. A repeatable result is what counts. Current gameplay values cite source or a confirmed design. Open questions about release connections, event recovery, or map gameplay geometry are recorded as decisions first, then implemented inside the authorized scope.

## Evidence and scores

- **Live R** uses the per-state photos from this development run: [R01 spawn select](evidence/R01-base-spawn.jpg), [R02 countdown](evidence/R02-spawn-countdown.jpg), [R03 alive](evidence/R03-post-spawn.jpg), [R04 backpack](evidence/R04-inventory.jpg), [R05 shop channel](evidence/R05-shop-open-attempt.jpg), [R06 shop arrival](evidence/R06-field-shop.jpg), [R08 shop interact attempt](evidence/R08-shop-interact.jpg), [R22 lobby rejoin](evidence/R22-join-immediate.jpg), [R23 fire](evidence/R23-laser-fire.jpg), [R27 first person near the ship](evidence/R27-view-toggle.jpg). The development demo mixes dedicated structures and animation stands. Release drop density, map routes, and event pacing still need a check from the production candidate entry. R02–R06 show the over-the-shoulder frame. R27 shows the first-person engineer hammer. The source also has event-command logic. A view test has to record how the player actually entered and which settings were used.
- **Historical images H** are `win/run/art-review/arena.png`, `first.png`, and `win/proof_activity_models.png`. Those three renders were inspected directly. The arena image shows repeating floor tiles, very bright water, and material-group differences. The other two are references for first-person occlusion and a top-down silhouette. Capture setup, scene layout, and version differ for each.
- **Source S** is the actual source, configuration, and assets in the current workspace. Code paths below are relative to `win/`. Line numbers are where they were at review time. **Design D** is the current design, dated handoffs, and historical targets. **Test T** is a run from this round or a historical test that is marked as such. A feature covered only by a unit test, source, or a historical image, with no matching R evidence, stays marked as visually unverified.
- **Scenes 4/10.** Voxel terrain, a two-color skyline, the event ship, merchants, and environment materials exist. The ground grid, bright water, and hazard flame in R01–R03 compete for attention. The retail space in R06 is affected by demo assets. The first target for a real battlefield is combat readability and place recognition.
- **Flow 4/10.** This live run got through spawn select, the countdown, staying alive, and entering a shop after standing still. The multiplayer loop for shop transactions, ordinary death, the official event clock, and reconnect is still unverified. Instant-entry protection, development text, and the results presentation currently get in the way of a new player helping themselves.
- **Performance and release readiness 3/10.** Live evidence is a small local picture. The historical 500-client request sample did not verify 500 people actually fighting. The current Rust library test reproduces 8 failures. A normal release launch, a clean machine, a hardware matrix, and a long-run budget are still unverified.

## Scene and flow coverage list

- **Scene samples.** Spawn camera, first control, the default waterway and bridge crossing, in-field roads and lawns, a fixed wall corner, the distant skyline, and the event center already have stills in R01–R03. The shop interior and the development demo area have a still in R06. The map edge and gatehouse, edge corners, a full ordinary trade station, leaving the shop, the guardian base, a distant ship angle, ground resources before and after regeneration, the guardian command view, and the official event ending currently rest on S/H or are still unverified.
- **Frame samples.** Shoot these separately later: (1) 0, 250, and 1000 ms after a still entry; (2) start, strafe, turn, and climb; (3) weapon raise, muzzle, hit, and hazard overlay; (4) storage crates, stalls, doorways, and ship services pulled back to 3/8/15 m; (5) first discovery, target occlusion, subscription leave, and reappear. The baseline capture saves 16:9 close and over-the-shoulder views plus a legal top-down camera, and checks framing, silhouette, material, exposure, and interaction marks frame by frame.
- **State samples.** Connecting, rejected, loading, ready to enter, spawn candidate valid/invalid/occupied/countdown, movable, far from close, prep ceasefire, build, extract, win or loss, free combat, before and after reconnect, and the default, hover, closed, busy, failed, and recovered states of role, service, and shop. The live range is whatever the matching event record covers.
- **Resource layers.** The source arena `assets/maps/map_20260731_121503.png` is 100×100. Recounted pixels are 9268 open ground, 472 black wall, 200 water, 42 brick, 12 grass, and 6 tree. That is a source-image count. The server applies shop and prop rules again on import. The waterless description in the older `records/arena-blockout.txt` does not apply to this current source map. Map editing, commercial framing, and collision behavior need separate acceptance.
- **Flow sources.** `main.gd` and `dev_link.gd` connect spawn, movement, equipment, drops, shops, guardian command, turret placement, and snapshots. `slice.rs` handles enter and death, shops, regeneration, drops, and items. `activity.rs` owns event phases, roles, structures, creatures, printing, and settlement. `interest.rs` and `vision.rs` provide AOI and vision. `persist.rs` and `SliceLog` provide records and recovery. Ordinary days are free combat. Planet Defense has its own win, loss, and rewards.
- **Historical document differences.** `docs/13-DEVELOPMENT-ENTRYPOINT-AND-BUILD.md` records the canonical `quickPlay` direct entry. `docs/16-NEON-VOXEL-ART.md` has the first-person rework. R01–R03 actually captured spawn select and the over-the-shoulder view. The front of `docs/12-PLANET-DEFENSE-DESIGN.md` records the official CST boundary, and the end still keeps an earlier handoff. The development warning path in `server/src/dev_link.rs:319–338` creates an event that has already landed. The development path, the design spec, and this run are three separate pieces of evidence.

## World scene tasks

### PD-WLD-001 · Battle-zone districts and near mid and far framing

- **Module / priority / difficulty.** World scene · P1 · high.
- **Current state.** Implemented and still needs polish. Live R01–R03 and historical H. In the rule-grid camera, open lawn, building edges, the waterway, and the ship or flame carry similar weight. Open ground is 92.68% of the source image. Away from the event center, position is easy to judge only from the same ground texture.
- **Goal.** Keep the current map collision and landforms. In the visible layer, design four visual districts: the center landing zone, the trade square, the waterway connection, and the outer open ground. Place one landmark that straddles a seam every 8–16 m. The near range, 0–8 m, makes the route clear. The mid range, 8–25 m, gives one directional object. Beyond 25 m, pull chroma and window-light density in. After four camera grayboxes, lock the voxel modules and the visual projection.
- **Modules and assets.** `client/presentation/arena_terrain.gd:38–62,168–220`, `assets/maps/map_20260731_121503.png`. Add 4 landmark module sets, block art callouts, and baseline cameras. Depends on PD-WLD-002 and PD-WLD-004. Crossing an existing walkable boundary needs its own confirmation.
- **Expected gain / acceptance.** Open areas have a sense of direction. Each district provides 16 photos: top-down and over-the-shoulder, 4 directions. At least 5 of 6 first-time players name the current district and the next landmark within 10 seconds. Collision and usable spawn tiles differ by zero.

### PD-WLD-002 · Night exposure and hazard-signal colors

- **Module / priority / difficulty.** Light and color · P1 · medium.
- **Current state.** Implemented and still needs polish. Live R01–R03 and R06. Cool and warm lights, blue fog, and Filmic already exist. Green ground, blue water, cyan-blue blueprints, and orange-white fire are all loud in the camera. Broad environment brightness makes hazards and usable facilities fight for the same glance.
- **Goal.** Set the environment base to `#15223B` and mid materials to `#3D5368`. Reserve bright color for boundaries and interaction ends. Ordinary road brightness is 0.45–0.72 times the local brightness of a fighting character. Hazard edges use a warm color plus a toothed line. Building uses a cyan dashed line. The first A/B uses the current exposure 0.88 as the base and tests 0.83, 0.88, 0.93, and environment energy 0.32–0.40. Lock one layout per camera.
- **Modules and assets.** `client/presentation/temporary_view.gd:297–340`, `voxel_terrain.gdshader`, `voxel_water.gdshader`. No new models. Add a palette and screenshot samples. Define the PD-TEC-007 quality budget at the same time, and tie it to the HUD and effect color tables.
- **Expected gain / acceptance.** Characters and immediate hazards stand out more. On 10 desaturated blind-test images, recognition of hazard, equipment, and humanoid is at least 90%. Non-hazard highlights near the crosshair cover less than 8% of the test frame.

### PD-WLD-003 · Ground paving rhythm and distant shimmer

- **Module / priority / difficulty.** Ground surface · P1 · medium.
- **Current state.** Implemented and still needs polish. Live R01–R03 and historical H. Each tile is a 2×2 solid face. A fixed `% 16` generates paving bands. Texture-pixel noise is frequent. The near view looks like a dense grid. Distant bands and high-frequency seams are obvious.
- **Goal.** Keep the rule grid for the blueprint overlay. Ordinary ground materials use a 4×4 m macro variation and three ground patterns. Local seam brightness stays within 8%. From 12–24 m off the surface, fade the high-frequency detail. Cache 16×16 m chunks and sample only visual variants.
- **Modules and assets.** `client/presentation/arena_terrain.gd:36,54–58,131–144`, `voxel_terrain.gdshader:16–24`. Add voxel material samples for grass, paving, and an industrial pad. Depends on the PD-WLD-002 color baseline and the existing instance chunks. Test with PD-TEC-009.
- **Expected gain / acceptance.** Movement spends less attention on texture. At 1080p, record 30 seconds of straight travel plus a 90-degree turn. Distant ground has no continuous one-pixel bright line flipping. Ground shadow, the boundary underfoot, and build tiles stay readable at the same time while working.

### PD-WLD-004 · Scene geometry climbable edges and camera occlusion

- **Module / priority / difficulty.** Occlusion and spatial readability · P1 · high.
- **Current state.** Implemented and still needs polish. Walls, grass, and the ship are visible in R01–R03. In the historical first-person image, cover sits close to the crosshair. In R22 the live center spawn is blocked by the ship's feet. After R27 switches to first person, the ship's feet, railings, and nearby crates still occupy the view. Some climbable scene sizes use the model bounds. Event structures have a separate placement-outline angle. There is no continuous recording yet of the near-wall camera, the weapon, and the foot edge.
- **Goal.** One presentation and silhouette card for fixed walls, resources, structures, and shop walls. Decorative near edges stay within 0.06 m of the usable collision outline. The over-the-shoulder camera uses the existing obstacle pull-in and returns over 100–150 ms when crossing a wall corner. Decor that is too close fades in 100 ms only when it is pure decoration. Solid cover keeps expressing occlusion in full.
- **Modules and assets.** `client/presentation/temporary_view.gd:1013–1028,1122–1156,1180–1186,1227–1233,2056–2073`, `client/prediction/local_collision.gd`, `client/main.gd:1182–1303`. Add edge bevels or hint decals and camera-angle samples. Depends on the existing model and collision size agreement. Test with PD-WLD-008.
- **Expected gain / acceptance.** Obstacles that cover the picture, and climbable edges, are predictable. Record frames 0/1/3/6 of each stage for 20 wall presses, 10 continuous climbs, and 10 view turns. The crosshair ray, solid sight, and contact outline match in a three-view check of the same point. No visible wall leak, enemy x-ray, or arm clipping through the scene. The character's own occlusion belongs to the character track.

### PD-WLD-005 · AOI fog of war and entity appearance

- **Module / priority / difficulty.** Vision presentation · P1 · high.
- **Current state.** Implemented. Dedicated visual verification is still open. The development server calls `set_no_fog(true)`. Ordinary entities still follow the subscription radius. A vision scheme with occlusion exists in the background. Static terrain stays resident. The client deletes out-of-range entities from the snapshot. A two-player view in the same room has not passed this item.
- **Goal.** Each entry records its visibility policy explicitly. Newly entering objects get a light 80–120 ms fade at the already-visible edge. Removing a character, projectile, hit, health bar, or audio source must take effect immediately with the authorized visible state. Design the map edge as material fog or a range indicator. Guardian full-map command information that is already authorized is tested as its own observer role.
- **Modules and assets.** `server/src/dev_link.rs:233–238`, `server/src/interest.rs:458–585,617–636`, `server/src/vision.rs:5–44`, `client/main.gd:1758–1777,1895–1905`, `client/ui/activity_minimap.gd`. Add a radius and camera diagnostic layer. A normal release needs no new models. The prerequisite is the current visibility policy for the confirmed entry. Test with PD-TEC-010.
- **Expected gain / acceptance.** Terrain is continuous and the visible range is easy to understand. Both ends roll 30 times each for behind a wall, the view cone, radius, inside a shop, stealth toggle, and the guardian state. Objects outside authorization, and effects that would let someone infer their position, are 0.

### PD-WLD-006 · Map edge and landmark silhouettes

- **Module / priority / difficulty.** Skyline and boundary · P1 · medium.
- **Current state.** Implemented and still needs polish. R01's skyline shows repeating vertical towers and light points. H shows colored outer pillars and a bright gatehouse. The current `step 5` builds near towers and adds a second row to some of them. The shape vocabulary is similar from district to district.
- **Goal.** Each side gets one memorable silhouette, such as a gatehouse, a cooling array, an antenna, or an orbital loading facility. Provide 3 outline sets each for base, waist, and crown. First-row spacing inside the existing decorative band uses 4/7/9 m combinations. The far row is shown at 45–60% contrast. Gatehouse marks clearly separate background from a usable entrance.
- **Modules and assets.** `client/presentation/arena_terrain.gd:62,168–220`. Add 4 rotating outline modules, a gatehouse sign, and far-layer fog color. Depends on PD-WLD-001 and PD-WLD-002.
- **Expected gain / acceptance.** Direction comes from the environment. Take 3 frames in each of four facings. At least 4 of 5 players match the facing reference within 3 seconds. Off-field decoration must not cast a silhouette that can be mistaken for a climbable cover.

### PD-WLD-007 · Market shell entrances and stall routes

- **Module / priority / difficulty.** Market scene · P1 · high.
- **Current state.** Implemented and still needs polish. Live R06. Four counters, an entrance, lights, and a center totem exist. Gray railings repeat at a high frequency. White counters lack surface structure. Development-stand characters and large type block the view. The shipping shop as a pure scene, and approaching each of the four counters, are still untested.
- **Goal.** The entrance anchor uses one door head and one enter-shop icon. Inside the confirmed walkable space, each counter gets two identification marks, a silhouette and an icon. The guide line underfoot is 1.2–1.8 m. Stall colors are weapon amber `#FFBC54`, armor green `#A4CE57`, medical blue `#51CAFF`, and food vermilion `#FF6356`. Ordinary sales capacity is drawn only for configured service points. Animation displays and development layouts are chosen separately.
- **Modules and assets.** `client/presentation/temporary_view.gd:1158–1208,1405–1414`, `market_plaza.gd:3–75`, `mold/activity/market_*_stall.glb`. Add a door head, counter nameplates, service icons, railing ends, and wall variants. Depends on PD-TEC-001 and PD-WLD-002.
- **Expected gain / acceptance.** After arrival, the player finds the service point first. 5 of 6 blind-test players find the named counter within 8 seconds. Enter, approach, switch counters, and exit all have an unobstructed frame. Existing collision on the routes between counters passes.

### PD-WLD-008 · Material roles for walls fences and props

- **Module / priority / difficulty.** Modules and materials · P2 · medium.
- **Current state.** Implemented and still needs polish. Live R01 and R06. Static walls have a homemade procedural brick. Market walls and similar pieces still take models from the asset directory. Fine-face scale, roughness, and seams differ. Destructible brick and fixed walls use similar material colors.
- **Goal.** Three silhouette families: fixed occlusion uses a dark end cap, destructible resources use an exposed light separator, and shop railings use a module base and voxel end pieces. Material baselines are stone roughness 0.82–0.95, coated metal 0.48–0.6, and corner bevels of 1.5–3 cm. Frequently repeated parts gain 2 end-piece variants.
- **Modules and assets.** `client/presentation/arena_terrain.gd:105–117,145–165`, `temporary_view.gd:1174–1190,1210–1244`, `mold/index`. Add three materials, 3 railing voxel variants, and a pre-damage preview palette. Depends on PD-WLD-002.
- **Expected gain / acceptance.** Cover and resources are identifiable. Comparison images at 3, 8, and 15 m on two quality settings. Fixed wall versus destructible brick is recognized at least 90% of the time. Seams stay continuous and walkable-tile coverage keeps its original value.

### PD-WLD-009 · Water shoreline and bridge readability

- **Module / priority / difficulty.** Shore scene · P2 · medium.
- **Current state.** Implemented and still needs polish. R01–R03 and H. The water is bright blue with high-frequency ripples. The bridge is four simple deck plates. Edge contrast comes from green ground and bright water. The bridge and ordinary paths are both wood brown, so a fast turn needs an extra check of whether it can be walked.
- **Goal.** The shore uses a 0.08–0.12 m low curb and a 0.10 m dark band of water depth. The water base color is `#143351`. The area of the original highlight ripples drops to 12% of the water or less. The main wave is a low frequency of 0.45–0.8 Hz. Both bridge ends use a 0.20–0.28 m warm-gray kick face. The walk line overlaps the original walkable tiles.
- **Modules and assets.** `client/presentation/arena_terrain.gd:72–96,166–167`, `voxel_water.gdshader:10–29`, `assets/config/colors.json`. Add 4 shore and bridge-edge parts and a low-frequency water-color variant. Depends on PD-WLD-002 and PD-WLD-003.
- **Expected gain / acceptance.** A route across the water is easy to pick even in the dark. 10 tries from each of two views. A first-time player does not step off the bridge end. The bridge edge does not clip. Water keeps the original rule of blocking movement and allowing projectiles.

### PD-WLD-010 · Resource silhouettes materials and grounding

- **Module / priority / difficulty.** Environment props · P2 · medium.
- **Current state.** Implemented and still needs polish. Live R01 has tan cubic packages next to voxel grass, fire, and crates. The asset layer already has procedural tree and brick models and other model directories. woodCrate, ironOre, tree, and grass have not each been shot through for material silhouette.
- **Goal.** Draw a front and a top-down symbol for woodCrate, brick, grass, tree, and ironOre. The top-down primary symbol covers at least 20% of the object's top. The small resource-energy mark floats only 0.15 above the default brightness. Every variant anchors its bounds first. The dark contact base with the ground is 0.02–0.035 m thick.
- **Modules and assets.** `client/presentation/temporary_view.gd:1210–1246,2106–2118`, `arena_terrain.gd:104–129`, `client/presentation/model_dimensions.gd`, `mold/index`. Add 3 replacement sets and tree and brick voxel extensions. Depends on PD-WLD-008.
- **Expected gain / acceptance.** A glance identifies the prop category. 30 flash images at 4 m and 10 m from both views score at least 90%. Under L1 environment light, 8 frames of each type still show the foot point. No false walkable area is created.

### PD-WLD-011 · Resource damage destruction and regen warnings

- **Module / priority / difficulty.** Scene events · P1 · medium.
- **Current state.** Destruction and regeneration data are implemented. The live run did not verify them in full. Current drawing recycles nodes based on whether they are still in `_cells`. Resource bombs have a model. This source path does not map a durability look for ordinary resources.
- **Goal.** Crossing an HP threshold shows 2 stages of missing corners or cracks, with a 30–45 ms bright edge. Confirmed destruction releases at most 8 chips of the same material, lifetime 280–450 ms, and cuts the contact shadow first at 80 ms. The regeneration warning uses a fixed frame and a ground arrow and appears in sync with the server event. Leaving AOI removes the static display immediately.
- **Modules and assets.** `client/presentation/temporary_view.gd:1210–1273`, `client/main.gd:1898–1900`, the resource and bomb paths in `server/src/slice.rs`. Add a brick-crack image, a broken woodCrate, and a small atlas of wood chips and stone grains. Depends on PD-TEC-006 and PD-WLD-010.
- **Expected gain / acceptance.** A resource disappears for a reason, and the warning is recognizable in time. 12 tries on each end. Damage, destruction, AOI leave, and regeneration never play the wrong effect. A transition has at most 8 chips in one frame and does not block the character silhouette.

### PD-WLD-012 · Ship appearance landing and extraction

- **Module / priority / difficulty.** Landmark and event space · P1 · high.
- **Current state.** The ship is implemented. Live R01–R03 show the feet after landing. H has a top-down silhouette. Source builds and removes it by phase. The full landing and extraction transitions, and key part states, still need visual verification.
- **Goal.** Keep the ship's 2×2×5 m rule size. A visible touchdown point in 650 ms, a 1.0 s landing-leg settle, and a 250 ms warm-to-cool light sweep from bottom to top. Departure uses a 0.9–1.5 s end-pose cue. While it can still be hit, keep the hit origin and a clear silhouette. Presentation animation is cut or finished from the server state.
- **Modules and assets.** `client/presentation/temporary_view.gd:1371–1404,1890–1912`, `mold/activity/human_defender_lander.glb`, `server/src/activity.rs:2537–2604`. Add landing-leg and thruster clips and a service-bay light texture. Depends on PD-FLW-011 and PD-WLD-002.
- **Expected gain / acceptance.** Phase changes have a stable landmark. Four directions and two quality settings take 5 frames before and after landing. Both clients see the ship exist and take damage at the same time. A transition must not hide an attackable entity first.

### PD-WLD-013 · Visual bounds for build immunity and service zones

- **Module / priority / difficulty.** Event-space meaning · P1 · high.
- **Current state.** Rules and a thin build-zone box are implemented. R01–R03 have a blue-cyan ground overlay. Source draws one build zone. The other two boundaries are not clearly separated on this world-draw path. Crossing a line still needs an end-to-end check.
- **Goal.** Show the three boundaries only at the relevant distance and during the relevant action. Build uses a short cyan dashed line `#54D5E8` with a low fill alpha of 0.08 or less. Immunity uses a white-blue double line that lights for 300 ms only when crossing or when the first shot is blocked. Service uses amber corner brackets and an interaction icon at close range. Every outline comes from the existing range, character, and state.
- **Modules and assets.** `client/presentation/temporary_view.gd:1383–1395,2085–2105`, `client/main.gd:1593–1608`, the zone checks in `server/src/activity.rs`, and `docs/12-PLANET-DEFENSE-DESIGN.md` §2. Add ground decals and a blocked-trajectory effect. Depends on the PD-WLD-005 character visibility policy. Test with PD-FLW-009.
- **Expected gain / acceptance.** Players predict the boundary effect. The three boundaries are distinguishable across 12 walks and 12 first shots that touch an edge. The line and the confirmed active range differ by 0.05 m or less. Hot frames do not stack a large color layer.

### PD-WLD-014 · Portal types and spawn telegraphs

- **Module / priority / difficulty.** Guardian base · P2 · medium.
- **Current state.** The model and three anchors are implemented. H's top-down view shows similar purple-white silhouettes. Source draws the same model key. Real ownership, spawning, and the close-up transition still need visual verification.
- **Goal.** Reuse the chassis. Add wing, block, and claw stamps for flying, heavy, and dog. Colors lean purple, moss green, and ice cyan. Each spawn start does a 220 ms light-up, a 350 ms gather, and a 100 ms fade. Low quality keeps only the silhouette and the start keyframes.
- **Modules and assets.** `client/presentation/temporary_view.gd:1396–1404,1890–1912`, `mold/activity/guardian_portal.glb`, guardian base and creature spawn in `server/src/activity.rs`. Add 3 center ornaments and a spawn effect. Depends on PD-WLD-005 and PD-FLW-013.
- **Expected gain / acceptance.** A high camera can tell creature sources apart. Normal speed and 0.25× playback both show the telegraph and the spawn position. Close, far, an interrupted spawn, and loss of permission do not repeat the beam.

### PD-WLD-015 · Structure completion damage removal and support collapse

- **Module / priority / difficulty.** Structure presentation · P1 · high.
- **Current state.** Implemented. A dedicated check is still open. `blueprint_` and `structure_` assets swap. The snapshot appends the base and supports. R01–R03 show a blueprint and a solid together. A still cannot show the build transition, durability, or the collapse path.
- **Goal.** Construction shows 3 in-place material layers. Confirmed completion extinguishes the blue line from bottom to top in 130 ms. Damage lowers color temperature. 50% HP adds a cracked segment. Removal uses a 250 ms converging light from top to bottom. A structure that loses support enters recoverable debris for 200–360 ms at the real layer. Collision updates with the existing shared state.
- **Modules and assets.** `client/presentation/temporary_view.gd:1415–1443,1923–1955,2056–2073`, `server/src/activity.rs:2060,2441–2480`, `mold/activity/blueprint_*.glb`, `structure_*.glb`. Add a shared crack mask, removal dust, and layered debris materials. Depends on the existing build, undo, and support state. Test with PD-FLW-008 and PD-TEC-010.
- **Expected gain / acceptance.** The build stage and the reason for failure are readable. Cover all 6 structure types on one layer and a 5-layer bonded chain. The stage matches when entering or leaving vision. One collapse has at most 6 debris pieces per layer and 36 globally.

### PD-WLD-016 · Triangle flame overlapping heavy hazard areas

- **Module / priority / difficulty.** Battlefield hazard ground · P1 · medium.
- **Current state.** Implemented and still needs polish. R01–R03 show several highly saturated orange-yellow cubic fire clusters in the same frame as the build zone, supplies, and walls. The large silhouette is enough. Recognition when flame frequency overlaps a ground area has not had a motion check. Attack areas are also drawn as translucent red boxes.
- **Goal.** Hazard readout splits into a toothed ground outline, a core fire cluster, and at most 12 embers. Fire-tile edges are checked against the real radius. Overlapping regions merge their edge draw. The visual height of the core column is 0.55 m or less. Low-quality alpha is 0.28–0.42. A real persistent area keeps its edge. Strike circles that cannot be merged use two line styles.
- **Modules and assets.** `client/presentation/temporary_view.gd:1484–1511,1525–1568`, `dragon_flame.gdshader`, `client/main.gd:1975–1991`. Change the existing palette. A small edge atlas may be added. Depends on PD-WLD-002. Test with PD-TEC-008.
- **Expected gain / acceptance.** Strong combat feedback and a visible safe route. Three fire zones plus one heavy circle share the frame with the target. Boundary error against a 0.75 m calibrated truth is 0.05 m or less. 5 of 6 people point to the safe side within 1 second.

### PD-WLD-017 · World meaning of supply packs and other crates

- **Module / priority / difficulty.** Event props · P2 · medium.
- **Current state.** Implemented and still needs polish. R01 has an orange-white supply pack, plus ordinary crates and ground debris. The current node also serves as the event supply. `show_activity()` breaks down a support crate that leaves the list. The look of a successful unpack, a destroy, and a lost display is still unverified.
- **Goal.** The crate top keeps a double-arrow mark. While closed it is a stable brightness band. During an unpack the lid locks open in order from the confirmed state. After a successful deposit, a 180 ms light pull toward the ship. Enemy destruction drops a crate corner over 200 ms. A reused event hangs a valid reason tag. Leaving authorized vision pulls it back immediately.
- **Modules and assets.** `client/presentation/temporary_view.gd:1444–1450,1512–1518,1767–1801`, `mold/activity/supply_package.glb`, `server/src/activity.rs:1915,2021`. Add lid locks, top marks for ordinary crates and supplies, and a low-brightness deposit animation. Depends on the existing claim and destroy results. Test with PD-FLW-007.
- **Expected gain / acceptance.** A supply crate is recognizable at a distance, and the player understands where the benefit goes. 10 unpacks, 10 destroys, and 10 vision exits. The top and the destination differ. A crate that left vision never plays collision debris by mistake.

### PD-WLD-018 · Vegetation signs and micro-atmosphere

- **Module / priority / difficulty.** Scene motion atmosphere · P3 · medium.
- **Current state.** Static vegetation, lights, and sign materials are implemented. R01 and R06 show low-poly grass clumps and neon. In source, grass and market pots are mostly static geometry. Further decorative motion is still to be made.
- **Goal.** Local presentation only: vegetation sways at 0.3–0.6 Hz with a maximum offset of 0.02 m. Signs change slowly over 8–14 seconds. Nothing flashes in a way that can be read as a hazard. At most 4 dynamic decoration groups inside a 12 m near radius. The distance is replaced by a batch.
- **Modules and assets.** `client/presentation/arena_terrain.gd:119–143`, `market_plaza.gd:132–153`. Add shared micro-motion shader parameters and two variants. Depends on PD-WLD-002 and PD-TEC-007.
- **Expected gain / acceptance.** An idle picture feels alive. 60 seconds of a still camera has no sudden flash similar to gunfire or a warning. Average frame cost is 0.4 ms or less. Grass tiles and solid tree materials are obvious at a glance.

### PD-WLD-019 · Shadows and contact depth under the compatibility renderer

- **Module / priority / difficulty.** Lighting technical art · P2 · medium.
- **Current state.** Implemented and still needs polish. Live R02 and R06 have character and wall shadows. A shallow night contrast is easy to confuse. `DirectionalLight3D` sets shadow distance to 32 m, and there is a cool fill. Different quality settings and shadow seams have not been measured.
- **Goal.** Directional shadows belong only to the key light. Start with the near 18 m keeping important character shadows, and the far 28–34 m fading volumes. Turn off shadows on small moving attachments. Add a low-opacity contact patch to at most 16 near-ground key objects, alpha 0.15–0.25, longest 0.38 m. Measure two resolutions before locking it.
- **Modules and assets.** `client/presentation/temporary_view.gd:327–340`, `arena_terrain.gd:223–251`, `market_plaza.gd:78–83`. One soft voxel contact shadow is required. Depends on PD-TEC-007.
- **Expected gain / acceptance.** The relationship between ground and volumes stays stable. Walking across a shadow-cascade boundary does not flicker continuously. At minimum quality, drop and character foot points stay readable. Target-device GPU shadow cost is 2 ms or less.

### PD-WLD-020 · Distant atmosphere and the city motion layer

- **Module / priority / difficulty.** Advanced environment · P4 · medium.
- **Current state.** Blue fog, a sky gradient, and static window points exist. The R01 skyline is mostly repeated far towers in one style. Historical H is a framing reference. Dynamic distance and its quality cost are unverified.
- **Goal.** Two pure-decoration distance tiers plus light trails. Beyond 35 m, one shared fog. The far layer has 1–2 continuous low-brightness flight paths every 8–15 seconds. Trails differ from attackable drones in shape, direction, and brightness. Heavy combat and low quality turn them off.
- **Modules and assets.** `client/presentation/arena_terrain.gd:168–194`, `temporary_view.gd:297–323`. Add far light trails and a low polyline module. Depends on PD-WLD-006 and PD-TEC-007.
- **Expected gain / acceptance.** The city background has depth. Across 60 seconds of spectating, 6 people do not read a distant light trail as an enemy. Minimum and standard presets both keep the original landmark information.

## Game flow tasks

### PD-FLW-001 · First entry and a readable spawn camera

- **Module / priority / difficulty.** New-player flow · P0 · high.
- **Current state.** Implemented and still needs polish. R01–R03 walked spawn select, the countdown, and Alive. Prompts sit in the status text. R22 entered the same development room from the lobby and spawned directly at the center. The ship's feet occupy the middle of the view and hide the character. The project has two source paths, the `quickPlay` handshake and ordinary spawn select. The full first-time release flow is unverified.
- **Goal.** After the map loads, show "Choose a spawn point." Before the click, shape distinguishes valid from blocked. After the server confirms, keep the chosen point and show a per-second readout. When the countdown ends, return to the ordinary camera over 120–200 ms. At the spawn anchor, pick the current legal facing with no occlusion. The nearest directional landmark within 8 m and the first-step route are in frame together. The first tutorial chains move, aim, and pickup in 3 single-step prompts. The first prompt appears within 8 seconds of first control and can be skipped.
- **Modules and assets.** `client/main.gd:153–237,1743–1756,1906–1924,1950–1972`, `server/src/slice.rs:1872,3493`, `client/connection/dev_link.gd:24–35`. Add spawn marks and tutorial icons. Reuse the existing spawn points and protection values. Release acceptance depends on PD-TEC-001. Test with PD-WLD-004.
- **Expected gain / acceptance.** A release candidate's first guide can be finished alone. From a clean configuration, manually complete lobby to controllable 10 times, covering valid, invalid, occupied, and cancel. At least 8 of 10 new players finish the first move and pickup within 90 seconds on their own. After spawn, aim at both sides of the view ahead. Inside the 15-degree cone at the crosshair center, 0 frames are continuously blocked for more than 250 ms by the ship's feet, a solid wall, or the local model.

### PD-FLW-002 · Disconnect diagnosis retry and recovery

- **Module / priority / difficulty.** Network experience · P0 · high.
- **Current state.** Manual reconnect is implemented. R22 re-entered from the lobby. R29 saw `connect_failed` and a prompt to click Connect while the local service was unavailable. R30 requested a reconnect immediately. R31 still showed connecting after about 17 seconds. The event layer has a three-minute eligibility check. Restoring the same character has not been verified live. A connected socket, a received view, and restored control are easy to mistake for the same state. [Disconnect](evidence/R29-disconnected.jpg) · [Retry follow-up](evidence/R31-retry-followup.jpg)
- **Goal.** The front end separates first connect, brief interruption, restoring, original character restored, spectate only, and back to the lobby. One second with no session progress shows a wait. Six seconds shows a timeout. Retries back off at 0.5/1/2/4 s and can be canceled. Control returns after a full view is confirmed. The reconnect deadline comes from confirmed event data. A switch clears old objects, input, and audio.
- **Modules and assets.** `client/connection/dev_link.gd:19–105`, `client/main.gd:1649–1687,2063–2075`, `server/src/gateway.rs:108–139,190–203`, `server/src/activity.rs:1143–1180`. Add state icons and copy. Reuse the existing connection model. Production-entry acceptance depends on PD-TEC-001. Test with PD-TEC-010. Confirm first if the protocol needs a change.
- **Expected gain / acceptance.** The player knows whether they are back on the original character. Both ends verify a clean TCP close, a hung connection, a reachable service that has not entered, 179 seconds and 181 seconds, firing during a drop, trading during a drop, and losing guardian control. Every case can retry. Old-room entities, duplicate purchases, and duplicate entries are 0.

### PD-FLW-003 · Ordinary death guardian return and event spectating

- **Module / priority / difficulty.** Respawn flow · P0 · high.
- **Current state.** Part of the path is implemented. The client watches HP fall, plays the downed state, and uses a pan camera while not alive. Select and countdown text are visible in R01–R02. Ordinary combat death, keeping equipment inside the zone, printing, the guardian timer, and spectate eligibility lack a live event chain from this round.
- **Goal.** The downed camera settles in 160–240 ms and shows the source, only when it is authorized and actually known, the item effect, and the next condition. Ordinary play returns to spawn select. Printing shows queued or waiting for a doctor. Guardians show the matching return timer. After about 1 s, move the main interaction focus to the allowed action. Keep the real rule timer.
- **Modules and assets.** `client/main.gd:1821–1837,1906–1927,1952–1957`, `server/src/slice.rs:1131–1255,1282–1302`, `server/src/activity.rs:1658–1739,1747–1762`. Add death cause, the next route, a spectate-mode icon, and one 180 ms audio-visual transition. Depends on existing life and eligibility data. Test with PD-FLW-002 and PD-FLW-010.
- **Expected gain / acceptance.** Death is a continuous, understandable path. Two clients run at least 5 cases: an ordinary kill, inside and outside the event zone, a guardian defeat and return, print enqueue, and the event ending during a print. Equipment and eligibility in each case match the server. The whole run never offers a revive from an error prompt and never leaks the killer by mistake.

### PD-FLW-004 · Event interruption and recovery

- **Module / priority / difficulty.** Long-running game flow · P0 · high.
- **Current state.** The core room has a recovery implementation. The current development server restores `Slice` and then builds Live with `activity: None`. A normal end writes `Slice`. There is no live proof of the event recovery flow. Continuing, voiding, or making up a formal interruption is not confirmed in the design. Reconnect and a server restart are different scenes.
- **Goal.** First record, in the design, the recovery meaning of the event clock, rewards and refunds, identity, and the opening. On the current authorized path, implement a readable result for the same player: session restored, event paused, or back to the lobby. A confirmed state update is shown with a 200 ms transition. Recovery keeps the last consistent match id, eligibility, and settlement mark. An architecture change is confirmed separately.
- **Modules and assets.** `server/src/dev_link.rs:233–255,631–635`, `server/src/persist.rs`, `SliceLog` in `server/src/slice.rs`, `docs/12-PLANET-DEFENSE-DESIGN.md` §3 and §8. Add a state card and a recovery check record. No new world model. Depends on PD-TEC-006 and PD-FLW-002. The prerequisite is confirmation of the interruption rule.
- **Expected gain / acceptance.** After an unexpected stop, the player understands what happened. Run one controlled stop and one abnormal stop during ceasefire, construction, printing, extraction, and settlement. Both ends agree on the confirmed recovery method. Total spends and same-match settlements each repeat 0 times.

### PD-FLW-005 · World pickup a full inventory and contested items

- **Module / priority / difficulty.** Exploration and pickup · P1 · medium.
- **Current state.** Drop nodes, aiming, and nearby lootBoxes are implemented. The item screenshot R04 only proves the backpack interface. Ordinary pickup, a death box, and two players taking the same object at once are unverified this round.
- **Goal.** Show the interaction only when the target is inside the rule radius. Pick 1 target by visible range, then distance, then crosshair. On success, a 140 ms pull into the matching equipment slot or a magazine prompt. Failure carries one of three reasons: inventory full, already taken, or out of range. Similar ordinary items merge their prompts within 180 ms, up to 3 side by side.
- **Modules and assets.** `client/presentation/temporary_view.gd:2119–2173`, `client/main.gd:1895–1897,1958–1972`, `server/src/dev_link.rs:667–671`, `server/src/slice.rs:48–52`. Add short pickup and capacity icons and a pickup sound. Depends on PD-WLD-010 and the event-dedup agreement.
- **Expected gain / acceptance.** During frequent pickups the player still knows what they got. 10 two-player contests and 10 full-inventory operations. Each final item belongs to one person. The prompt matches the final holder. A blocked or invisible target does not show an interact icon.

### PD-FLW-006 · Shop entry exit interruption and occupancy

- **Module / priority / difficulty.** Full shop flow · P1 · medium.
- **Current state.** Implemented and still needs polish. R05's P starts 2.9 seconds of yellow text. R06 enters `shop_0`. F is also a doorway entry. In the event the same key is taken by unpacking, a turret, or a service. Entering does not show how the next scene will look. Leaving and destruction have not been checked with two clients.
- **Goal.** While standing still, P shows the existing 3-second channel. Nearby F lists only objects that can really be reached. The single primary action is chosen by target type and priority. Start is 80 ms, cancel is 150 ms, and the confirmed handoff is 180–260 ms. Direction input interrupts under the existing rules. The next camera includes a short counter guide. Exit returns to the confirmed point.
- **Modules and assets.** `client/main.gd:1574–1610,1783–1788,1846–1858`, `client/ui/temporary_hud.gd:147–148`, the shop channel in `server/src/slice.rs`, `server/src/activity.rs:2697–2735`. Add a door line, a light portal transition, and a rejection prompt. Depends on PD-WLD-007 and the trade-panel state table.
- **Expected gain / acceptance.** The player understands what the 3 seconds are for, how to cancel, and where they arrive. 10 remote entries, 10 doorway entries, 5 interruptions by movement or a hit, and 5 clears from inside the shop. Visual state, shop permission, and the input lock agree.

### PD-FLW-007 · Supply unpack confirm cancel and capacity contests

- **Module / priority / difficulty.** Event supplies · P1 · medium.
- **Current state.** A five-second F hold and cancel are implemented. R01 shows the crate. After the countdown, source writes that unpacking is complete and a deposit was requested. Finishing the action and the authoritative deposit are easy to merge. Unpack results, multiplayer contests, and an interrupted crate have not been fully verified live.
- **Goal.** After the crosshair is stable for 100 ms, a ring hold appears. The fill uses a linear stopwatch and a final waiting-for-confirm ring. Releasing the key, leaving, or being blocked collapses it in 130 ms and states the reason. After the server accepts, ship inventory does a 180 ms number transition. Near capacity, a vanished pack, and two people claiming are each expressed separately.
- **Modules and assets.** `client/main.gd:824–873,1575–1581`, `server/src/activity.rs:2021–2059`, `mold/activity/supply_package.glb`. Add a progress ring, a lock, and an inventory-increment sound. Depends on the shared confirmation result. Test with PD-WLD-017.
- **Expected gain / acceptance.** The five-second wait is predictable. Clients A and B test the same pack, a full hold, a released key, leaving the target, a disconnect, and a destroy. No failure shows a deposit early. Total inventory does not increase twice.

### PD-FLW-008 · Placement failure reasons and build progress

- **Module / priority / difficulty.** Build interaction · P1 · high.
- **Current state.** Preview, snap, slope, and support are implemented. An invalid placement has a generic "check support, height difference, and build range." R01 shows a blueprint. The specific placement submit has only source and check evidence. A full-state recording of adjacent, multi-layer, and free placement is unverified.
- **Goal.** The preview draws legality with a broken line, a solid line, and an icon. The reason and the nearest fix are on screen together. The 0.24 m snap stays at the current value. During 150 ms the prompt flickers the same material outline. Input rotation stays aligned with the foundation-height calibration. After submit, confirm from the last shown pose. The visual state transitions within 220 ms. The three build stages follow the shared `supplied` reading.
- **Modules and assets.** `client/presentation/build_placement.gd`, `build_hologram.gdshader`, `client/main.gd:989–1008,2188–2200`, `server/src/activity.rs:2060`. Add 5 reason graphics, a support edge, and a ring build indicator. Depends on the existing placement rules. Test with PD-WLD-013 and PD-WLD-015.
- **Expected gain / acceptance.** The player knows why it will not place and when it becomes usable. Test all 6 structures, 5 layers, snap and free, across water, slope, occupied, and removing the last support. The visual preview and the formal submit position differ by 0.02 m or less. A pending confirmation does not become finished.

### PD-FLW-009 · Role and weapon state while crossing event zones

- **Module / priority / difficulty.** Event equipment handoff · P1 · medium.
- **Current state.** The server restores role equipment and sets. The client updates `_weapon` on every view. R23 shows ammunition falling after fire together with `immunity_zone`, which is a clear sample of a comprehension problem in the development room. Normal entry, exit, kept equipment, and dying across a zone have not been measured.
- **Goal.** One 200–280 ms short banner at the top or middle marks "role weapon enabled" or "original weapon restored." The ammunition group switches within 240 ms. The same inventory id is kept. A projectile blocked by the immunity zone uses a short signal beside the crosshair and a boundary motion. Copy explains the result and the ammunition change from the actual rule.
- **Modules and assets.** `client/main.gd:1789–1814,2002–2061`, `server/src/slice.rs:1403–1465,1507,4184`, `docs/12-PLANET-DEFENSE-DESIGN.md` §2–3. Add two equipment badges and a switch sound. Depends on PD-WLD-013 and accurate role labels.
- **Expected gain / acceptance.** Crossing from either side, the player knows why the weapon changed. 20 continuous round trips. No magazine or inventory readout jumps back, no failed fire, no repeated prompt, and no unauthorized interaction. The failed natural-language case in R23 can explain what it is for.

### PD-FLW-010 · Medical print queue and batches

- **Module / priority / difficulty.** Event revive service · P1 · high.
- **Current state.** Target, start, and a printed-count text are implemented. Source `activityQueuePrint` picks the first dead player that appears in `_actors`. Rust batch tests exist. A real doctor assignment, and a teammate understanding their queue position and countdown, still need visual verification.
- **Goal.** Show the queue ordered by time of death from the eligible candidate set that was received. When the doctor confirms, prompt that this batch list is locked. A teammate sees one of waiting to start, batch 15 seconds, cooldown 3 seconds, or aborted. The stopwatch is anchored to server event time. Completion uses a bright edge of 200 ms or less. After eligibility changes, focus the available reason automatically.
- **Modules and assets.** `client/main.gd:2201–2208`, `client/ui/temporary_hud.gd:234–238`, `server/src/activity.rs:1658–1739`, `mold/activity/medical_printer.glb`. Add print-state icons, a short sound, and dedicated keyframes. First confirm the queue information that can be provided. Depends on PD-FLW-003.
- **Expected gain / acceptance.** The doctor and the dead player get the same feedback. A 3-person manual test. The 15/16 person batch boundary is automated. Cover an empty queue, competing starts, the ship being destroyed during a print, and a timeout. The existing batch order and rewards stay the same.

### PD-FLW-011 · Phase changes for ceasefire building extraction and evacuation

- **Module / priority / difficulty.** Planet Defense timing · P1 · high.
- **Current state.** Fields and prompts exist. R01–R03 only verify a frame during base defense. The R25 activity panel overflows the development layout. Development warnings and fast-forward differ from the official 08:59–10:01 spec. The action window of the main phases has not been verified in a normal multiplayer live run.
- **Goal.** Turn each confirmed phase into two short lines: what the player can do now, and when the next phase arrives and what it changes. A phase switch enters in 150 ms, holds for 2.0 s, and exits in 180 ms. The timer uses the event clock. Prep, landing, extraction, and evacuation each have their own icon and a prompt sound of 400 ms or less. Use a single-event announce gate.
- **Modules and assets.** `client/ui/temporary_hud.gd:187–238`, `server/src/activity.rs:594–607,2537–2604`, `server/src/dev_link.rs:319–338,394–455`, `docs/12-PLANET-DEFENSE-DESIGN.md` §1. Add 4 graphics or short sounds and timeline material. Depends on PD-TEC-001 and PD-FLW-004.
- **Expected gain / acceptance.** Each phase has a clear purpose and the UI is on time. Walk two rounds on the real clock and two on a controlled fast-forward. Record both players' views for 1 second on either side of a boundary. Event phase, ceasefire, build, and spawn marks agree. A new player can say the next step. During any long wait they can look up the current phase again.

### PD-FLW-012 · Both endings contribution settlement and the return to free combat

- **Module / priority / difficulty.** Event ending · P1 · high.
- **Current state.** Both victories and the reward background events are implemented. The HUD swaps text on `invaderVictory` and `guardianVictory`. V09 injects victory and free combat offline and still presents them as ship HP and a supply line. There is no separate contribution results page. An early destroy and a successful evacuation still need a live event recording. [Phase frames](evidence/V09-phase-labels.jpg)
- **Goal.** One non-blocking 240 ms win-or-loss bar. Details open after 1.5 s. Show only the line items and the total the server actually produced. A button returns to free combat. This receipt can be reopened for 30 seconds. Landing dodge, victory, and evacuation do not take away control that is still usable. Return equipment and restore the shop at the real lock time.
- **Modules and assets.** `client/ui/temporary_hud.gd:219–238`, `server/src/activity.rs:2537–2604,2736–2750,4775`, `server/src/dev_link.rs:535–543`. Add faction settlement icons or short sounds, a result motion, and a dimmed background. Depends on PD-FLW-004 and PD-FLW-011. A backend data extension gets a contract review first.
- **Expected gain / acceptance.** The event has an ending and a believable reward. Run a normal evacuation, an early destroy, a destroy during the evacuation window, a reconnect during settlement, and a leave. Client line items match the server total. A single match shows the reward and the result once, then returns to normal play.

### PD-FLW-013 · Guardian camera box select and command results

- **Module / priority / difficulty.** Event command · P1 · high.
- **Current state.** Edge pan, direct box select, routes, hold, and control groups are connected. Waypoints are currently bright cyan boxes. `_issue_guardian_order` writes success-style text immediately after send. Command confirm, failure, a changed path, and late feedback in vision have not had a two-client live check.
- **Goal.** Within 1–2 frames, first draw a 70% transparent tentative mark. When the server's visible state confirms, pull it in over 100 ms. One dashed line per waypoint group. Node numbers stay on 3–6 current targets. Start, end, and hold are distinct. Follow and free camera switches are suggested at 140–220 ms. Right click, Shift, drag-box, and number groups do not change the rules.
- **Modules and assets.** `client/main.gd:402–439,523–711,1513–1537,1622–1637`, `client/ui/activity_minimap.gd`, `client/presentation/temporary_view.gd:1482–1505`. Add route, control-group, order, and error icons. Depends on PD-WLD-005 and PD-TEC-010.
- **Expected gain / acceptance.** Command results are predictable. Test single select, multi select, append, wait, reject, stop and hold, and camera return. Both ends agree on the confirmed path. Under a 150 ms RTT fixture, a tentative state does not pretend to be success. A player without permission to order can still read the reason.

### PD-FLW-014 · Conflicting keys input modes and feedback timing

- **Module / priority / difficulty.** Interaction consistency · P1 · high.
- **Current state.** Implemented and still needs polish. Tab, F, P, some shortcuts, pointer capture, and dialogs are managed through code branches. R01–R06 have one long command explanation. Combinations of simultaneous in-match interactions, alt-tab, and nested HUD are untested.
- **Goal.** Define one applicable state matrix: combat, select, items, shop, build, turret, spectate, and reconnect. One physical event is consumed only by the most specific current interaction. The scene that gains focus publishes this frame's prompt. Closing a floating layer takes 120–160 ms. Before restoring capture, clear presses and repeats from the past 150 ms.
- **Modules and assets.** `client/main.gd:1323–1640`, `client/input/local_input.gd`, `client/ui/pause_menu.gd`, and each popup. Add a shared keycap and focus style. Depends on the settings and input-map track. Keep the existing game functions.
- **Expected gain / acceptance.** On any key, the player knows which action will run. Run an 8×8 matrix of states and common keys, Alt+Tab, focus return, and rapid Esc. Zero cross-boundary attacks, movement, purchases, and leftover camera input.

### PD-FLW-015 · Item use progress bars crafting and a single spend

- **Module / priority / difficulty.** Resource loop · P1 · medium.
- **Current state.** Use, purchase, and workshop or crafting server logic are implemented. The Rust test that crafting spends once passed. Actual item consumption, interrupting a use while moving, a normal craft success, and insufficient materials are unverified this round.
- **Goal.** Food shows the defined duration and the actions that can interrupt it. On start, the bar enters in 100 ms. Cancel is 150 ms. Quantity refreshes one frame after settlement is confirmed. Trade crafting shows the required amount next to the owned amount. While waiting for confirmation, the same command is locked. Feedback is fixed at 1.6 s.
- **Modules and assets.** `client/main.gd:1958–1972,2179–2182,2329–2336`, `client/ui/inventory_panel.gd`, `shop_panel.gd`, `craft_spends_once...` and `apple_interrupt...` in `server/src/slice.rs`. Add prompt icons and two confirm sounds. Depends on PD-FLW-005 and the trade-page state.
- **Expected gain / acceptance.** Consumption and results can be followed. Test an apple interrupted by movement or an attack, quantity zero, a full benefit, a purchase, and a double-pressed craft. Client changes match the shared ledger. The state prompt is readable in 1 frame and repeated spends are 0.

### PD-FLW-016 · Turret enter occupied disabled and exit

- **Module / priority / difficulty.** Special event vehicle interaction · P1 · high.
- **Current state.** Manual manning, automatic updates, and several errors are implemented. Activity unit tests exist. Code maintains the mount target, occupied, cooldown, and view. Mounting, dismounting, returning after a disconnect, and the first operable frame during a shot still need visual verification.
- **Goal.** After aiming at a valid mount, show occupied or ready graphics. After enter is confirmed, hand off the camera with a guard over 180–250 ms. Exit returns to the old aim in 160 ms. A destroyed mount and a stolen permit each get an immediate prompt. During the camera cut, lock fire and the old trigger. Keep the actual fire permission.
- **Modules and assets.** `client/main.gd:824–959,1582–1592,2002–2005`, `client/presentation/temporary_view.gd:182–266,1978–2055`, `server/src/activity.rs:2246`. Add occupied, ammunition, and repair tags and a short anchor sound. Depends on PD-WLD-004 and PD-FLW-014.
- **Expected gain / acceptance.** Mounting and dismounting stay stable in heavy fire. Both ends do 30 simultaneous contests, a switch to automatic, shooting, reload, turret destruction, and going offline. No wrong controller and no leftover crosshair. After returning, the first shot's direction error is 1 degree or less.

## Performance, stability, and release tasks

### PD-TEC-001 · Production player entry and the development-entry boundary

- **Module / priority / difficulty.** Release path · P0 · high.
- **Current state.** A normal client can reach the lobby. R18–R22 show the local planet and the native development service. R22 re-enters a match from the lobby in the canonical environment. Source `_enter_from_lobby()` depends on `PIXELGAME_CANONICAL_DEV_LAUNCH`. A development room can insert fast-forward, stands, and demo entities. The Steam adapter is reserved. A full normal cold start is still to be implemented and verified.
- **Goal.** First confirm identity, connection target, and mode for the production entry. The build configuration provides three explicit channels: development, candidate, and production. A production candidate does not accept launcher debug shortcuts or display injection. Development tools keep a fixed entry. Within 1 second of launch, show a traceable phase. Within two failures, offer a recovery action.
- **Modules and assets.** `client/main.gd:153–237`, `client/connection/dev_link.gd:24–31`, `server/src/gateway.rs:108–139`, `docs/11-STEP-09-RELEASE-BOUNDARY.txt`, `docs/13-DEVELOPMENT-ENTRYPOINT-AND-BUILD.md`. No new world assets. Entry identity and status copy are required. The platform SDK, a real integration, and architecture changes are decided by a separate authorization.
- **Expected gain / acceptance.** A player can enter a match from the normal entry on their own. On a clean machine, ten double-clicks of the candidate app reach the lobby and the correct room. Process and session records prove there is no injected stand, debug field, quick spawn, or automatic event start. The development entry's own smoke test passes.

### PD-TEC-002 · A valid capacity trial with 500 actual participants

- **Module / priority / difficulty.** Multiplayer capacity and reachability · P0 · high.
- **Current state.** Historical pressure records exist. There is no capacity conclusion. In `activity-load-500-current`, 500 requests connected 378, rejected 122, entered 23, and 4 survived. The older step 08 500-request run connected 324, entered 62, and 32 survived. Client-visible combat frames have no evidence of 500 actual participants.
- **Goal.** On the currently fixed version, run 100/200/500 in both spread and clustered layouts. First check that spawns are valid, that a revive returns to the field, that contact covers 360 degrees, and that event phases work. Each tier is 20 minutes, including 5 minutes of sustained fire. During the formal 500 tier, record every second the requested, handshake, entered, alive, command-active, and on-screen-visible counts, and record the difference caused by natural combat deaths. AOI records both the visible count and the world-simulation count.
- **Modules and assets.** `server/src/bin/load_client.rs`, `server/src/dev_link.rs:544–588`, `records/activity-load-500-current/load-500.txt`, `records/step-08-addendum-measure/move500.txt`, `docs/12-PLANET-DEFENSE-DESIGN.md` §8. No new art. A reproducible match script and 2 rendered clients, low tier and reference, are required. A passing acceptance depends on PD-TEC-003, PD-TEC-006, and PD-TEC-010. Baseline measurement can go first.
- **Expected gain / acceptance.** The capacity conclusion describes actual players. When the configuration asks for 500, prove that 500 unique players finished entry and took a valid action, and that a 500 on-screen sample was reached, or explicitly record the map or legal-visibility limit and report it to the design numbers. If map density is not enough, confirm another plan. Keep the existing gameplay caps and rules. All power, bandwidth, and failure counts are public and can be rerun.

### PD-TEC-003 · Input-to-picture latency network acknowledgment and verification budgets

- **Module / priority / difficulty.** Actual response time · P0 · high.
- **Current state.** Source already has `ackInput` and load-test percentiles. The protocol ACK metric in `load_client` has no screen sample. The historical slow500 `p50 5038 / p99 12079 / max 13697 ms` comes from a short slow-load group. The design explicitly sets a 150 ms cap from trigger to picture.
- **Goal.** Time four points: local input, the predicted event, the first completed visible pixel, and the shared acknowledgment. Account for the 16.67 ms frame grain at 60 Hz. Two fixed Windows rendered configurations. Sample loopback and 40/100/150 ms RTT, 0/20/50 ms jitter, and 1% packet loss. Movement, fire, pickup, and build-zone interaction at least 200 times each. The local high-frequency feedback target is P95 of 33 ms or less. Shared acknowledgment is reported separately.
- **Modules and assets.** `client/main.gd:292–386,1819–1859`, `server/src/bin/load_client.rs:81–112,389–397`, `server/src/dev_link.rs:723–726`, `docs/12-PLANET-DEFENSE-DESIGN.md` §8. No new gameplay art. An optional frame marker may be used. Lock the device, the operation, and the sampling plan first. PD-TEC-002 and PD-TEC-011 use the same measurement.
- **Expected gain / acceptance.** A stall can be diagnosed as input, frame, or network. On the confirmed target environment, the maximum sample from action to visible feedback is 150 ms or less. Save P50/P95/P99/max and the shared-result percentiles. An average does not stand in for the cap.

### PD-TEC-004 · A clean reproducible Windows package and a frozen manifest

- **Module / priority / difficulty.** Build and release · P0 · medium.
- **Current state.** A Windows Desktop export and a fixed development build step exist. `export_filter="all_resources"` and `exclude_filter=""`. `win/client/build/` holds the current version and older check or rollback binaries together. `mold/index` dynamically loads compatibility paths. Runtime dependencies, contents, and clean-machine behavior of the current candidate package are unverified. Old files sitting in a directory does not by itself mean they were packed into the PCK.
- **Goal.** Build an approved content list for the client, the server support package, and optional symbols. Write the commit, working-tree state, Godot and Rust versions, the map, and the `mold/index` hash. Exclude demo and old assets by the build, and scan dynamic references. Each version generates a SHA-256 manifest and a resource-reference check.
- **Modules and assets.** `client/export_presets.cfg:8–18`, `client/presentation/model_catalog.gd:9–61`, `server/Cargo.toml`, `docs/13-DEVELOPMENT-ENTRYPOINT-AND-BUILD.md`. No new art. Depends on the PD-TEC-001 production-entry definition. The output manifest feeds PD-TEC-005. A formal platform upload and the related integration are authorized separately.
- **Expected gain / acceptance.** The release package and verification use the same build source. Approved asset lists from two clean exports match. Differences have an explainable signature or timestamp. Two clean Windows machines test startup, verification, joining, the map, the shop, settings, exit, and update. Missing critical assets and injected development demos are each 0.

### PD-TEC-005 · A shippable asset-rights ledger

- **Module / priority / difficulty.** Commercial asset archive · P0 · medium.
- **Current state.** Partial Kenney and Tripo source records exist. The current run also includes role and scene GLBs, JPGs, fonts, covers, and procedural audio. `mold/SOURCES.md` explicitly lists only some older resources and a single character. Pack scope, commercial rights, and tool configuration for the rest need a piece-by-piece check. The repository contains concept art and historical images. A source file existing does not prove it was packed or that permission exists.
- **Goal.** Record, item by item, the asset key, source path, runtime reference, version, author, license file or contract, release conditions, and attribution. Separate first-party, contract or tool output, and third-party. State which reference images are for production only. Licenses are proved by the supplier's original file and the actual account or contract. A candidate with a vague source gets a replacement plan.
- **Modules and assets.** `mold/SOURCES.md`, `mold/index`, `client/mold/index`, `client/presentation/model_catalog.gd`, reference images in `source/`, and the client UI and audio directories. Add a ledger and a clear replacement-asset plan. Replacement art is needed only when authorization was not obtained. Depends on the final candidate list from PD-TEC-004.
- **Expected gain / acceptance.** Every shipped asset can be traced. The sample expands to 100% of the candidate's final files. Required fields, ownership, and commercial-license evidence have 0 open items. Actual attribution matches the license terms. User-supplied and project copyright remain internally reviewable.

### PD-TEC-006 · Regression gates for core behavior replay and client prediction

- **Module / priority / difficulty.** QA baseline · P0 · high.
- **Current state.** Both Rust results this round were **130 passed / 8 failed**. `cargo test --manifest-path win/server/Cargo.toml --no-fail-fast` and `cargo test --manifest-path win/server/Cargo.toml --lib -- --test-threads=1` failed the same set. `check_motion.gd` failed this round with "prediction did not advance." The other client groups that ran are in the evidence index. Failures need to be attributed one by one. It is not proved that every failure means a player path is broken.
- **Goal.** Build a red-light ledger from the same commit and snapshot. Split it into goods and prices, role guns, armor step speed, the map, three regeneration cases, and two-client replay. Replay restores across processes with a fixed seed. Prediction compares the input step with the confirmed trajectory in a reproducible way. Use the gameplay confirmed this time to decide whether an old assertion or a real regression is wrong. Each item connects to a visible scene, code evidence, and a result.
- **Modules and assets.** `server/src/slice.rs:6026,6389,6450,6606,6803,7111`, `server/src/dev_link.rs:2179,2203`, `client/tests/check_motion.gd:21`, `client/prediction/predictor.gd`. Test data and fixtures. No new art. Depends on specific rule rulings, such as the role laser gun under `docs/12-PLANET-DEFENSE-DESIGN.md` §4.2.
- **Expected gain / acceptance.** A gameplay floor that can be regressed. The same version passes a full Rust run and the client stages 3 times in a row. Every updated old assertion records its basis and a runnable reproduction, and brings in coverage of the actual upper flow. Two-client `replay_mismatch` does not recur. On login again, the local response and both clients' world state agree.

### PD-TEC-007 · Quality tiers frame time displays and the graphics-driver matrix

- **Module / priority / difficulty.** Client compatibility · P1 · high.
- **Current state.** The current configuration is GL Compatibility. The base viewport is 960×540. The entry forces fullscreen. R09–R10 record a live state where the settings entry is unavailable. Whether quality and display settings can be used is covered by the UI track. There is no cross-device frame-time or HDR/SDR comparison yet.
- **Goal.** A capability matrix of low, standard, and high. Allow resolution and borderless switching. Low reduces distant decoration density, shadows, and glow area. The crosshair, boundaries, hazards, and interactions are mandatory. Initial targets: 720p60 low P95 of 16.67 ms or less, 1080p60 standard P95 of 16.67 ms or less, 1440p high P95 of 20 ms or less. Lock the specific machines before writing a minimum requirement. Also record P99, 1% low, and frame-to-frame unevenness.
- **Modules and assets.** `client/project.godot:16–20,39–42`, `client/main.gd:153–155`, `client/presentation/temporary_view.gd:297–340`. Add tier configuration and comparison screenshots. No new world assets. Depends on a usable settings page and reference devices. The budget is the baseline for PD-TEC-008 and PD-TEC-009.
- **Expected gain / acceptance.** Quality scales and the information stays equivalent. Cover at least one vendor integrated GPU, two discrete GPUs, the officially supported Windows baseline, 720p/1080p/1440p/21:9, and 10 minutes of a large fight. Switching has no hung black screen and no lost control. Every visibility and prompt readout stays complete.

### PD-TEC-008 · On-screen visual pools caps and priority

- **Module / priority / difficulty.** Render budget · P1 · high.
- **Current state.** Static terrain already instance-batches. Dynamic drops, projectiles, event models, hazard ranges, and debris are created or recycled in several places. R01–R03 show several highlight classes at once. Object count, visible area, memory, and GPU performance have not been tied together under a formal concentrated-fire load.
- **Goal.** Build an event pool and configure quality and distance tiers. The current player's damage, confirmed evidence, and hazard boundaries come first. The first local instantaneous visual budget suggests 12 chips per fire zone, 36 global debris, 64 tracers, and 16 displayed damage groups, then adjust after a P95 check. Distance merges into a single event or a low sample. Actual shots and damage do not move.
- **Modules and assets.** `client/presentation/temporary_view.gd:569–598,1371–1523,1767–1832,2154–2172`, `client/presentation/hit_feel.gd`. No new world models. Add shared FX instances and low-cost variants. Depends on PD-WLD-016, the combat presentation system, and PD-TEC-007.
- **Expected gain / acceptance.** 20 concentrated bursts keep readouts and display stable. A 30-second on-screen peak stays inside the budget. No high-priority item is lost completely. Within 5 seconds of the pressure ending, live pool objects return near the idle baseline.

### PD-TEC-009 · Terrain loading prop instances and incremental activity masks

- **Module / priority / difficulty.** Front-end CPU and map loading · P1 · high.
- **Current state.** `show_map()` rebuilds terrain synchronously. Procedural terrain is chunked MultiMesh. Market paving creates a new Mesh and material with `_box` for every piece. Snapshots repeatedly update world nodes. Seeing the map once at startup does not mean the terrain-generation spike is under control.
- **Goal.** The same map identity, hash, and version can reuse terrain. Create 16×16 m chunks incrementally with a 2 ms per-frame budget. Enter the operable state only after the authoritative map and dynamic tiles are confirmed in the first packet. Batch repeated market floors. Apply only changed rows and visible state from a snapshot. Profile with an R-scene replay and a high-entity picture.
- **Modules and assets.** `client/presentation/temporary_view.gd:449–459,1210–1246,1371–1523`, `arena_terrain.gd:38–63,98–102,230–251`, `market_plaza.gd:9–15,151–163`. No new art. Add load-progress events and measurement samples. Depends on PD-TEC-004 and PD-TEC-007.
- **Expected gain / acceptance.** Map entry is stable and does not pause for long. One production 100×100 map, 10 cold and 10 warm loads. The first load feedback is 250 ms or less. Map construction before interaction has a P95 of 2 s or less on the target hardware. The loading UI has no picture stall longer than 50 ms. Perspective and loaded collision stay consistent.

### PD-TEC-010 · Activity replication view distribution and slow-connection backpressure

- **Module / priority / difficulty.** AOI and sync budget · P1 · high.
- **Current state.** Ordinary AOI, published deltas, and `mark_view_stale` exist. The current loop takes the ordinary publish every 6 ticks and the movement publish otherwise. `stamp_lines` tries to insert a full activity view into each packet and computes visible tiles and similar fields per packet. The 10 Hz note in the historical handoff does not represent the latest path. The real hot spot and event stutter have not been measured with an effective 500 people on screen.
- **Goal.** First measure, per stage, serialization, queue, send, full resync, and character GDScript decode time. Classify by the confirmed ordinary and guardian visible ranges. Data that is published repeatedly can be reused by view version. A slow connection replaces only presentation snapshots that are allowed to go stale. Acknowledgments and important events keep their order. The first measurement target is 60 ticks/s, loop P99 of 16.67 ms or less, and 1% of online sessions as slow readers.
- **Modules and assets.** `server/src/dev_link.rs:544–588,638–726`, `server/src/interest.rs:350–435`, `client/connection/dev_link.gd:62–99`, `client/main.gd:1758–1905`. No new art. Depends on PD-WLD-005 confirming the visibility policy. Results feed PD-TEC-002. Confirm before changing the network architecture or the protocol.
- **Expected gain / acceptance.** Critical state holds as load rises. Compare three traffic tiers in the same scene. Record per-player bandwidth, peak queue, full resyncs, and duplicate events inside the load window. After a disconnect, the final visible state agrees. Wins, kills, and receipts are not lost.

### PD-TEC-011 · Presentation checks for movement and remote-model jitter

- **Module / priority / difficulty.** Client response and interpolation · P1 · high.
- **Current state.** Local play has direct prediction and repositioning. The remote `Blender` keeps at most 8 samples and returns the latest pose after more than 500 ms. One two-client picture cannot explain continuity under latency, jitter, and zone crossing. `check_motion` currently has one failure signal.
- **Goal.** Replay input timing from the test matrix. Measure local translation and jumps separately from remote start, stop, and hard turns. Start with a 60–100 ms remote camera-view buffer and tune from P95 speed artifacts. Past 250 ms, or on an authoritative reposition, use a clear freeze or snap. Camera correction from nearby input stays at 0.15 m or less. A real teleport and a death switch are marked separately.
- **Modules and assets.** `client/interpolation/blender.gd`, `client/prediction/predictor.gd`, `client/main.gd:1820–1859`, `client/presentation/temporary_view.gd:2174–2220`. No new art. Add path samples and snapshot comparisons. Depends on PD-TEC-006 and PD-TEC-003.
- **Expected gain / acceptance.** The player keeps feeling in control, and remote motion is stable. 30 starts and stops, 10 corners, and a jitter combination on a good network. Count local pops and remote position jumps. Ordinary movement has no interface-free teleport larger than 0.15 m. Damage and collision authority stay as they are.

### PD-TEC-012 · Long-run endurance snapshots and room shutdown

- **Module / priority / difficulty.** Long runs · P1 · high.
- **Current state.** Snapshots, replay, slow connections, and empty-room history exist. The saved 120-second sample was 20 requests, 20 entries, and 6 alive at the end, producing about 1.37 MB of log. There is no evidence yet of multi-hour client resource stability, successful replay, and a real event ending repeatedly. The new two-client replay test reproduces a failure.
- **Goal.** A production candidate runs 4 hours idle, or load then idle, and 8 hours of enter and exit with two events. Every 30 seconds, record memory, GPU objects, the event queue, disk growth, sessions, and FPS. Verify against the existing recovery boundary first, then set the snapshot and archive policy. The empty-room lifecycle strictly follows the confirmed rules.
- **Modules and assets.** `server/src/persist.rs`, `server/src/slice.rs:4871–4940`, `server/src/dev_link.rs:593–635`, `records/step-08-addendum-measure/long20.txt`. No new art. Depends on PD-TEC-006, PD-FLW-004, and an authorized real entry.
- **Expected gain / acceptance.** Multi-hour service and client stay stable. After warmup, memory drift in the same load window is 10% or less. After returning to idle, no live queue remains. Without changing gameplay, items, roles, settlement, and the map match after a backup restore. Log rotation and the growth cap are remeasured under real load, and over-cap scenes are listed separately.

### PD-TEC-013 · A fixed-camera picture and per-event verification pipeline

- **Module / priority / difficulty.** Release visual QA · P2 · medium.
- **Current state.** This round has R images and the historical fixed camera in `render_art_review.gd`. Version and render configuration change. Script images do not have the player's full flow. Static defects, flicker, per-frame triggers, and UI state lack one shared reference.
- **Goal.** Specify place, camera, exposure, UI scale, and a real event number. Key events save two frames before the trigger, the trigger frame, and frames +1/+3/+6/+12. Each round archives 24 stills, 12 clips at 60 fps, and 6 failure cases, and keeps the renderer, build number, input path, and video version.
- **Modules and assets.** `client/tests/render_art_review.gd`, `render_activity_models_proof.gd`, this chapter's list, and the review `evidence/`. Add camera data, a verification script, and a reusable baseline. No new game art. Depends on PD-TEC-004 and PD-TEC-007.
- **Expected gain / acceptance.** Picture changes can be retested and regressed. Any repaired high-priority task can be traced to a before-and-after image or an event video from the same camera. Every item without evidence still has an unverified state. The first round submits real image proof for every high-frequency state.

### PD-TEC-014 · Production error fallback and exportable diagnostics

- **Module / priority / difficulty.** Failure feedback and Windows runtime · P2 · medium.
- **Current state.** Development parameters, connection errors, and stdout have paths used for debugging. A normal launch, a missing-resource path, and player-readable recovery feedback have no live evidence from a production candidate package. A useful failure summary has to cover entry selection, the session, and graphics initialization.
- **Goal.** One error title, a short reason, and retry, return to the lobby, or save diagnostics. HID recovery starts from an explicit action. A ring log of 3×4 MB includes only the build, renderer, resolution, and non-sensitive error codes. Local logs and the conditions for formal collection stay inside the approved scope.
- **Modules and assets.** `client/connection/dev_link.gd:19–104`, `client/main.gd:2063–2075`, `server/src/bin/pixelgame_launcher.rs`, `client/export_presets.cfg`. Add error-state graphics and short prompts. No remote service is required. Depends on PD-TEC-001 and PD-TEC-004.
- **Expected gain / acceptance.** Common errors can be investigated without help. Simulate a missing file at launch, a timeout, a rejection, a failed map switch, and a lost window focus, 5 paths. A normal case shows clear feedback within 1 second. Every case can retry or exit. The exported diagnostic is readable and credential fields are zero.

## New and replacement assets and shared dependencies

- **Map and market environment assets.** 4 visual landmarks, 4 skyline silhouettes, a market door head and 4 stall icons, three ground materials, 3 railing variants, four shore and bridge-edge pieces, 3 replacement sets for resource crates, ironOre, and grass, small vegetation variants, and a contact shadow. Sources and open items are checked separately against `assets/maps/`, `mold/index`, `mold/SOURCES.md`, `mold/market/`, and the reference images in `source/`.
- **Event assets and motion.** Reuse the existing `human_defender_lander.glb`, `guardian_portal.glb`, `supply_package.glb`, and the blueprint and structure GLBs. Add landing legs and thrusters, three portal ornaments, crate locks, structure cracks, and shared collapse pieces. Prepare four-phase audio, boundary audio, confirm and fail, and buy and pickup feedback, and capture them in the game mix project.
- **Shared render data.** One quality-parameter set, voxel material and district configuration, a visibility mask, and object and particle caps. Spawn prompts, build ground, and turret-mount prompts share target resolution and the right to show an interaction. Original collision and authorized visibility of gameplay entities stay protected.
- **Shared events and counts.** Spawn, disconnect, structures, printing, and event settlement share a model of waiting, confirmed, canceled, failed, and outside permission. Deduplicate by screen sample and record sequence. Same-match state and reward checks across clients keep the server's actual source.
- **Shared evidence.** Verification in this chapter depends on a clean-room build fingerprint, a quality and device list, development and candidate entry marks, separable server ACK and input-to-picture measurements, pass and fail fixtures, and a real two-client recording.

## Current Rust failure list

- `slice::tests::activity_professions_use_their_own_confirmed_loadouts` expected an engineer SMG and actually got a laser gun. The confirmed design uses the laser gun. Under PD-TEC-006, check the old assertion and the full path that brings role equipment into the zone.
- `slice::tests::pistol_purchase_uses_the_weapon_merchant_and_twelve_gold` actually returns `not_near_merchant`. It expected `not_enough_gold`. Check the trade prompt and the fixture at the same counter and the same player position.
- `slice::tests::armor_reduces_the_pistol_and_body_armor_slows_the_step` asserts displacement `y=4.7749996`. Check the current trusted client speed model and where armor applies.
- `slice::tests::a_sixteen_map_is_rejected_and_a_published_map_reloads` hits `Option::unwrap()` on `None`. Check the current image-import, coordinate, visibility, and publish fixtures.
- `slice::tests::ammo_spend_puts_a_suppressed_budget_back_into_a_warning` and `slice::tests::kill_gold_suppresses_the_regen_budget` both expect 0 and actually get 3 at the same point. `slice::tests::warning_then_restore_replays_and_a_covered_body_is_crushed_without_kill_gold` did not get a warning. Check current regeneration eligibility, the resource budget, and the player-visible warning one by one.
- `dev_link::tests::two_clients_join_one_slice_and_the_log_reloads` reports `replay_mismatch`. It still fails single-threaded. Track replay consistency of the shared state on its own.
