# Neon voxel art and animation handoff

The target image is `source/Neon Voxel Paint Battle Arena.png` and the attachment from this conversation. Acceptance looks at the character silhouette, materials, city layers, guns, paint hits, and animation continuity in the actual game render.

## In the client

- The six existing character models load from `win/mold/skins`. A development quick-join shows the cyan-haired lead. Ordinary faction characters use the red, blue, and yellow soldiers. First-person hand colors match the character. Third-person guns use the right-hand bone socket.
- Characters keep the original idle, run, and climb. On the same skeleton they add backpedal, strafe both ways, move while holding a gun, aim idle, fire, reload, swing, jump, land, and hit reactions. Remote characters use the aim direction and downed state from the existing snapshot.
- The three event creatures are built from `source/monster_1.png`, `source/monster_2.png`, and `source/monster_3.png`: a violet-winged creature, a fortress beast, and a cyan bone dog. In a match they switch gait from the movement sync that already exists. Flight uses a wing-hinge animation.
- The scene adds a night gradient, warm and cool lights, shadows, brick and grass voxel materials, moving water, and a two-layer city silhouette. Weapons, tracers, pickup crystals, and cyan, pink, and yellow paint marks use the same visual language.
- Model height, camera anchors, and movement checks are separate. Arena tiles, attacks, and the event keep the existing gameplay data.

## Verification and still to connect

- `check_player_presentation.gd` checks the view, real hand-bone displacement, and animation routing. First-person occlusion, hit feedback, and the module check all passed.
- `render_art_review.gd` renders the asset-acceptance scenes with a real OpenGL client. It supports `arena`, `first`, `follow`, and `lineup`. Results are in `win/run/art-review`.
- The built-in browser can list Meshy workspaces. Page reads failed because the plugin has no network policy. Extra animations in this version were generated locally. After Meshy is available again, first collect in-place versions of armed run, backpedal, strafe, reload, and continuous fire, and on the same character verify the hand-bone grip, foot sliding, and animation blends.
- Camera framing, creature surface detail, environment lighting, and explosion layers still have visible gaps and need another pass against the concept art.

## 2026-11-23 art and animation pass

- Scene color moved to a deeper indigo night. Broad white in the environment was reduced. Cyan, magenta, and amber emitters stay as the focal points. Filmic tone mapping is on, so characters, neon guns, and distant silhouettes have a clearer light-and-dark range in the compatibility renderer.
- Armed idle adds a breathing motion on the shoulder, forearm, and torso. Fire adds recoil, recovery, and support from the off hand. Reload expands to five beats: take the magazine, insert it, and return to ready. All three are sampled from the original imported idle pose and still use each character's real skeleton and right-hand socket.
- Server protocol, movement and damage values, collision, map tiles, and weapon hit logic were not changed.
- Check: `tests/check_player_presentation.gd` passed, including animation routing for armed movement, backpedal, view switching, reload hand-bone displacement, jump, land, hit reaction, swing, and fire.
- Meshy access in the browser is still blocked by the built-in browser's network policy. Project characters, concept art, and account credits were not uploaded. After access returns, an externally imported animation must first be checked for the same skeleton, an in-place loop, the hand grip, and the license before it replaces the local animation layer.

## 2026-11-24 view and timing repair

- First person no longer removes only the local head. The full third-person body is hidden in first person, and the camera renders only a separate arm and weapon. Switching back to the over-the-shoulder view restores the body, the weapon on the hand socket, and the head mesh together.
- Local and remote characters both use the normalized `idle` and `run` in the `combat` animation library, so a remote character does not fall back to the imported GLB `run_001` with no controllable walk cadence. The normal run cycle moved from 0.53 seconds to 0.88 seconds. Backpedal and strafe slowed with it. Fire, reload, jump, land, swing, and hit-reaction lengths were each extended so they do not feel fast-forwarded.
- Check: `tests/check_player_presentation.gd` passed. It adds an assertion that an extra remote character must enter `combat/run` while moving, and it confirms that switching between first and third person does not leave a local full-body model behind.

## 2026-11-24 remote walk continuity

