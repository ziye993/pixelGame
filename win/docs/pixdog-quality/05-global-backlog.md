# PixDog global optimization backlog

169 independent tasks. IDs are stable references across phases. Ranks in the table run from 1 to 169. The same priority is ordered across modules. Effect, cost, and the acceptance bar for each task are in the linked card.

P0 through P4 are set first by release blockers and by the effect on overall quality. Inside a tier, prefer how often players touch it, the first-time experience, and the effect on control and on reading information, then the current gap, reuse, delivery cost, and long-term performance. Close items prefer a foundation state or a shared capability that can be accepted first. Rank is the investment priority. Execution may split acceptance by prerequisites and may be built in parallel.

Layers of the same flow are accepted separately. For example, a production join has TEC-001 accept the release-configuration boundary and UI-001 accept that a player can finish the action from the entry. FLW-002 accepts recovery meaning and HUD-040 accepts the prompt the player sees. First-scene occlusion has FLW-001 accept the spawn path, WLD-004 accept the geometry, and CHR-001 accept the view model. Implementation reuses shared state so parallel work does not grow incompatible logic.

Phase A is baseline and blockers, B is the main path and the sample, C is rollout across all content, D is exception and scale review, and E is the release candidate. Whether an E optional enters the release package depends on resources and regression results. Evidence state, schedule, and the full fields are tracked on the task card.

The Implementation record column links to the wave that changed and verified that item. An em dash means implementation evidence is not linked yet. Closing an item uses the full acceptance conditions on its card. After a new wave record is added, run `py -3 win/tools/update_quality_index.py` to refresh the links.

## P0 Release and core-experience blockers · 26 items

