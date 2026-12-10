# Leader 03, phase 4: weapon hold and barrel-true shots

Covers the user's items 1–4 under "weapon alignment and holding pose" and the mandatory shooting-physics rule. Code paths are relative to `win/`.

## 1. Laser not parallel to the barrel, and shots bending toward the aim

**Root cause.** Projectiles were launched from the muzzle toward the crosshair target (`muzzle.direction_to(_sight_target())`). The laser and tracer drew that line, while the gun mesh pointed wherever the hand pose put it. Whenever the gun was not already on the aim line, the laser and bullets left at an angle to the barrel. Before this fix, the barrel was this far from the aim line:

| Who / view | Mean | Max |
|---|---|---|
| First person | about 7° | — |
| Leaders, shoulder and top-down | 14–43° | 63° |

**Fix: the barrel decides the shot.**
- `TemporaryView.barrel_direction()` is the muzzle marker's +Y axis. The guns are authored barrel along +Y, and `check_barrel_shots` confirms the drawn mesh is parallel to it.
- `shot_solution()` (yaw, pitch and launch point) is built from that axis, so laser, tracer and projectile are the same line along the barrel.
- Pellets: `LocalCombat.pellet_directions()` spreads each pellet around the barrel axis:
  - Single-projectile guns land inside a disc of `spread_deg`.
  - The shotgun fans its 6 pellets across 60°, centred on the barrel, at any barrel pitch.
  - `SHOT_PATTERN` mirrors the server weapon table, and a test fails if they drift apart.
- Client-Trusted Architecture: the client sends the pellet directions it drew as `clientAttack.shots: [[yaw, pitch], …]`.
  - The server uses them as sent. It checks only the format: 1–16 pairs of finite numbers.
  - The server no longer re-rolls spread for client shots; bots and legacy input still use `shot_angles`.
  - This removes server work rather than adding any.
  - An older server ignores the field and still fans around the reported (barrel) aim.

**Pointing the barrel at the aim.** The rule is "as close as possible; a deviation is acceptable".
- **Third person:** `SoldierPose` turns the gun about the grip toward the sight target, at most 20°. It skips this for the hammer, while reloading, and inside 0.5 m.
- **First person:** `_converge_viewmodel()` does the same for the viewmodel arm.
- Turning about the grip moves the muzzle, so both take three passes, each re-aiming from where the muzzle landed. One pass left up to 5° on near ground targets.
- **Result** (`client/tests/check_barrel_shots.gd`, all 6 roles × 3 views × 9 guns × still/moving × 3 pitches):
  - The shot equals the barrel within 0.01°.
  - The barrel-to-aim deviation is far under the 4° FAIL limit:

| View | Mean | Max |
|---|---|---|
| First person | 0.01° | 0.17° |
| Shoulder | 0.03° | 0.41° |
| Top-down | 0.02° | 0.09° |

## 2. Left-hand support grip

**Findings**
- The old finger curl (`CURL_AXIS`) bent fingers about an axis that disagrees with the authored grips on every shipped rig. Agreement measured −0.83 to 0.58 (`client/tests/probe_finger_curl_axis.gd`). On some rigs it opened the hand instead of closing it.
- The support wrist was aimed at a point, with no hand orientation. The palm could face anywhere.
- Leader 03 v3 is slim: the left arm reaches 0.32 m. The catalog guns are about 1.3 m long, so the handguard sat 0.37–0.41 m from the left shoulder, out of reach.

**Fix** (`client/presentation/first_person_body_ik.gd`, `_wrap_grip`, `_hand_frame_for`, `_underside_contact`, `_wrap_entries`)

1. *Contact spot.* The client measures each held gun's underside in grip space. It uses the rearmost slim section of the handguard between 22% and 48% of the gun's forward reach, nearest the short support arm.
   - Pump guns are authored separately (`SUPPORT_AT = {"shotgun": 0.31}`). Their slim receiver would otherwise win over the pump. Measured underside profile, in 40 bins across the reach: receiver bin 8 −0.010 m, pump bins 11–18 +0.020 to +0.077 m.
2. *Hand frame per rig.* Measured from the skeleton:
   - Fingers point along hand→Middle1.
   - The palm normal is the way the middle fingertip travels when the authored `rifle_ready` grip closes.