- Cause: remote snapshots repeated the same coordinate. The old logic returned to idle on every repeated snapshot, so `combat/run` could play only a very short fragment and the picture looked stuck in one pose.
- Fix: record the latest valid remote movement direction and keep the walk cycle inside a continuous window of up to 260 ms. Return to idle only after no new movement. The window affects only the presentation layer. It does not change network position, speed, or collision authority.
- Check: `tests/check_player_presentation.gd` passed. Besides the animation state, it asserts that the remote left-thigh bone has actually rotated after `combat/run` has played for 0.22 seconds.

## 2026-11-24 local body hidden

- Decision: the local player uses only the first-person arm and weapon view. The full local character model is no longer shown after F5. The imported character exposed a forward-leaning skeletal pose under the local follow camera and hurt the play view. Remote characters still use the full model and animations.
- F5 stays a non-destructive compatibility input. It does not switch or show the local body, and it does not change the aim or gameplay camera. Local melee and guns stay on `FirstPersonWeaponSocket`.
- Check: `tests/check_player_presentation.gd` passed. It covers the local body staying hidden after F5, the first-person weapon staying attached, and the local and remote walk-leg bones swinging.

## 2026-11-24 first-person tracers and asset boundaries

- The local bullet's presentation tracer starts from the muzzle in front of the camera and rebuilds its height along the current crosshair ray. Looking up or down no longer locks the tracer parallel to the ground. Hits, ballistic checks, and the server protocol keep the same logic.
- The full local character model stays hidden in first person. A network snapshot cannot show it again. First person keeps only the right hand, the weapon, and the fire effect in camera space.
- Character and scene design is limited to the existing lead, the red, blue, and yellow factions, the engineer, and the neon battlefield plates already in `source`. There is no need to upload design drafts or generate character assets with an external AI.

## 2026-11-24 creature animation and lobby display

- All three event creatures gained separate `attack` and `hurt` animations. The flying unit tucks its wings for a lunge and swings its tail. The bone dog pounces and whips its tail. The fortress beast drives its muzzle forward and rotates its core. An attack plays when an attack area first appears. A hit reaction plays when life falls. The short action is not covered by the run or idle cycle.
- The lobby map page no longer shows a fake "not connected yet" image. It uses the project's existing neon-paint battlefield and labels it, accurately, as the only map that is open. The arsenal no longer has a "model loading" placeholder. It previews a neon voxel silhouette that changes with the selected weapon. Entering the battlefield still uses the matching 3D weapon model.
- Check: `check_modules.gd`, `check_player_presentation.gd`, and the new `check_creature_animation.gd` all passed. The client was exported to the executable DevTools always launches, `win/client/build/pixelgame-client-current-player.exe`.

## 2026-11-24 creature visibility in a development match

- Fixed an empty creature list on development quick join. Quick join sets the local player to engineer, so there was no guardian owner the server could use to spawn creatures. In development builds only, the server now syncs one flying, one heavy, and one bone-dog display creature near the ship. All three are `Hold`. This does not change guardian assignment, spawn, or win rules for a production event.
- The server activity test passed. The build replaced `win/PixelGameServer.exe`. The old development server that was already running has stopped. Reopen the server from DevTools to see the newly synced creatures.

## 2026-12-01 neon night world, original music, and character edge light

- **Sky.** `presentation/neon_night_sky.gdshader` replaces the procedural sky. It keeps the measured zenith and horizon colours and adds a sparse twinkling star field, a cool moon, and a low pink-to-cyan city haze on the horizon. Ambient light still comes from a fixed colour, so the night-exposure numbers are unchanged.
- **City.** The skyline towers gain slowly blinking red rooftop beacons and vertical neon billboards in pink, cyan, amber, and violet, with an occasional flickering glyph (`presentation/neon_sign.gdshader`, one MultiMesh, no shadows). A second, darker ring of 36 towers sits well outside the map with sparse lit windows and roof signs for depth.
- **Air.** `presentation/neon_motes.gd` adds 70 tiny, dim, additive specks that drift around the player. They are smaller and darker than any gameplay marker.
- **Music.** Two original synthwave loops are composed note by note in `audio/neon_music_composer.gd` and rendered with additive synthesis (no samples, no third-party melodies): "Neon Drift" (lobby, A minor, 84 BPM, 23 s) and "Paint Riot" (match, D minor, 116 BPM, 17 s). Re-bake with `tests/bake_music.gd`. `tests/preview_music.gd` writes WAV previews to `run/music-preview` and prints levels (peak −5.1 dBFS on both). `audio/neon_music.gd` crossfades between them on a new **Music** bus when the lobby shows or hides. The settings page has a Music slider (default 80%).
- **Footsteps and landing.** `TemporaryAudio.play_footstep()` and `play_land()` give the local player alternating soft scuffs per stride (0.62 m walking, 0.95 m running) and a landing thud after a jump, on their own two-voice pool so they never steal hit or injury cues.
- **Character edge light.** `presentation/neon_rim.gdshader` is an additive rim overlay on every imported character, coloured per skin (blue team cyan, red team pink, yellow team amber, leads cyan, magenta, and violet). Hit feedback already saves and restores `material_overlay`, so hit flashes still work.
- Server protocol, gameplay values, collision, and map data were not changed.

