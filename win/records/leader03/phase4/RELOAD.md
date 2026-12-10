# Leader 03 magazine reload, and a steady camera while moving

Date: 2026-12-06. Scope: Leader 03 (skin `hero2`) only. The other leaders keep the old tuck-only reload.

## What was wrong

- **Magazine never moved.** Leader 03's guns are single meshes with no separate magazine, so on reload the gun only tucked and rolled.
- **Left hand let go.** It was released for 1.6 s and fell back to the clip pose.

## What it does now

`presentation/magazine_reload.gd` cuts the magazine out of the held gun when the gun is equipped. The gun file is not changed:
- It uses an authored box in held-weapon space, measured with `tests/probe_gun_profile.gd`.
- The magazine becomes its own `Magazine` node.

The support hand (`SupportHandIK`, `first_person_body_ik.gd`) then works the magazine on the reload's own clock (`SoldierPose.reload_progress()`, scaled to the weapon's real reload time):

| t | hand | magazine |
|---|---|---|
| 0–0.12 | handguard → magazine | on the gun |
| 0.14 | grips it | taken into the hand |
| 0.16–0.30 | pulls it out along the well | in the hand |
| 0.30 | lets go | drops, tumbles, lies on the ground about 1 s |
| 0.30–0.45 | to the left hip pouch | none |
| 0.48 | at the pouch | fresh magazine in the hand |
| 0.52–0.68 | brings it under the well | in the hand |
| 0.68–0.76 | seats it (accelerating) | in the hand |
| 0.76 | holds while it locks | seated |
| 0.82–1.0 | back to the handguard | seated |

- **Guns covered:** rifle, SMG, sniper, engineer laser (energy cell), medic SMG, and pistol (the magazine leaves through the grip).
- **No magazine:** shotguns and the gatling keep the tuck.
- **The gun:** comes in and cants for the whole change (`MagazineReload.tuck`).
- **Gating:** only for skins in `MAGAZINE_RELOAD_SKINS` (`["hero2"]`, in `temporary_view.gd`).

**Rollback.** Set `MAGAZINE_RELOAD_SKINS` to `[]`. Without a magazine, the old hand release returns.

## Camera: no shake while moving

**Cause.** In first person and in the shoulder view, the camera follows the rendered head. The shoulder camera is a child of the same eye camera. The old per-frame lerp passed the gait's bob and sway into the view: 6 cm peak to peak when running, 2 cm when walking.

**Fix.** The follow is now *lazy*:
- The camera holds still while the head stays within ±5 cm of it on each axis (`EYE_FOLLOW_SLACK`).
- It is only pulled by movement beyond that, such as a lean, crouch or landing, and the pull is eased (`EYE_FOLLOW_TAU` 0.2 s).
- Hit shake (`HitFeel`) and the firing kick are unchanged.

This applies to every character, since the camera code is shared.

## Verification

**`tests/check_leader03_reload.gd`** (PASS). It covers the rifle, SMG and pistol in three views: shoulder, first person, and first person looking down. It checks that:
- the magazine stays in the hand while carried (wrist to magazine centre 4.9–5.4 cm, constant);
- the magazine is hidden between the drop and the fresh one;
- the dropped copy falls;
- the magazine is seated exactly at rest afterwards;
- the hand is back on the handguard (≤ 1 mm).

With an output folder, it also writes frames.

**`tests/check_camera_steady.gd`** (PASS). Peak-to-peak camera movement after settling, over 2 s:

| | before | after |
|---|---|---|
| walk | 1.4–2.0 cm | ≤ 0.4 mm |
| run | 5.7–6.3 cm | ≤ 0.3 mm |
| a hit (both views) | | still moves the camera 8–11 cm |

**Captures** are in `reload/`:
- `rifle_shoulder_high_sheet.png`: 13 frames across the rifle reload.
- `rifle_t22_pull.png`, `rifle_t40_drop.png`
- the SMG and pistol sheets
- `rifle_first_person_down_sheet.png`

## Open point

**First person.** The first-person view uses the same hold as third person, as requested, and that hold follows the aim pitch. So the magazine work happens below the bottom edge of the frame, even when looking down: the player sees only the muzzle cant. Showing it in first person needs a first-person raise of the gun during reload. That would be a first-person-specific animation, which was deferred.