| Global order | ID | Item | Planned batch | Implementation record |
| ---: | --- | --- | --- | --- |
| 001 | [PD-TEC-006](04-world-flow-technical.md#pd-tec-006--regression-gates-for-core-behavior-replay-and-client-prediction) | Regression gates for core behavior, replay, and client prediction | A | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) · [10](../27-PIXDOG-QUALITY-WAVE-10.md) |
| 002 | [PD-TEC-001](04-world-flow-technical.md#pd-tec-001--production-player-entry-and-the-development-entry-boundary) | Production player entry and the development-entry boundary | A | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 003 | [PD-UI-001](03-interface-hud.md#pd-ui-001-accessible-regular-distribution-entrance) | A normal release entry can join a match | B | — |
| 004 | [PD-FLW-001](04-world-flow-technical.md#pd-flw-001--first-entry-and-a-readable-spawn-camera) | First entry and a readable spawn camera | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [3](../20-PIXDOG-QUALITY-WAVE-3.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 005 | [PD-CHR-001](02-combat-character-audio.md#pd-chr-001-visual-shoulder-behind-camera-and-mask) | View model, over-the-shoulder camera, and occlusion | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 006 | [PD-HUD-001](03-interface-hud.md#pd-hud-001-moves-development-diagnosis-from-open-hud) | Move development diagnostics out of the public HUD | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 007 | [PD-HUD-002](03-interface-hud.md#pd-hud-002-inner-life-and-treatment-table) | In-match life and healing status | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [7](../24-PIXDOG-QUALITY-WAVE-7.md) |
| 008 | [PD-HUD-005](03-interface-hud.md#pd-hud-005-weapons-bar-cartridges-and-ballistic-information) | Weapon bar, magazine, and reserve ammunition | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [7](../24-PIXDOG-QUALITY-WAVE-7.md) |
| 009 | [PD-CMB-001](02-combat-character-audio.md#pd-cmb-001-effective-firing-and-rejection-of-diversion) | Separate a valid shot from a rejected one | B | [7](../24-PIXDOG-QUALITY-WAVE-7.md) |
| 010 | [PD-CMB-002](02-combat-character-audio.md#pd-cmb-002-origin-of-hit-wounded-and-shot) | Source attribution for hits, damage, and kills | B | [7](../24-PIXDOG-QUALITY-WAVE-7.md) |
| 011 | [PD-UI-004](03-interface-hud.md#pd-ui-004-connect-load-overtime-and-return) | Connect, load, timeout, and return | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) |
| 012 | [PD-FLW-002](04-world-flow-technical.md#pd-flw-002--disconnect-diagnosis-retry-and-recovery) | Disconnect diagnosis, retry, and recovery | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 013 | [PD-HUD-040](03-interface-hud.md#pd-hud-040-monitorable-network-status-feedback) | Network-status feedback the player can act on | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 014 | [PD-UI-024](03-interface-hud.md#pd-ui-024-modular-input-loss-of-focus-and-mouse-capture) | Modal input, focus loss, and mouse capture | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) |
| 015 | [PD-HUD-006](03-interface-hud.md#pd-hud-006-combat-alert-queue-and-actionable-errors) | Combat prompt queue and actionable errors | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) |
| 016 | [PD-CMB-003](02-combat-character-audio.md#pd-cmb-003-multi-purpose-budget-and-vision-border) | Multiplayer effect budget and vision limits | B | [7](../24-PIXDOG-QUALITY-WAVE-7.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 017 | [PD-UI-018](03-interface-hud.md#pd-ui-018-resolution-hyperwide-and-panel-safety-zone) | Resolution, ultrawide, and panel safe area | B | [6](../23-PIXDOG-QUALITY-WAVE-6.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 018 | [PD-AUD-001](02-combat-character-audio.md#pd-aud-001-volume-bus-mixover-and-settings) | Volume buses, mix headroom, and settings | B | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 019 | [PD-HUD-021](03-interface-hud.md#pd-hud-021-remove-the-debug-command-and-compression-control-panel) | Split event debug commands out and compress the control panel | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 020 | [PD-UI-019](03-interface-hud.md#pd-ui-019-pause-continue-to-return-to-the-lobby) | Pause, resume, and return to the lobby | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 021 | [PD-FLW-003](04-world-flow-technical.md#pd-flw-003--ordinary-death-guardian-return-and-event-spectating) | Ordinary death, guardian return, and event spectating | B | [3](../20-PIXDOG-QUALITY-WAVE-3.md) |
| 022 | [PD-FLW-004](04-world-flow-technical.md#pd-flw-004--event-interruption-and-recovery) | Event interruption and recovery | A/D | — |
| 023 | [PD-TEC-003](04-world-flow-technical.md#pd-tec-003--input-to-picture-latency-network-acknowledgment-and-verification-budgets) | Input-to-picture latency, network acknowledgment, and verification budgets | A/D | [8](../25-PIXDOG-QUALITY-WAVE-8.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) · [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 024 | [PD-TEC-002](04-world-flow-technical.md#pd-tec-002--a-valid-capacity-trial-with-500-actual-participants) | A valid capacity trial with 500 actual participants | D | [8](../25-PIXDOG-QUALITY-WAVE-8.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) · [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 025 | [PD-TEC-005](04-world-flow-technical.md#pd-tec-005--a-shippable-asset-rights-ledger) | A shippable asset-rights ledger | A/E | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 026 | [PD-TEC-004](04-world-flow-technical.md#pd-tec-004--a-clean-reproducible-windows-package-and-a-frozen-manifest) | A clean reproducible Windows package and a frozen manifest | A/E | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |


## P1 A clear lift in play and first impression · 111 items


| Global order | ID | Item | Planned batch | Implementation record |
| ---: | --- | --- | --- | --- |
| 027 | [PD-WLD-004](04-world-flow-technical.md#pd-wld-004--scene-geometry-climbable-edges-and-camera-occlusion) | Scene geometry, climbable edges, and camera occlusion | B/C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 028 | [PD-HUD-010](03-interface-hud.md#pd-hud-010-astrological-readability-and-pattern) | Crosshair readability and mode state | B/C | [5](../22-PIXDOG-QUALITY-WAVE-5.md) |
| 029 | [PD-HUD-039](03-interface-hud.md#pd-hud-039-combat-hud-readable-in-bright-background) | Combat HUD readable frame by frame on a bright background | B/C | [12](../29-PIXDOG-QUALITY-WAVE-12.md) |
| 030 | [PD-UI-020](03-interface-hud.md#pd-ui-020-setup-page-entry-and-options-navigator) | Settings entry and option navigation | B/C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 031 | [PD-UI-022](03-interface-hud.md#pd-ui-022-keys-sensitivity-and-conflict-tips) | Keys, sensitivity, and conflict prompts | B/C | [9](../26-PIXDOG-QUALITY-WAVE-9.md) · [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 032 | [PD-HUD-035](03-interface-hud.md#pd-hud-035-interface-for-birth-selection-and-countdown) | Spawn select and countdown prompts | B/C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 033 | [PD-HUD-037](03-interface-hud.md#pd-hud-037-suppression-safe-zone-protection-and-other-control-states) | Suppression, safe zone, protection, and other control states | B/C | [12](../29-PIXDOG-QUALITY-WAVE-12.md) |
| 034 | [PD-WLD-013](04-world-flow-technical.md#pd-wld-013--visual-bounds-for-build-immunity-and-service-zones) | Visual bounds for build, immunity, and service zones | B/C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 035 | [PD-CMB-004](02-combat-character-audio.md#pd-cmb-004-type-of-impact-and-avoidance) | Hit-marker type and fade | B/C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 036 | [PD-UI-023](03-interface-hud.md#pd-ui-023-audio-and-image-comfort-options) | Audio and picture comfort options | B/C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 037 | [PD-UI-021](03-interface-hud.md#pd-ui-021-display-applications-retreats-and-durability) | Apply, revert, and persist display settings | B/C | [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 038 | [PD-CMB-005](02-combat-character-audio.md#pd-cmb-005-layout-anchor-points-and-consolidation-of-injury-figures) | Damage-number layout, anchors, and merging | B/C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 039 | [PD-CMB-025](02-combat-character-audio.md#pd-cmb-025-battered-colour-and-equipment-contours-maintained) | Hit tint that keeps the equipment silhouette | B/C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 040 | [PD-CMB-007](02-combat-character-audio.md#pd-cmb-007-gunshot-light-by-gun-clan) | Muzzle flash shaped by weapon family | B/C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 041 | [PD-CMB-008](02-combat-character-audio.md#pd-cmb-008-back-seat-visual-lens-and-aim-isolation) | Recoil presentation isolated from the camera and the aim | B/C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 042 | [PD-HUD-007](03-interface-hud.md#pd-hud-007-exchange-box-and-fire-disable-hud) | Reload, empty magazine, and fire-disabled HUD | B/C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 043 | [PD-CMB-012](02-combat-character-audio.md#pd-cmb-012-final-empty-and-unprepared) | Last round, empty chamber, and low reserve | B/C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 044 | [PD-CHR-003](02-combat-character-audio.md#pd-chr-003-lower-step-and-upper-action-priority) | Lower-body gait and upper-body action priority | B/C | [14](../31-PIXDOG-QUALITY-WAVE-14.md) |
| 045 | [PD-CHR-002](02-combat-character-audio.md#pd-chr-002-foot-bottom-locked-and-eight-destination) | Foot lock and eight-direction gait | B/C | [14](../31-PIXDOG-QUALITY-WAVE-14.md) |
| 046 | [PD-AUD-002](02-combat-character-audio.md#pd-aud-002-recognized-sound-for-each-gun-race) | A recognizable timbre for each weapon family | B/C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 047 | [PD-AUD-003](02-combat-character-audio.md#pd-aud-003-audio-syntax-for-hit-injured-treated-and-killed) | Audio grammar for hits, damage, healing, and kills | B/C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 048 | [PD-AUD-005](02-combat-character-audio.md#pd-aud-005-hf-audio-priority-and-reuse) | Priority and reuse for high-frequency voices | B/C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 049 | [PD-HUD-008](03-interface-hud.md#pd-hud-008-continued-low-blood-and-injury-warning-separation) | Separate a sustained low-health warning from a hit warning | B/C | [13](../30-PIXDOG-QUALITY-WAVE-13.md) |
| 050 | [PD-CMB-014](02-combat-character-audio.md#pd-cmb-014-edges-of-injury-and-source-tips) | Damage edge and source hint | B/C | [13](../30-PIXDOG-QUALITY-WAVE-13.md) |
| 051 | [PD-HUD-003](03-interface-hud.md#pd-hud-003-armour-protection-and-failure) | Armor parts and the failed state | B/C | [13](../30-PIXDOG-QUALITY-WAVE-13.md) |
| 052 | [PD-CMB-006](02-combat-character-audio.md#pd-cmb-006-hit-drop-point-and-material-spectrometry) | Hit location and material type | B/C | [10](../27-PIXDOG-QUALITY-WAVE-10.md) |
| 053 | [PD-CMB-015](02-combat-character-audio.md#pd-cmb-015-armored-injury-reduction-signs-and-loss-of-equipment-at-borders) | Armor-reduction hint and the equipment-loss boundary | B/C | [13](../30-PIXDOG-QUALITY-WAVE-13.md) |
| 054 | [PD-HUD-009](03-interface-hud.md#pd-hud-009-world-entity-blood-bar-focus-and-congestion-restrictions) | World health bars: focus and crowding limits | B/C | [5](../22-PIXDOG-QUALITY-WAVE-5.md) |
| 055 | [PD-WLD-002](04-world-flow-technical.md#pd-wld-002--night-exposure-and-hazard-signal-colors) | Night exposure and hazard-signal colors | B/C | [12](../29-PIXDOG-QUALITY-WAVE-12.md) |
| 056 | [PD-WLD-016](04-world-flow-technical.md#pd-wld-016--triangle-flame-overlapping-heavy-hazard-areas) | Triangle flame overlapping heavy hazard areas | B/C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 057 | [PD-WLD-005](04-world-flow-technical.md#pd-wld-005--aoi-fog-of-war-and-entity-appearance) | AOI, fog of war, and entity appearance | B/C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 058 | [PD-CMB-009](02-combat-character-audio.md#pd-cmb-009-trace-and-particle-spacing) | Tracer path and pellet spacing | B/C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 059 | [PD-CMB-010](02-combat-character-audio.md#pd-cmb-010-change-node-and-finish-real-value) | Reload beats and the completion truth | C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 060 | [PD-AUD-004](02-combat-character-audio.md#pd-aud-004-approach-to-proximity-location-and-presence) | Distance, direction, and who is allowed to speak | B/C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 061 | [PD-CMB-018](02-combat-character-audio.md#pd-cmb-018-bomb-warning-and-blast-three-segments) | Bomb warning and the three blast beats | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 062 | [PD-CMB-019](02-combat-character-audio.md#pd-cmb-019-foreshadows-and-effective-zones-for-the-three-predators) | Telegraph and active area for the three creature attack families | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 063 | [PD-HUD-038](03-interface-hud.md#pd-hud-038-completion-of-autofludled-first-tip-with-operation) | First-match hints that fade when the action is done | B/C | [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 064 | [PD-UI-007](03-interface-hud.md#pd-ui-007-real-status-of-official-server-list) | Real status on the official server list | C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 065 | [PD-UI-003](03-interface-hud.md#pd-ui-003-session-status-and-lobby-identity-area) | Session status and the lobby identity area | C | [14](../31-PIXDOG-QUALITY-WAVE-14.md) |
| 066 | [PD-UI-002](03-interface-hud.md#pd-ui-002-launch-identifier-frame-and-missing-item-error) | Startup mark, first frame, and missing-file errors | C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 067 | [PD-UI-017](03-interface-hud.md#pd-ui-017-stable-font-on-clean-system) | Fonts that stay stable on a clean system | B/C | — |
| 068 | [PD-UI-016](03-interface-hud.md#pd-ui-016-pixel-fiction-interface-visualization-system) | Pixel science-fiction interface visual system | B/C | — |
| 069 | [PD-UI-015](03-interface-hud.md#pd-ui-015-button-and-label-integrity) | Complete states for buttons and labels | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 070 | [PD-UI-005](03-interface-hud.md#pd-ui-005-first-screen-information-level-on-the-first-page-of-the-lobby) | Information hierarchy on the lobby home screen | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 071 | [PD-UI-006](03-interface-hud.md#pd-ui-006-playable-planet-cards-and-map-preview) | Playable planet cards and map previews | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 072 | [PD-FLW-014](04-world-flow-technical.md#pd-flw-014--conflicting-keys-input-modes-and-feedback-timing) | Conflicting keys, input modes, and feedback timing | B/C | [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 073 | [PD-TEC-007](04-world-flow-technical.md#pd-tec-007--quality-tiers-frame-time-displays-and-the-graphics-driver-matrix) | Quality tiers, frame time, displays, and the graphics-driver matrix | D | — |
| 074 | [PD-TEC-008](04-world-flow-technical.md#pd-tec-008--on-screen-visual-pools-caps-and-priority) | On-screen visual pools, caps, and priority | D | — |
| 075 | [PD-TEC-010](04-world-flow-technical.md#pd-tec-010--activity-replication-view-distribution-and-slow-connection-backpressure) | Activity replication, view distribution, and slow-connection backpressure | D | [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 076 | [PD-TEC-011](04-world-flow-technical.md#pd-tec-011--presentation-checks-for-movement-and-remote-model-jitter) | Presentation checks for movement and remote-model jitter | D | — |
| 077 | [PD-TEC-012](04-world-flow-technical.md#pd-tec-012--long-run-endurance-snapshots-and-room-shutdown) | Long-run endurance, snapshots, and room shutdown | D | — |
| 078 | [PD-HUD-036](03-interface-hud.md#pd-hud-036-death-report-self-death-and-cause-of-death) | Kill feed, own death, and cause of death | C | [3](../20-PIXDOG-QUALITY-WAVE-3.md) |
| 079 | [PD-CMB-017](02-combat-character-audio.md#pd-cmb-017-downfalls-deaths-and-precincts-of-war-profits) | Order of knockdown, death, and loot appearing | C | [3](../20-PIXDOG-QUALITY-WAVE-3.md) |
| 080 | [PD-CMB-011](02-combat-character-audio.md#pd-cmb-011-exchange-of-guns-to-confirm-collect-and-raise-guns) | Weapon-switch confirm, lower, and raise | C | [12](../29-PIXDOG-QUALITY-WAVE-12.md) |
| 081 | [PD-CMB-013](02-combat-character-audio.md#pd-cmb-013-letter-of-contact-with-engineering-hammer) | Contact presentation for the knife and the engineer hammer | C | [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 082 | [PD-CMB-026](02-combat-character-audio.md#pd-cmb-026-weapons-identification-contour-and-proximate-materials) | Weapon identification silhouette and close-up materials | C | — |
| 083 | [PD-CHR-006](02-combat-character-audio.md#pd-chr-006-handshake-point-and-visual-action) | Two-hand grips and view-model animation | C | — |
| 084 | [PD-CHR-005](02-combat-character-audio.md#pd-chr-005-jumping-landing-and-overturning) | Continuity of jump, land, and vault | C | — |
| 085 | [PD-CHR-008](02-combat-character-audio.md#pd-chr-008-camps-careers-and-enemies) | Faction, role, and long-range friend-or-foe recognition | C | — |
| 086 | [PD-CHR-011](02-combat-character-audio.md#pd-chr-011-death-in-human-form-end-of-body-and-rebirth-posture) | Humanoid death, body finish, and respawn pose | C | [3](../20-PIXDOG-QUALITY-WAVE-3.md) |
| 087 | [PD-CHR-012](02-combat-character-audio.md#pd-chr-012-start-maintain-defuse-bone-dog-suppression) | Start, hold, and release of a bone-dog pin | C | — |
| 088 | [PD-AUD-007](02-combat-character-audio.md#pd-aud-007-mechanical-reloading-gun-cutting-and-empty-chamber-tips-sound) | Mechanical reload, weapon switch, and empty-chamber stingers | C | — |
| 089 | [PD-AUD-006](02-combat-character-audio.md#pd-aud-006-footsteps-surface-and-landing) | Footsteps, surface, and landing | C | — |
| 090 | [PD-AUD-008](02-combat-character-audio.md#pd-aud-008-sound-of-near-war-air-exposure-and-construction) | Melee air, contact, and construction sound | C | [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 091 | [PD-AUD-009](02-combat-character-audio.md#pd-aud-009-monster-demolition-and-artillery-threat-level) | Threat layer for creatures, blasts, and turrets | C | — |
| 092 | [PD-HUD-012](03-interface-hud.md#pd-hud-012-packet-total-information-and-empty-state) | Backpack overview and the empty state | C | — |
| 093 | [PD-HUD-004](03-interface-hud.md#pd-hud-004-food-consumables-and-money-display-weights) | Display weight for satiety, consumables, and money | C | [14](../31-PIXDOG-QUALITY-WAVE-14.md) |
| 094 | [PD-HUD-013](03-interface-hud.md#pd-hud-013-backpacking-bar-to-wait-succeed-and-fail) | Backpack slot changes: waiting, success, and failure | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 095 | [PD-HUD-015](03-interface-hud.md#pd-hud-015-retrieving-interactive-astrological-hints-and-closings) | Crosshair prompt and close for loot interaction | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) · [5](../22-PIXDOG-QUALITY-WAVE-5.md) |
| 096 | [PD-FLW-005](04-world-flow-technical.md#pd-flw-005--world-pickup-a-full-inventory-and-contested-items) | World pickup, a full inventory, and contested items | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 097 | [PD-HUD-017](03-interface-hud.md#pd-hud-017-search-and-dispatch-and-expired-reply) | Concurrent loot and expired receipts | D | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 098 | [PD-HUD-016](03-interface-hud.md#pd-hud-016-compatible-objectives-for-searching-activities-and-exchange-preview) | Compatible targets and swap preview during a loot search | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 099 | [PD-FLW-015](04-world-flow-technical.md#pd-flw-015--item-use-progress-bars-crafting-and-a-single-spend) | Item use, progress bars, crafting, and a single spend | C | — |
| 100 | [PD-HUD-014](03-interface-hud.md#pd-hud-014-device-use-completion-and-discontinuation) | Item use, completion, and cancel | C | — |
| 101 | [PD-HUD-018](03-interface-hud.md#pd-hud-018-shop-world-navigation-and-access) | Shop navigation in the world and the entry channel | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 102 | [PD-FLW-006](04-world-flow-technical.md#pd-flw-006--shop-entry-exit-interruption-and-occupancy) | Shop entry, exit, interruption, and occupancy | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 103 | [PD-WLD-007](04-world-flow-technical.md#pd-wld-007--market-shell-entrances-and-stall-routes) | Market shell, entrances, and stall routes | C | — |
| 104 | [PD-HUD-019](03-interface-hud.md#pd-hud-019-four-counter-merchandise-cards-and-reasons-for-purchase) | Four counter cards and why a purchase is allowed | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 105 | [PD-HUD-020](03-interface-hud.md#pd-hud-020-purchase-and-synthesis-pending-transaction-and-failure) | Purchase and craft pending, success, and failure | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 106 | [PD-WLD-001](04-world-flow-technical.md#pd-wld-001--battle-zone-districts-and-near-mid-and-far-framing) | Battle-zone districts and near, mid, and far framing | C | — |
| 107 | [PD-WLD-003](04-world-flow-technical.md#pd-wld-003--ground-paving-rhythm-and-distant-shimmer) | Ground, paving rhythm, and distant shimmer | C | — |
| 108 | [PD-WLD-006](04-world-flow-technical.md#pd-wld-006--map-edge-and-landmark-silhouettes) | Map edge and landmark silhouettes | C | — |
| 109 | [PD-WLD-012](04-world-flow-technical.md#pd-wld-012--ship-appearance-landing-and-extraction) | Ship appearance, landing, and extraction | C | — |
| 110 | [PD-WLD-011](04-world-flow-technical.md#pd-wld-011--resource-damage-destruction-and-regen-warnings) | Resource damage, destruction, and regen warnings | C | — |
| 111 | [PD-TEC-009](04-world-flow-technical.md#pd-tec-009--terrain-loading-prop-instances-and-incremental-activity-masks) | Terrain loading, prop instances, and incremental activity masks | D | — |
| 112 | [PD-UI-009](03-interface-hud.md#pd-ui-009-model-preview-and-reading-chart) | Armory model preview and reading composition | C | — |
| 113 | [PD-UI-010](03-interface-hud.md#pd-ui-010-preview-semantics-and-interactions) | Armory preview meaning and interaction | C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 114 | [PD-UI-011](03-interface-hud.md#pd-ui-011-basic-role-preview-and-recognition) | Basic character preview and confirm | C | — |
| 115 | [PD-UI-012](03-interface-hud.md#pd-ui-012-availability-of-special-appearance-pages) | What the special-appearance page can do | C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 116 | [PD-FLW-011](04-world-flow-technical.md#pd-flw-011--phase-changes-for-ceasefire-building-extraction-and-evacuation) | Phase changes for ceasefire, building, extraction, and evacuation | C | — |
| 117 | [PD-HUD-024](03-interface-hud.md#pd-hud-024-early-warning-of-retention-upgrading-and-timing) | Event warnings: hold, escalate, and time alignment | C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 118 | [PD-HUD-023](03-interface-hud.md#pd-hud-023-activity-phase-ship-life-and-supply-instrument) | Event phase, ship life, and supply gauges | C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 119 | [PD-HUD-022](03-interface-hud.md#pd-hud-022-role-responsibilities-cooling-and-maintenance-of-occupational-equipment) | Role duty, cooldown, and storage of role equipment | C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 120 | [PD-FLW-009](04-world-flow-technical.md#pd-flw-009--role-and-weapon-state-while-crossing-event-zones) | Role and weapon state while crossing event zones | C | — |
| 121 | [PD-HUD-026](03-interface-hud.md#pd-hud-026-roulette-boundary-construction-unlocking-and-cancellation) | Build wheel: bounds, unlock, and cancel | C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 122 | [PD-HUD-027](03-interface-hud.md#pd-hud-027-reason-for-construction-placement-and-successful-identification) | Why a build placement failed, and success confirmation | C | — |
| 123 | [PD-FLW-008](04-world-flow-technical.md#pd-flw-008--placement-failure-reasons-and-build-progress) | Show the failure reason and build progress while placing | C | — |
| 124 | [PD-HUD-028](03-interface-hud.md#pd-hud-028-relaying-packaging-orientation-progress-and-inventory-confirmation) | Supply unpack guide, progress, and deposit confirmation | C | — |
| 125 | [PD-FLW-007](04-world-flow-technical.md#pd-flw-007--supply-unpack-confirm-cancel-and-capacity-contests) | Supply unpack confirm, cancel, and capacity contests | C | — |
| 126 | [PD-HUD-029](03-interface-hud.md#pd-hud-029-construction-maintenance-demolition-selection-and-resource-results) | Build, repair, and dismantle selection, and the resource result | C | — |
| 127 | [PD-WLD-015](04-world-flow-technical.md#pd-wld-015--structure-completion-damage-removal-and-support-collapse) | Structure completion, damage, removal, and support collapse | C | — |
| 128 | [PD-HUD-030](03-interface-hud.md#pd-hud-030-gun-operation-ammunition-automatic-and-departure) | Turret operation, ammunition, automatic mode, and leave | C | — |
| 129 | [PD-FLW-016](04-world-flow-technical.md#pd-flw-016--turret-enter-occupied-disabled-and-exit) | Turret enter, occupied, disabled, and exit | C | — |
| 130 | [PD-HUD-031](03-interface-hud.md#pd-hud-031-medical-treatment-targets-status-and-available-causes) | Medical target, state, and why treatment is available | C | — |
| 131 | [PD-HUD-032](03-interface-hud.md#pd-hud-032-print-queue-visibility) | Visualize the print-revive queue | C | — |
| 132 | [PD-FLW-010](04-world-flow-technical.md#pd-flw-010--medical-print-queue-and-batches) | Medical print queue and batches | C | — |
| 133 | [PD-HUD-033](03-interface-hud.md#pd-hud-033-guardian-small-map-legend-visibility-and-camera-focus) | Guardian minimap legend, visibility, and camera focus | C | — |
| 134 | [PD-HUD-034](03-interface-hud.md#pd-hud-034-guardian-group-command-status-and-road-points) | Guardian groups, command state, and waypoints | C | — |
| 135 | [PD-FLW-013](04-world-flow-technical.md#pd-flw-013--guardian-camera-box-select-and-command-results) | Guardian camera, box select, and command results | C | — |
| 136 | [PD-HUD-025](03-interface-hud.md#pd-hud-025-results-of-the-campaign-and-the-return-to-freedom) | Event results and the return to free combat | C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 137 | [PD-FLW-012](04-world-flow-technical.md#pd-flw-012--both-endings-contribution-settlement-and-the-return-to-free-combat) | Both endings, contribution settlement, and the return to free combat | C | — |


## P2 Common content and states · 25 items


| Global order | ID | Item | Planned batch | Implementation record |
| ---: | --- | --- | --- | --- |
| 138 | [PD-TEC-013](04-world-flow-technical.md#pd-tec-013--a-fixed-camera-picture-and-per-event-verification-pipeline) | A fixed-camera picture and per-event verification pipeline | D | — |
| 139 | [PD-TEC-014](04-world-flow-technical.md#pd-tec-014--production-error-fallback-and-exportable-diagnostics) | Production error fallback and exportable diagnostics | D | — |
| 140 | [PD-HUD-011](03-interface-hud.md#pd-hud-011-point-to-north-needle-and-locational-orientation) | Compass and landmark direction | C/D | [5](../22-PIXDOG-QUALITY-WAVE-5.md) |
| 141 | [PD-WLD-019](04-world-flow-technical.md#pd-wld-019--shadows-and-contact-depth-under-the-compatibility-renderer) | Shadows and contact depth under the compatibility renderer | C/D | — |
| 142 | [PD-WLD-009](04-world-flow-technical.md#pd-wld-009--water-shoreline-and-bridge-readability) | Water, shoreline, and bridge readability | C/D | — |
| 143 | [PD-WLD-008](04-world-flow-technical.md#pd-wld-008--material-roles-for-walls-fences-and-props) | Material roles for walls, fences, and props | C/D | — |
| 144 | [PD-CHR-004](02-combat-character-audio.md#pd-chr-004-turning-in-place-and-zero-focus) | Turn in place and the stop | C/D | — |
| 145 | [PD-AUD-010](02-combat-character-audio.md#pd-aud-010-interface-clicks-menu-layers-and-error-tips-sound) | Interface clicks, menu layers, and error stingers | C/D | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 146 | [PD-CMB-020](02-combat-character-audio.md#pd-cmb-020-gun-status-gunshot-and-world-visible-feedback) | Turret state, muzzle, and world-visible feedback | C/D | — |
| 147 | [PD-CMB-021](02-combat-character-audio.md#pd-cmb-021-treatment-delivery-arrival-and-entry-into-force) | Healing sent, arrived, and applied | C/D | — |
| 148 | [PD-CMB-022](02-combat-character-audio.md#pd-cmb-022-paint-accumulation-and-critical-area-readability) | Paint buildup and readability of critical areas | C/D | — |
| 149 | [PD-CMB-016](02-combat-character-audio.md#pd-cmb-016-dedicated-markings-for-violent-assault) | A dedicated mark for event critical hits | C/D | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 150 | [PD-HUD-041](03-interface-hud.md#pd-hud-041-flying-edge-guidance-and-development-demonstration-markers) | Edge guidance for flying targets and development demo marks | C/D | — |
| 151 | [PD-HUD-042](03-interface-hud.md#pd-hud-042-backpacket-preview-update-cost-and-image-stable) | Backpack preview update cost and picture stability | D | — |
| 152 | [PD-UI-008](03-interface-hud.md#pd-ui-008-space-and-reasons-for-disable-third-party-servers) | Empty state and disable reason for third-party servers | C/D | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 153 | [PD-UI-013](03-interface-hud.md#pd-ui-013-qualifications-and-time-display) | Event eligibility and time display | C/D | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 154 | [PD-UI-014](03-interface-hud.md#pd-ui-014-lobby-page-and-bullet-window-transition) | Lobby page and popup transitions | C/D | — |
| 155 | [PD-WLD-017](04-world-flow-technical.md#pd-wld-017--world-meaning-of-supply-packs-and-other-crates) | World meaning of supply packs and other crates | C/D | — |
| 156 | [PD-WLD-010](04-world-flow-technical.md#pd-wld-010--resource-silhouettes-materials-and-grounding) | Resource silhouettes, materials, and grounding | C/D | — |
| 157 | [PD-WLD-014](04-world-flow-technical.md#pd-wld-014--portal-types-and-spawn-telegraphs) | Portal types and spawn telegraphs | C/D | — |
| 158 | [PD-CHR-007](02-combat-character-audio.md#pd-chr-007-specification-of-material-material-for-the-six-role-role) | Voxel material spec for the six characters | C/D | — |
| 159 | [PD-CHR-009](02-combat-character-audio.md#pd-chr-009-type-monster-shapes-and-structures) | Body and structure layers for the three creature types | C/D | — |
| 160 | [PD-CHR-010](02-combat-character-audio.md#pd-chr-010-monster-step-speed-and-suspend) | Creature gait, ground speed, and hover transitions | C/D | — |
| 161 | [PD-AUD-011](02-combat-character-audio.md#pd-aud-011-lobby-market-and-field-environment-layer) | Lobby, market, and field ambience layers | C/D | — |
| 162 | [PD-AUD-012](02-combat-character-audio.md#pd-aud-012-theme-segment-and-closing-music) | Lobby theme, event segments, and results music | C/D | — |


## P3 Detail and atmosphere · 4 items


| Global order | ID | Item | Planned batch | Implementation record |
| ---: | --- | --- | --- | --- |
| 163 | [PD-CMB-024](02-combat-character-audio.md#pd-cmb-024-destruction-of-debris-impact-dust-and-debris) | Destruction chips, impact dust, and the debris end state | after E | — |
| 164 | [PD-CMB-023](02-combat-character-audio.md#pd-cmb-023-bullet-casings-heat-and-weapons-mechanical-beats) | Casings, heat, and the weapon's mechanical beat | after E | — |
| 165 | [PD-AUD-013](02-combat-character-audio.md#pd-aud-013-headphones-match-desktop-sound-mixer) | Headphone and desktop-speaker mix fit | after E | — |
| 166 | [PD-WLD-018](04-world-flow-technical.md#pd-wld-018--vegetation-signs-and-micro-atmosphere) | Vegetation, signs, and micro-atmosphere | after E | — |


## P4 Advanced presentation · 3 items


| Global order | ID | Item | Planned batch | Implementation record |
| ---: | --- | --- | --- | --- |
| 167 | [PD-UI-025](03-interface-hud.md#pd-ui-025-low-intensity-environmental-dynamics-layer) | A low-amplitude motion layer for the lobby | after E | — |
| 168 | [PD-CHR-013](02-combat-character-audio.md#pd-chr-013-clothing-and-standby-micro-motion) | Clothing and idle micro-motion | after E | — |
| 169 | [PD-WLD-020](04-world-flow-technical.md#pd-wld-020--distant-atmosphere-and-the-city-motion-layer) | Distant atmosphere and the city motion layer | after E | — |