## 2026-12-02 ledge traversal, jump, and reload pass

- **Cause of the climb errors.** The imported `climb_001` is a 3.5 s wall climb whose hips rise about one body height. It was squeezed into 0.55 s (6.4× speed) and played on top of the mover's own elevation, so the body rose twice: on a 1.6 m wall the feet reached 3.41 m before snapping back. Dropping down played the same clip backwards in 0.45 s.
- **Mantle.** `combat/climb` is the 0.9–3.4 s window of the take made in-place. The mover's elevation follows that window's own normalized hip curve (`CharacterArt.climb_rise`), and the duration scales with ledge height (`climb_up_duration`: 0.95 s for a 1.6 m wall). Horizontal travel happens in the second half, once the body is over the edge. Measured on the same wall: the feet peak at 1.68 m and finish at 1.64 m.
- **Drops.** Drops step off for 0.12 s, then fall under 14 m/s² (`drop_duration`, 0.60 s from 1.6 m), in a looping `combat/fall` pose (knees up, arms out), and finish with `land` plus the landing sound. Remote characters play `land` when their climb state goes from −1 to 0.
- **Jump.** Same apex, but airtime goes from 0.48 s to 0.62 s, so the jump no longer snaps up and down.
- **First-person reload.** The fixed 0.66 s tilt is replaced by a choreography that lasts the weapon's real reload time (0.5 s pistol through 5 s sniper): tilt in, magazine out, wait, magazine slammed in, rack, settle. Shotguns feed one shell at a time and pump. The gatling does a lower, heavier box swap. Each beat plays a new synthesized cue (`mag_out`, `mag_in`, `shell_insert`, `rack`).
- Check: `tests/check_ledge_traversal.gd` samples the real foot bones during a mantle and checks the drop curve. The full client suite gives 53 passed. The same 4 wording checks fail as before.

## 2026-12-02 detailed weapons

- Ten firearms now use Meshy-generated neon models (`activity/weapon_*_meshy.glb`, about 4k triangles, 2K texture): pistol, SMG, rifle, sniper, shotgun, slug shotgun, medic SMG, heal pistol, heavy gatling, and engineer laser. The knife, hammer, and grenade keep their block models because melee contact probes depend on those shapes.
- `tests/align_weapon.gd` bakes each model into the held-weapon convention (barrel +Y, sights −Z, grip at the origin). Meshy's muzzle-right concepts export with the muzzle toward −X, so these models were aligned with `flip`. Grip and bore fractions per gun are in the command history of this pass: pistols 0.30, SMGs 0.38, rifles and laser 0.40, sniper and shotguns 0.32, gatling 0.35.
- First person: the first-person hand socket points weapon +Z up on screen, the opposite of the body rig, so detailed guns turn 180° about the barrel there. They keep full length, ride slightly higher in the hand, and use per-gun scale and lift (`FIRST_PERSON_DETAILED_SCALE` / `_LIFT`; the gatling shrinks so its drum clears the crosshair). The block forearm and hand were slimmed so the gun reads first. The old rifle and laser "recoil detail" blocks are skipped on detailed guns. The shotgun muzzle point is now centred on the new barrel.
- `tests/render_art_review.gd` takes `PIXELGAME_REVIEW_WEAPON=<id>` to render any held weapon, and `PIXELGAME_REVIEW_PROBE=1` prints the gun's barrel and sight axes in camera space.

