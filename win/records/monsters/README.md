# Monster models: block-kit pipeline and verification

The hound (`monster_dog_v2`, Cyan Bone Hound) and the heavy (`monster_heavy_v2`, Citadel Beast) are
built from blocks in Blender by script. The flyer is still the procedural voxel dragon in
`client/presentation/voxel_creature_art.gd`, now with its own run and death clips.
Design references: `../../../source/怪物1.png` (flyer), `怪物2.png` (heavy), `怪物3.png` (hound).

## Build

```
cd win/tools/monsters
./run.sh heavy "idle@0.5@side;attack@0.58@side" heavy_sheet   # build + Eevee preview sheet
./run.sh hound "run@0.25@side" hound_sheet
```

Output goes to `records/monsters/build/`. Copy `monster_{heavy,dog}_v2.{glb,json}` to
`client/mold/activity/`, then run `godot --headless --path client --import`.

- `blockkit.py`: `Model` (bones, boxes, mirror, markers, clips), the pixel-tile atlas
  (albedo + emission, 44 px/m), the bake and the glTF export (one NLA track per clip, 30 fps).
- `quad.py`: planar two-bone leg IK and gait foot paths for four-legged walking.
- `heavy.py`, `hound.py`: the models and their clips.
- The JSON sidecar lists blocks (for the shatter), markers (`Mouth`), clips and event beats
  (`impact`, `shatter`), which the client reads through `CreatureArt.event_time`.

## Rules learned the hard way (also from Leader 03)

- Clip lengths must be whole 30 fps frames. The kit raises an error otherwise, because a
  fractional length pops at the loop seam.
- Every bone shares one rest orientation, so rotation keys mean the same thing in Godot.
- Match the gait to the server's ground speed: the hound runs 2 tiles/s, the heavy and the flyer
  move 1 tile/s (half on wire). `CreatureArt.AUTHORED_SPEED` records the speed each run clip is
  authored for. The client scales the clip by smoothed on-screen speed ÷ authored speed,
  clamped to 0.45–1.6. Server motion is straight-line Euclidean, so diagonals are not √2 faster.
- Keep emission low (0.55–0.8 at the source, ×1.6 in game). Above that, crystals blow out to white.
- Verify on the real game mount, not only in Blender previews.

## Clips

| kind  | idle | run | attack (special) | hit clip | hurt | death |
|-------|------|-----|------------------|----------|------|-------|
| heavy | 2.4 s | 0.667 s walk | stomp 1.167 s | `attack_gore` 0.9 s | 0.4 s | 1.6 s, shatter at 1.3 s |
| dog   | 2.0 s | 0.4 s transverse gallop (2 m/s) | pounce bite 0.833 s | `attack_claw` 0.7 s | 0.367 s | 1.3 s, shatter at 1.05 s |
| flyer | yes | 0.7 s wing beat | fireball | — | yes | 1.2 s tumble, shatter at 0.92 s |

The client (`temporary_view.gd`) chooses the clip from the server's per-monster hit clocks:

- `biteStartedAtMs`, and `lastSkillMs` for the heavy, play the special attack.
- The other hit clocks play the hit clip.
- A clock that changes on more than 3 monsters in one snapshot is a bulk reset, not a hit.

On death the model plays its death clip and then breaks into its posed blocks, at most 150
pieces (50 when debris is already heavy), which reuse the shared debris system.

## Hound head and gallop

The skull is 1.2× scale with angry V brow plates, slanted dark sockets with cyan glow, nasal
slits, cheek spikes, swept horns, long upper canines over a jagged tooth row and a cyan throat.
The run clip is a transverse gallop:

- Footfalls: HL 0, HR 0.10, FR 0.45, FL 0.55; duty factor 0.32.
- A gathered suspension phase.
- Spine flex of ±7° at chest and hips.
- The tail streams behind.

## Flyer

The flyer cruises at 2.7 m (`FLYER_HOVER`, three times the old 0.9 m). Its death clip is authored
from 0.9 m, so the view dives the body down to 0.9 m while the clip plays, and it still hits the
ground at 0.86 s.

`_merge_parts` merges each pivot's blocks into one vertex-coloured mesh. That takes about
440 draw calls down to about 20. `voxel_parts` metadata keeps the per-block boxes for
aiming, shatter and selection.

## Monster collision (server, `activity.rs`)

Body radii are 0.42 tiles for the dog, 0.78 for the heavy and 0.60 for the flyer. Collision has
three parts:

- **Step avoidance** (`CrowdSnapshot`, `avoid_crowd`): a step that would press into another body
  is refused. The rule depends on that body:
  - A body heading for the same goal blocks at contact, measured where it stands. Only a
    body walking away from the mover is measured where it will be. The monster waits in the
    queue, with no slide and no step, instead of crushing the pack.
  - A body that is idle, or heading somewhere else, blocks only inside 85%. The mover shoulders
    it aside, as idle RTS units make way, and may slide round it when that gains ground.
- **Separation** (`separate_monsters`): bodies touching within 10% (the slop) are left alone.
  Deeper overlaps are pushed half the way to 95% each tick. A body standing still takes the
  whole push from one walking through. Otherwise the push is shared by weight (heavy 3,
  others 1). A push never enters a blocked tile.
- **Spawning** (`free_spawn_spot`): a new monster appears at the nearest free spot round its
  pad, not inside the pack waiting there.
- **Crowd arrival**: an RTS move that bumps into a resting unit closer to its goal has arrived,
  but only when that unit itself arrived at (about) the same destination (`arrived_at`), and
  only inside the disc the group sharing that destination needs.

### Group right-click (several units, one move order)

Symptom: a selected clump given one right-click left some units stopped on the way. Clicking
again sent them on in batches. Causes and fixes:

- **Same-order units blocked each other in a cycle.** Every unit counted every neighbour on the
  same order as a queue it had to wait behind, so units side by side waited on each other and
  none took the first step. Now a unit queues only behind a group-mate nearer the goal. That is a
  strict order: the front unit always walks, and the rest follow.
- **Crowd avoidance ended the move.** The "cannot get closer → stop" check ran after crowd
  avoidance, so a unit waiting in the queue counted as stuck and gave up. Only the ground (walls,
  the BuildUp perimeter) can end a move now; a group-mate in the way is waited for.
- **Any idle unit counted as "the destination".** Touching an idle bystander, or the tip of a
  queue that reached the pack from one side, ended the move. Now see Crowd arrival above.
- **Formation ("magic box", `move_monsters_then_idle`).** A compact selection (≤ 10 tiles across)
  clicked outside itself keeps its shape: each unit heads for the click plus its offset from the
  group centre. A unit whose spot is walled off falls back to the clicked point (`rally`). A
  spread-out group, or a click inside the group, gathers on the clicked point.
- **Wall slide** (`integrate_motion`): a slanted step into a wall keeps the part along it, so a
  unit rounds a wall corner instead of stopping dead.

Limit: there is no pathfinding. A goal directly behind a large obstacle (e.g. the far side of the
lander's BuildUp perimeter) is still unreachable on a straight line, and those units stop at it.

Test: `a_selected_group_reaches_a_right_click_together` gathers all 20 hounds, then all 20 heavies,
and sends each group three ways with one order; every unit must stop at its own spot.

Measured live on a 131-monster world:

- A 59-monster RTS rally settles with no pair inside 80% of their radii; the closest pair is
  at 91%.
- Units leave a packed pad.
- A heavy at the front of a pack waiting on the lander rim gets back out through the queue.

### Why crowds used to jitter, and the rules that stop it

- Separation pushed a queued body back, and it stepped into the gap the next tick. The slop
  and stop-at-contact queueing fix this.
- A waiting body counted as "resting", so its queue-mates shouldered into it. Resting now
  means stance only.
- Prediction errors made the blocker flip between "queue" and "yield".
- Spawns appeared inside the pack.

`settled_crowds_hold_still` holds a rally and a 92-body waiting pack to zero reversals. Use
`TRACE_ID=<id>` to print one monster's tick-by-tick movement in test builds.

On the client (`_advance_monster_slides`):

- A stopped monster on its own tile is drawn as being nudged. That means no run clip, no
  turning, and its position eased over 0.25 s.
- Slower motion (under 0.35 m/s) is also a nudge.
- The stale speed is dropped after 160 ms with no new position.
- A walker that ran ahead of a late snapshot waits rather than stepping back.
- The run and idle clips are held for at least 0.35 s.
- Facing turns smoothly and only at a real walking pace.

`probe_monsters_live` measures rendered back-and-forth, facing flips and clip flicker. Results
in game, with 150–290 monsters:

| crowd | bodies that shake |
|-------|-------------------|
| waiting pack | 0 of 120–203 |
| settled rally | 0 of 85–112 |

The one outlier was a single 2.5 cm wobble while late arrivals were still joining.

Flyers collide only with flyers. The developer showcase is exempt.

This runs on the server because monster movement is already the server's autonomous simulation,
and every client must see the same positions. Cost: a tile-bucket hash plus neighbour checks,
O(n) for spread-out packs, for both separation and step avoidance. Unit tests are in `separation_tests` and
`a_rallied_pack_settles_apart_and_units_leave_a_packed_pad`. The second covers a rally, a pad
exit, a pack pressing on the BuildUp rim (apart and standing still), and a way back out
through it.

## Frame rate in big fights

The biggest lever is a **population cap**: `MAX_MONSTERS_PER_GUARDIAN = 20` living monsters per
guardian, like an RTS supply cap (`spawn_due_monsters`). At the cap a spawn is skipped, not saved
up, so a fallen monster is replaced one spawn interval later, never in a burst. Without the cap
the pads spawned for the whole BuildUp, and at 324 monsters the game ran at 53–57 fps.

In game the dev player holds all three guardian roles, so 60 monsters: about 103 fps at
2560×1440, with no frame spikes.

Further steps, when more monsters are wanted:

- compact position-only network updates;
- animation and shadow LOD by distance;
- instanced crowds.

Other measures:

- Above 60 monsters the server sends the activity block on every 3rd vision line (20 Hz). The
  other lines carry `"activitySuperseded":true`.
- The client drains the link within an 8 ms parse budget per frame. In a backlog it keeps only
  the newest activity.
- The client builds at most 12 new monster bodies per update.
- `get_meta` calls are guarded with `has_meta`. A missing key logged an error that cost 34 ms.
- Live at 2560×1440 with about 165 monsters: 81–84 fps, with no frame spikes or errors.
- Probes: `client/tests/probe_perf_live.gd`, `probe_network_burst.gd` and
  `probe_monster_build_cost.gd`.

## Verification

- `client/tests/render_monster_v2_review.gd` checks clip sets, loop flags, frame-exact lengths,
  posed block counts, the Mouth marker and the impact beats. It renders sheets to `godot/`.
  Run it with `PIXELGAME_REVIEW=rest|heavy|dog|flying`.
- `client/tests/probe_monsters_live.gd` runs against the live dev server on 127.0.0.1:17660. It
  drives the guardian's own monsters through these checks:
  - walking: server speed, and gait rate near 1.0 for each kind;
  - stopping;
  - flyer altitude;
  - a settled rally pack with no bodies overlapping;
  - a pounce;
  - structure hits, when the map has a structure;
  - deaths and shatter.

  It saves frames to `live/`. The view's follow camera is paused for each still.