3. *Placement.* The palm is put against the lower near-side of the handguard. The hand is rolled 35° about the barrel and moved 12 mm to that side, so the fingers close up the far side instead of sticking up over the top. The shoulder camera had shown them sticking up.
4. *Curl.* Fingers curl about each rig's own `fingers × palm` axis (`WRAP_CURL` 0.7 / 0.8 / 0.6 per joint). The thumb takes the authored `rifle_ready` pose. The old `CURL_AXIS` remains only as a fallback for rigs without finger bones.
5. *Weapon size, under the design authority in section 5.* Leader 03 holds long guns at 0.8× in third person (`CharacterArt.HELD_GUN_SCALE = {"hero2": 0.8}`).
   - Pistols, the hammer and first person keep their size.
   - Shots are unaffected, since the muzzle marker scales with the gun.

**Result.** These are honest limits.
- **Rifle and SMG-type guns:** the left hand sits on the handguard with the fingers wrapped over it. The contact is about 5 cm beyond full arm extension. The IK stops at full reach, so the hand rests at the back of the handguard.
- **Shotgun:** the hand reaches the rear edge of the pump, not its middle. Shoulder to the pump's middle is 0.39 m, against 0.32 m of reach. Moving it further needs a shorter gun or a longer arm.
- **Engineer laser:** the hand cups the receiver underside, ahead of the trigger block.
- **Pistol:** two-handed cup grip, as before.

Captures: `phase4/hold/`, plus the contact sheet `hold_detail.png`. It shows rifle, shotgun, laser and pistol while running, in the left-side and front three-quarter views. Regenerate them with:

```
PIXELGAME_HOLD_WEAPONS=rifle,shotgun,activity_engineer_laser,pistol PIXELGAME_CHECK=res://tests/capture_leader_hold.gd
```

## 3. Muzzle tilting up while moving

**Root cause.** Leaders (roles 3–5) have no soldier motion library. Their gun rode the animated right-hand socket, so the run and walk clips tilted the gun up with the arm swing.

**Fix.** Leaders now use the same `SoldierGrip` aim pose as the soldiers (`SoldierPose.leader`).
- The grip is placed from body yaw and pitch.
- The right wrist is put where the clip's `rifle_ready` frame holds the gun (`_measure_leader_hold`, `_hold_leader`).

Measured in the capture: barrel-to-aim deviation while moving is 0.04–0.06° (`HOLD … barrel-aim` lines), against up to 63° before.

## 4. Stiff upper body while moving

The aim pose drives only the arms and the gun. The leader's clip still animates spine, chest and shoulders under it, so the upper body keeps its run sway while the gun stays on target. This one needs the user's own eye in play. It is not a measured pass.

## 5. Verification

- Server: `cargo +stable-x86_64-pc-windows-gnu test --target-dir target-gnu` passes. New tests:
  - `client_pellet_directions_are_used_as_sent`
  - `client_shots_field_is_size_and_format_checked`
- Client: the full `client/tests/check_*.gd` suite (63 checks) ran on 2026-12-06. The checks that cover this work pass:
  - `check_barrel_shots`, `check_player_presentation`, `check_hammer_and_grips`, `check_combat_render_clearance`, `check_fire_feedback`, `check_weapon_mount_transition`, `check_top_down_view`, `check_leader03_cloth`.
  - Two of these were updated to the new rules:
    - `check_player_presentation` now asserts shot = barrel and barrel within 4° of the aim, and lets the pose settle 4 frames.
    - `check_hammer_and_grips` now measures the support hand against `support_target()`, the measured wrap spot, instead of the old fixed handguard share.
- Five checks fail, and the failures are not caused by this work:
  - `check_activity_controls`, `check_key_bindings`, `check_loot_transfer_feedback` and `check_shop_panel` load only UI scripts this work did not touch.
  - `check_field_claim` ("Releasing F must cancel unpacking") fails the same way with this work's `main.gd` line removed.
  - They come from the uncommitted UI work already in the tree.

Notes:
- MSVC is not installed on this machine. The server is built with the GNU toolchain into `server/target-gnu/`, which is now gitignored.
- The release server was rebuilt with the GNU toolchain and installed as `server/target/release/dev-server.exe`, so DevTools runs it. The previous MSVC build is kept beside it as `dev-server.msvc-2026-12-04.exe.bak` for rollback.