## 2026-12-02 full-body first person, creatures, and polish

- **First person uses the real character.** The local body stays visible with its head geometry stripped, and the camera sits at the head bone (`FULL_BODY_EYE_OFFSET`). It follows the body horizontally with a once-per-frame smoothed height so the gait does not shake it, and it stays identical across an F5 toggle. The tuned first-person rig (reload beats, recoil, swings) is kept, but its block arm meshes are hidden. `presentation/first_person_body_ik.gd` solves the character's own arms onto the rig with two-bone IK: right hand on the grip, left hand on the farthest reachable barrel point or the hammer's forward grip. In the local first-person body only, the stylized short arms are lengthened ×1.35 along their bones, and they are restored outside first person. Guns are held lower (`FULL_BODY_RIG_SHOULDER`) and long guns at 0.8× in this view. Melee tools use `FULL_BODY_RIG_SHOULDER_MELEE`.
- **Hammer.** The first-person swing heaves higher over the shoulder (78° wind-up, raised 0.22 m) and strikes with an accelerating, lower and further-forward finish plus a camera kick. The 0.24 s wind-up timing that melee contact relies on is unchanged. The imported handle is thinned to 45% and lengthened slightly below the grip (`HAMMER_HANDLE_THICKNESS`); the head and contact probes are unchanged. The block fallback handle matches.
- **Idle.** The full 15 s idle take now loops for every skin (the lead skins had it squeezed to 1.25 s, and standing poses were frozen on frame 0), with a slow glance, a weight shift, and arms angled 9° off the body.
- **Soldier proportions.** The red, blue, and yellow soldiers' collarbones are lengthened ×2 at load (`SHOULDER_WIDEN`), moving the arms outward. Only the hips carry animated position keys, so this holds in motion.
- **Creatures.** The flyer has a hinged jaw, a glowing throat, and a `Mouth` marker. Its 1.05 s breath attack rears back, thrusts, and opens the jaw at `FLYER_BREATH_AT` (0.44 s). The heavy beast pivots at the hips, rears on its hind legs, and slams at `HEAVY_SLAM_AT` (0.58 s) with a ring of dust cubes. The hound moves as one rig: crouch, leap, and jaw snap at `HOUND_BITE_AT` (0.46 s). All three have stronger hurt reactions; the heavy beast breathes and the hound wags in idle.
- **Breath fire.** New fire patches trigger the nearest flyer's attack and launch one voxel fireball per patch from its mouth at the jaw-open beat (`presentation/voxel_fireballs.gd`: glowing core, orange shell, ember corners, a cooling ember trail, and a bouncing burst on landing). Each patch's flames are held until its fireball lands; the hazard outline still shows at once. Patches that already exist when a client first joins do not replay. Ground flames are now stacked cube columns with a hot core (13 voxels per patch) that hop and flicker in whole steps instead of stretching.
- **Monster deaths.** A killing blow gives a white hit flash, the hurt pose, and a 0.13 s knockback away from the shooter with sparks. The body then breaks into its blocks, flung along the hit and spinning faster.
- **Ship landing.** `PlanetDefenseActivity::place_ship` lands the ship on a random tile whose whole 3×3 footprint is open ground (no wall, water, shop, or blocking cell), keeping the construction zone and monster pads on the map when the map is large enough. It falls back to the nearest clear tile to the centre. DevTools sessions use a fresh seed each event. Server tests cover blocked maps and variety.
- New review renders: `tests/render_character_lineup.gd`, `tests/render_creature_review.gd`, and `tests/render_breath_review.gd`; `render_art_review.gd` also takes `PIXELGAME_REVIEW_ROLE` and `PIXELGAME_REVIEW_SWING`.

## 2026-12-02 respawn character choice

- While picking a spawn point (the `Selecting` phase, including the first deployment), a panel docked on the left lists the three squad soldiers (Blue, Red, Yellow) and the three leaders (07, 03, Defective) as cards (`ui/respawn_character_picker.gd`). Each card is a live render of the actual in-game model, framed as a bust in its accent light, with the lobby cover as a fallback. Click a card or press 1–6; the map to the right stays clickable. The panel starts on the lobby's choice.
- The choice is applied to the local character and sent with the spawn click as a new `chooseSkin` message (`{"skin": 0..5}`, only when it changed). The server validates the index, stores it on the fighter, and includes `skin` in the actor rows other players receive; it is omitted while unset. Other clients rebuild that player's model when it changes. Players who never chose, and bots, keep the previous id-derived skin.
- Checks: `tests/check_respawn_character_picker.gd`; server test `skin_choice_tests`. `check_deployment_flow` now counts spawn requests specifically.

## 2026-12-02 stuck firing and side-launched bullets (client trust)

- **Root cause.** In third person the soldier aim pose places a free-floating `SoldierGrip` every frame. `play_local_weapon_fire` still treated that grip as a recoil joint: it saved its world position at the first shot and restored it before every later shot. The shot's launch point is read at that moment, so bullets left from wherever the player first fired. Once that point was more than 2 m away, the server rejected the shot message entirely: the animation and recoil played, no bullet fired, and the ammo stayed the same until the weapon was re-mounted. The pose-owned grip is no longer recorded or restored.
- **Client trust.** Shots reported with `clientAttack` are taken as fired: the server no longer gates them on reload or weapon-switch state, fire rate, or an empty magazine, and uses the reported muzzle offset exactly as sent (it only rejects non-finite numbers). Server-driven attacks (bots, legacy input) keep their limits. The client sends a fresh pose right before each shot and measures the muzzle from that reported position.
- **Live evidence** (real server and client, SMG held while strafing, `PIXELGAME_FIRE_DRILL=1`): before, server launch points were on average 1.09 m and up to 1.71 m from the shooter and drifting; after, all 200 shots were 0.63–0.68 m away (at the muzzle), with 200 of 200 fired and 0 dropped.
- **Debug drill** (development only): `PIXELGAME_FIRE_DRILL=1` holds the trigger at the weapon's rate and reloads automatically. `PIXELGAME_DRILL_STRAFE=1` strafes. The client prints `FIRE_TRACE` lines for each shot animation, server-confirmed ammo change, and owned-shot launch point. On the server, `PIXELGAME_FIRE_TRACE=1` prints each received shot and why one was dropped.

## 2026-12-06 barrel-true shots and Leader 03 hold

- **Shots leave along the barrel.** `shot_solution()` uses the held gun's muzzle axis, not the line from the muzzle to the crosshair, so the laser, tracer and bullet all follow the drawn barrel. The pose turns the barrel toward the aim, by up to 20° (`SoldierPose`, and `_converge_viewmodel` in first person). The measured deviation stays under 4°.
- **Pellets are drawn on the client.** `LocalCombat.pellet_directions()` spreads each pellet around the barrel; the shotgun fans 6 pellets across 60°. `clientAttack` carries the result as `shots: [[yaw, pitch], …]` (1–16 pairs). The server uses them as sent and does not re-roll the spread. Bots and legacy input still use the server's `shot_angles`. `SHOT_PATTERN` mirrors the server table, and `check_barrel_shots` fails if the two drift apart.
- **Leaders hold guns the soldier way.** Roles 3–5 hold guns on the `SoldierGrip` aim pose, keeping their clip's `rifle_ready` hand relation, so the run cycle no longer tilts the muzzle up. The support hand wraps each gun's measured handguard underside with a per-rig finger curl. Leader 03 holds long guns at 0.8× in third person (`CharacterArt.HELD_GUN_SCALE`).
- Details and measurements: `records/leader03/phase4/HOLD-AND-BARREL.md`.

## 2026-12-06 first person uses the third-person hold (preview)

- At the user's request, first person no longer has its own weapon or hammer pose. With `FIRST_PERSON_BODY_HOLD` (the default), the character holds weapons exactly as in the shoulder view, seen from the head:
  - firearms use the `SoldierGrip` aim pose and the same support hand;
  - Leader 03's hammer uses the animated hand socket.
- The separate first-person rig (the camera-space socket with `FirstPersonBodyIK`, the hammer tuned toward the eye, and the viewmodel turn) is kept in the code. Set `first_person_body_hold` to false on the view to get it back; the older checks that cover that rig do this.
- The camera sees no head and no upper arms. A shadow-only twin of the full mesh keeps both in the ground shadow, and other players see the whole body.
- The eye is lowered 0.15 m (`first_person_eye_drop`) so the chest-height gun is in frame at a level aim.
  - Swept 0 / 0.15 / 0.25 / 0.35 m: at 0 the gun sits below the view; from 0.25 the eye lands on Leader 03's right forearm, or inside the soldiers' chests.
  - The eye now follows the head up to 0.40 m sideways (`FIRST_PERSON_BODY_HOLD_DRIFT`, smoothed), up from 0.14 m. With the old limit, roles 3 and 5 left the eye inside their upper back while running.
- Still out of frame at a level aim: the low third-person pistol of roles 3, 4 and 5, and Leader 03's hammer (only the hand shows).
- Fixed in the same pass: a fault in the committed clip builder (`_clip`) made roles 3 and 5 run about 0.75 m ahead of their own position in every view. Their shared run recording starts 0.45 skeleton units forward, and the hips were pinned to that start. The hips are now pinned over the skeleton's rest position; for the other characters that is within about 1 cm of before. Probe: `tests/probe_head_lead.gd`.
- Checks: `tests/check_first_person_body_hold.gd`. Captures: `tests/capture_first_person.gd`, written to `records/leader03/phase4/first_person/`.

## 2026-12-06 Leader 03 magazine reload; no camera shake while moving

- **Leader 03 reload.** The support hand now pulls the magazine out, drops it (it falls to the ground), takes a fresh one from the left hip pouch and seats it, then returns to the handguard.
  - The magazine is cut out of the single-mesh gun at equip time (`presentation/magazine_reload.gd`, from boxes measured with `tests/probe_gun_profile.gd`). The gun files are unchanged.
  - The hand is driven by `SupportHandIK` on the pose's reload clock.
  - Leader 03 only: `MAGAZINE_RELOAD_SKINS`. Shotguns and the gatling have no magazine and keep the tuck.
  - Record and captures: `records/leader03/phase4/RELOAD.md`. Check: `tests/check_leader03_reload.gd`.
- **Camera.** Movement no longer shakes it. The first-person and shoulder cameras follow the rendered head lazily: still within ±5 cm per axis (`EYE_FOLLOW_SLACK`), pulled and eased only beyond that.
  - The run cycle used to move the view 6 cm peak to peak; it now moves less than 0.5 mm.
  - Hit shake and the firing kick are unchanged.
  - Check: `tests/check_camera_steady.gd`.

## 2026-12-06 top-down (F6) leans back 22°

- The F6 camera no longer looks straight down. It leans back 22° (`top_down_tilt_deg`), a slightly angled overhead in the spirit of Don't Starve, so models, buildings and terrain show a little of their south faces.
- What is unchanged:
  - The height above the focus is still exactly `TOP_DOWN_HEIGHT` (24 m).
  - The focus (player plus look-ahead) stays at the screen centre.
  - Screen-up is still world +Z, so WASD keep their screen directions.
- The camera now sits 9.7 m south of the focus. Its distance to the focus grows from 24 to 25.9 m (about 7% smaller on screen), the unavoidable cost of keeping the height.
- Follow-on changes:
  - Hit shake moves in the camera's own screen plane.
  - Crowns that fade to keep players visible are also tested along the tilted line of sight (3 m crowns, `TOP_DOWN_COVER_HEIGHT`).
  - Cursor aim already used the camera ray, so it needed no change.
- Check: `tests/check_top_down_view.gd` (now checks the lean, the exact height, and that the focus is centred).
- Captures at 0°, 22° and 30°: `records/leader03/phase4/top_down/`.

## 2026-12-06 Leader 03 head, walk lean, gait speeds; build wheel and blueprints

- **Head follows the aim.** `presentation/head_aim.gd` is a skeleton modifier on Leader 03 (`HEAD_AIM_SKINS`). It runs after the body clip and the soldier pose, before the support-hand IK, and points the head along the aim every frame: the yaw comes from the body, the pitch from the view. Gait nods, the idle glance and the shooting take's chin-down no longer show.
  - Standing, walking and running, the head stays within 0.1° of the aim (it was −13° standing and −22° walking).
  - A jump adds only a slight nod down (`JUMP_TILT`, 8°; it was −57°). For remote viewers, the jump and fall clips' neck and head are softened toward idle (`MESHY_JUMP_HEAD_SOFTEN`).
- **No backward lean on a slow walk.** The armed walk takes its legs and torso from the Walking take, not the shooting take, with the aiming arms on top. Spine lean on a walk is now +1° (it was −12°).
- **Sprint 1.3×, walk feet synced.**
  - Sprint moves at 1.3× the old speed (`main.gd RUN_SPEED_RATIO`, 3.25 m/s). The run clip keeps its playback rate (1.0), remote runners are paced against 3.25 m/s (`GAIT_RUN_SPEED`), and run footstep sounds are spaced 1.3× wider so their cadence is unchanged.
  - The walk mover stays at 1.5 m/s. Leader 03's walk clip covers 1.21 m/s at rate 1 (`WALK_CLIP_SPEED`), so it now plays at 1.24×, for local and remote players alike. Measured planted-foot speed is 1.51 m/s: no sliding.
  - Client-trusted: the server takes the reported pose, so no server change.
- **Build wheel (right mouse button with the slot 2 build tool).**
  - The player keeps walking while the wheel is open. Aim, fire and world clicks stay with the wheel.
  - A weapon slot key with the wheel open switches weapons and closes the wheel.
- **Blueprints survive a weapon switch.** Putting the build tool away used to silently drop the chosen blueprint, so after switching back, a click placed nothing until the blueprint was picked again. The choice is now kept: the preview hides while another weapon is out, and placement resumes on return to slot 2 (`_active_blueprint`).
- Checks:
  - `tests/check_leader03_head.gd`: head pitch, jump nod, walk lean, walk foot speed.
  - `tests/check_world_modal_input.gd`: wheel slot key, movement under the wheel.
- Probes: `tests/probe_leader03_gait.gd` and `tests/probe_build_after_switch.gd` (modes: plain, wheel, construct).

## 2026-12-06 bigger hammer

The held hammer has changed in three ways:

- **Handle length** is 1.8× its former visible length (`HAMMER_HANDLE_STRETCH` 2.5 → 4.5).
- **Handle thickness** is doubled (`HAMMER_HANDLE_THICKNESS` 0.45 → 0.9).
- **Head size** is 1.5× (`HAMMER_HEAD_SCALE`). The head grows about the point where the handle enters it, so it stays seated.

What stays where it was:

- **The grip.** It keeps its old distance below the head (`HAMMER_GRIP_STRETCH`), and the extra handle runs on past the hands. The swing, the first-person tuning and the left-hand position below the right are therefore all unchanged.
- **Melee reach.** The bigger head is visual only: the contact probes keep their places.

Checks:

- `tests/check_hammer_and_grips.gd`. Its length and grip contract now follows the constants.

Captures:

- Before/after: `records/leader03/phase4/hammer_handle/`.
- Made with `tests/capture_leader_hold.gd` and `PIXELGAME_HOLD_WIDE=1`.

## 2026-12-07 shop railing

- **Cause.** The shop rim was one Kenney `shop_wall` model per tile, never rotated. On the east and west sides it stood edge-on, so those sides read as a messy ladder.
- **Fix.** `presentation/shop_railing.gd` draws one continuous neon-voxel railing along the centre line of the rim tiles, in the market plaza palette:
  - a violet stone plinth with a cyan light strip;
  - indigo posts about every 2 m;
  - vertical bars, a mid rail, and a heavy top rail with a cyan strip under it;
  - amber lamps on the corner and gate posts;
  - a lit sill at each door.
  It is merged into one mesh per colour, so a 22 × 22 shop is about 6 draw calls.
- **Gameplay unchanged.** Each rim tile still records the `shop_wall` model's normalized height (2.8 m) in `_shop_wall_heights`, so collision, climbing and blueprint surfaces behave exactly as before. Doors are still open tiles.
- **Check.**
  - `render_flat_world_review.gd` now draws the baked shops and has a `close` mode (`PIXELGAME_REVIEW_DIST`).
  - `render_perspective_review.gd` takes `PIXELGAME_REVIEW_SHOP=<span>`.
