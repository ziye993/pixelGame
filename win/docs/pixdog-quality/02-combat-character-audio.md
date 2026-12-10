# PixDog Business Quality Review

Date of review 2026-11-30. Scope is the current Windows Godot client, combat service end and counterpart design/resource. The value here is the initial proposal for the next round of production and acceptance. Play, number of injuries, speed of fire, movement, protocol, AOI and war mist remain in accordance with established rules. Tasks involving existing data gaps give a branch that the client can do, and extension protocols or games need to be confirmed separately.

## Evidence and coverage

- ** On-line R.** Using the current session of the development portal to obtain 2560 x 1440 silent maps. R03 is able to observe the red soldier ' s shoulder and post-birth vision, R06 is able to observe display moves and monster/role material, and R22 is placed on the central star on the legs of the ship, whose parts are covered by the legs. R23 Operating Engineering Laser, HUD, from 40/40 to 39/40, retained when frame`immunity_zone`; R24 is 39/40 after pressing R, followed by R25 showing 40/39. R26 Laser is still shown, with the engineering hammer 0/0 and the head of the right half after the R27 cut. The single frame does not capture laser fire instantaneously, recoilfully, effectively hit, actual both sides kill or the sound of these operations. [born/R03-post-spawn.jpg] [exhibit/R06-field-shop.jpg] [evidence/R22-join-immediate.jpg] [after launch] [evidence/R23-laser-fire.jpg] [revence/R24-reload.jpg] [after impact] [evidence/R25-activity-proceedions.jpg] [column operation] [evidence/R26-slot-switch.jpg] [First person] (evidence/R27-view-tool.jpg)
- ** Current source render V offline. ** Godot Compatibility 60 fps packs selected frames for locking in the same configuration, collecting event sequences. The V01 trigger frame has a short colored rectangle and 50 ms sample has disappeared; V02 injects two 20s, showing red word 40, the person's head is close to white, 200 ms is restored to the original colour, and 550 ms is still visible in numbers and geographies; V03 Exchange of bullet appearances f11/f29 Tilts to the right, f54 return to position, missing a readable cartridge phase in the sample; and V04 Hammer is on standby, 217, 367, 783 ms reach the core vision. The kits confirm these display paths, and service-end refusals, effective hits, multi-person affiliations, genuine hearing and combinations remain to be verified. [Firing of rifles] [injecting in the same shot] [evenity/V02-sequence.jpg] [fire of rifles] [evidence/V03-sequence.jpg] [engineering hammer] (evidence/V04-sequence.jpg)
- **History Visualization A.**`first.png`, ZXXQPH2QXZ, ZXXQPH3QXZ,`red-soldier-live.png`. The material on the main side of the role and the wide wing of the dragon have a basis for identification, and the details of the close gun and role equipment are significantly different. Historic resources are matched. [VI ROUND] (...././run/art-review/lineup.png) [First Person ' s Name] (.../././run/art-review/first.png) [Fylong] (..././.run/art-review/dragon.png) [Historical Red Soldiers] (..../.run/art-review/red-soldier-live.png)
- **H.** This round reruns`check_hit_feel`, ZXXQPH1QXZ, ZXXQPH2QXZ, ZXXQPH3QXZ, ZXXQPH4QXZ, ZXXQPH5QXZ, ZXXQPH6QXZ with full exit code 0. 4 and 2 ObjectDB residual warnings, respectively, for hit inspection and close inspection exit. The actual life cycle needs to be identified in a separate sample at the base. Tests to verify the condition and route, and the image quality is based on R or V. [Check script] (... . . . . . ./ . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . .
- ** Offline track S.** The current source code produces a PCM sample of 24 kHz. The following is the length, peak and RMS, in units of ms/dBFS/dBFS. dry 47−12.2/−27.6, shot 160/−4.8/−21.0, heavy shot 230/−1.4/4/18.1, Hit 115/−6.1/−20.4, heavy hit 170/−3.3/−18.5, hurt 210/−3.6/−18.6, swing 130/−7.0/−23.1. Acoustic pressure comes from a single track PCM, mix output, spatial positioning, hearing fatigue and live audio to be heard. [Generating logic] (.../././client/audio/temporary_audio.gd)
- ** Source code C.** The abbreviated source file in the text is based on`win/client`and ZXXQPH1QXZ, with line numbers as the work directory for this round. The early proposal and change log of the design document contains a historical description, and whether the dynamic exists is based on current access and operational evidence. [Combating proposal] (../12-HIT-FEEL-PROPOSAL.md) [Neonin Intersection] (../16-NEON-VOXEL-ART.md) [Roading and Performance] (...././client/presentation/temporary_view.gd) [Main cycle] (... . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . .

### Rating and follow-up

- ** Battle performance 2.3/5. ** Fire-explosive rounds, reloading and off-line hits, firing, reloading and close-fire demonstrations. Hit the whole opening white, heavy tools crushing the scene. Priority is given to the legal/rejection, hitting the soft and hard surface, armoring, killing, multiple simultaneous hits, low frames and successive automatic firing.
- **Performance 2.7/5. ** There are six sets of characters, three types of monsters, skeleton resources and multi-directions. The displays observe variations in contours and materials, and there is a problem with near-space readability at the physical entrance. An action library can be checked automatically, and step, shake, job identification, crawling contact and rebirth of death still require video and blinding.
- **The current status of audio 1.0/5, provisional. ** PCM data confirm several synthetic combat sounds, but there are fewer weapon classification, spatial sound, group mix and incident layers. Pre-hearing scores are based on existing functional coverage and offline samples.

### List by frame, event by event and status

- ** Shooting** to trigger the front 1 frame, trigger frame, 50/120/200 ms shoot the gun, sit back, beam, trace the light and target. Covers ordinary guns, heavy guns, engineering lasers, close combat, artillery cannons, effective, ceasefire zone, empty chamber, low perspective, round and round. V01 and R22/R23 only cover listed samples.
- ** Hit ** Checked local, remote, hit and bystander with 1 frame, front frame, 50/120/200,550 ms. Cover role, monster, wooden box, metal, wall, fire zone, ordinary, heavy, armoured, violent activity, death, reward and exit. V02 Validation of offline injection results only, with other live machines to be filled.
- ** Animated ** Stand-by, input switching, hand start-up, contact, recovery and interruption. Covers eight-way, jump/fall/climb, double-handheld, loaded/cantoned, knives, hammers, cannons, armour, role death/rebirth, as well as the idleness of dragons, heavy beasts, bone dogs, approach, attack, hit, fall. R06 Covers only the display area static, R24/R25, V03/V04 over specified actions.
- ** Main output and bus, headphones, ordinary loudspeakers, single-channel co-discretion, aligned with frame-by-frame input records. Covers each machine gun, long-range gunshots, empty chamber, cartridges, carcasses/calculations, critical state, foot/fall, hit/kill, hit/treated, dragons, UI, environment, heavy combat, and silent/matrix/relationship. S For current sample measurements, live sound is still to be added.

### Resource plan and shared systems

- ** Guns and effects. ** First batch of rifles, pistols, assault rifles, shotguns/singleheads, snipers, visualization of professional tools and corresponding muzzle/grip/support/magazine/eject hanger, unified close/off. Reuse`voxel_weapon_art.gd`, ZXXQPH1QXZ, cannon GLB, ZXXQPH2QXZ and scene pattern. Add 4 sets of guns, 3-4 sets of material exposure, armoured/therapeutic/cut marks, 3 sets of monster precursors, blast core/ring/smoking, 2 sets of cartridges, 3 types of debris. High-end special effects are driven by spatial grids, event class, visible budgets and target pools.
- **Facts and actions. ** Reused`win/client/mold/skins`for six sets of roles and 3x3 groups of soldiers localization/walk/actions, monster program grids are sustainable iteratives. New hero eight-direction, six homogenous sets of materials, turning/down/pressure and fall segments, professional clippings, triplex key action frames and multiple grids. Establish step contact time, part mask, driver priority, perceiving wallpoint baseline and scene light testing.
- ** Audio. ** First round of 30 gun short variants and 6 tails, approximately 20 hit/injury/treatment/confirmation, 20 surface foot and landing/water, 12-18 mechanical reloading and empty chamber, short knife/ hammer/work touch, approximately 8 ethnic threats, 4-6 UI sounds, 3 environmental beds + 4-6 regional cycles, 1 theme + 2 music layer + short results. Public reliance is achieved through the use of adjustable bus, acoustic budget and track measurement records.
- ** Mandated. **`win/mold/SOURCES.md`record part, Kenny CC0 and a Tripo3D project asset. The specific versions and licences of the six roles and the different action resources are subject to document-by-document verification, and the source documents state that part of the movement is as a Human Solidier Animations FREE and cannot be presumed to be licensed by name. Each of the original authors, the documents received, the authorization for distribution and adaptation of works, the source version and the signature requirements of the music. The material needs to cover commercial products and distribution of promotional content. The IBM Plex Mono official warehouse retains the corresponding version of copyright and licence when it provides OFL-1.1 for inclusion in the finished product. [Project Source of Resources] (..../././mold/SOURCES.md) . [IBM Plex Official Warehouse] (https://github.com/IBM/plex)

## Optimizing tasks

Each of the following is organized according to current evidence, objectives, delivery resources and reversible conditions. Global priority issues are presented in the master plan.

### Combat manifestations

#### PD-CMB-001 Effective firing and rejection of diversion

- ** Module/Priority** Combat Input . P0
- ** Current actual performance** live operation and source code, rejecting diversion to both ends.`main.gd:2104–2165`, based on local ZXXQPH1QZ, first plays the shots and sound before attacking; ZXXXQPH2QXZ also checks the ceasefire, indoors, switch, switch, fire speed and ammunition. R22→R23 Works lasers in the vicinity of the ship at a time, 40/40.39/40, with the same image as`immunity_zone`debugging; the sample was not sufficient to relate to the specific service-end refusal.
- **The current problem** is that the client can start with a valid fire, the service can then refuse, and the existing path lacks corresponding differences; the risk is concentrated on the last hair and state boundary.
- ** Target performance** Effective launch response instantaneously; only corresponding reasons are shown at the time of interception, and quasi-stars do not lie.
- **Specific modification** Client external door control using existing life, menus, reloads, loads and mounted artillery status; containment pending launch with existing ammunition/misuse update, only once at a time. Maintain neutral feedback when there is no clear connection and do not declare that the launch is confirmed by the server.
- **Recommended parameter** Legitimate input of first back-sitting frame ≤1 rendering frame; pending records with a maximum of 8 or 350 ms, overtime neutral; rejection of hint consolidation window 450 ms.
- ** Code and resources**`client/main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ against ZXXQPH3QXZ
- **New material** No
- ** Predependency ** Current Action State Map; no change in request, number, speed of launch or authoritative verification
- ** Difficulty achieved** high
- ** Anticipated quality improvement** Reduction of pull without misunderstanding of effective operation
- **Standard of acceptance** Air chamber, first panel, second bullet, cut-off, ceasefire, focus and last two rounds, 20 times each; valid local feedback 20/20, known to have been refused to show a valid hit and accepted number consistent with existing service-level records.

#### PD-CMB-002 Origin of hit, wounded and shot

- ** Module/Priority**
- ** Current actual performance** Multiple observation paths have been achieved and source semantics are insufficient to accommodate both ends.`main.gd:308–316`shows local predictions before reporting ZXXQPH1QXZ. ZXXPH2QXZ was hit from the remote HP, local HP; ZXXQPH3QXZ was shown from the monster snapshot margin; ZXXQPH4QXZ appears in the protocol count and no stable distribution and consumption chain is currently found.
- ** The current problem** has been observed that HP reduction cannot be attributed to the machine; and hit, dead and reconnect may be repeated, misreported or confused with viewers.
- ** Target performance** Forecasts, observations and attributable results are useful, self-destructed and credible, and other players see fighting in line with their vision.
- ** Specific change** Establish a read-only performance path that identifies three sources of local projections, changes in target status and attribution of results; can be weighed with available data and cannot be attributed only to target reactions or neutral information. A separate review of the data gaps required to confirm precise attribution.
- **Recommended parameters ** Recommended parameters ** Reweighted by session + entity/bomb ID; retention of 0.75 s with mark; maximum record 128. The unverified HP does not give the order to kill, storm, treat or hit.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, against ZXXQPH3QXZ/`shared/protocol.schema.json`
- **New material** No
- ** Pre-dependent** Existing snapshot available field counts; new/modified protocols to be confirmed
- ** Difficulty achieved** high
- ** The expected improvement in quality** restores the credibility of the results of the multi-person fighting and lays down a unified semantic of hit, treated and killed
- **Acceptance standard** Two assailants attack the same 100 ms window on the same target, then mix environmental harm, target away from vision, death and reconnection; only feedback within their authority occurs at each end, and error attribution and access is replayed to zero.

#### PD-CMB-003 Multi-Purpose Budget and Vision Border

- ** Cell/priority** Combat performance P0
- ** Current actual performance** Partial pool and AOI have been achieved and are subject to validation by intensive live machines.`hit_feel.gd:156–184`has 16 numbers, 24 sparks, 20 pigments ponds, ZXXQPH1QXZ to build independent overlays of materials based on hit models; ZXXQPH2QXZ to create recycled tracer by bomb, ZXXXQPH3QXZ to handle monsters and fire zones.
- **The current problem** The role of the pool is diverse, and multiple enemy fighting may still block or allow remote low-value special effects to crowd out close signals; images of leaking positions may remain when the horizon is restored.
- **Target performance** First of all, clear feedback on the machine, targeting, close threat, budget stability, AOI access and non-disclosure of target.
- **Specific change** Applies near/off-level and priority recovery to numbers, sparks, paints, and tracers, respectively; simultaneous cessation of target-linked performances when viewing or talking switching; world effects driven only from visible aggregates.
- **Recommended parameter** Top 16 numbers, 24 sparks, 12 paints, 64/96 radial (low/high); AOI removes ≤1 frame hides the relevant performance of the target; and client performance logic under stabilization benchmark p95 ≤2 ms needs to be calibrated at the minimum configuration of the master.
- ** Code and resources**`hit_feel.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`main.gd`
- **New material** No
- ** Predependent** PD-CMB-002; harmonized performance budget and benchmarking tool
- ** Difficulty achieved** high
- ** Anticipated quality improvement** High-density combat information is still readable and paint quality slotting has real benefits
- **Standard of acceptance** The same input of 10 minutes covering 24 visible combat units, 96+ and lighting requests, access to AOI; statistical pool, main route p95, visible set, close height priority signal undiscarded and enemy position leaked to 0.

#### PD-CMB-004 Type of impact and avoidance

- ** Module/Priority** Combat Feedback P1
- **The current actual performance** has been achieved and the current Bureau has not recorded developments.`hit_feel.gd:187–204`draws normal and heavy hits at four angles and weighs ZXXQPH1QXZ on the player's hit and does not drive the same mark on the monster's snapshot path.
- **Current question** The same mark makes it difficult to distinguish between life, blow and execution; there is no comparable feedback that can be verified when local impacting occurs.
- ** Target performance** Use only a set of short astrological syntax for local hits, with weight given to known results.
- **Specific modification** Retains the four angles, incorporating normal 4 short edges, confirmation of double-clicking, confirmation of knock-down into another graphic; only the monster or knock-down mark is enabled when CMB-002 can be attributed.
- ** RECOMMENDED Parameter ** White`#DBF5FF`, Scatter Amber ZXXPH1QXZ, 3/5 px corner, 120/175 ms; 10 Hz while maintaining central 6 px empty area, at least 60 ms to weight.
- ** Code and resources**`aim_reticle.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- **New material** No
- ** Predependent** PD-CMB-002, PD-CMB-017
- ** Difficulty achieved** low
- ** Anticipated quality improvement** Reduction in the number and blood bars to determine whether or not to hit
- **Standard of acceptance** 720p/1080p is issued ten times in a row; frame tips correspond to predictions/confirmations, and empty guns, walls, other people's injuries do not appear to have their own hit marks.

#### PD-CMB-005 Layout, anchor points and consolidation of injury figures

- ** Module/Priority** Combat Feedback P1
- ** Current actual performance** Offline rendering has been validated for consolidation and upswing, with multiple targets to be tested.`hit_feel.gd:15–19/:156–184/:257–304/:351–384`has red letters, two-digit characters 22/32 px, 2 px mast, 680 ms, 72 px drift, 90 ms merge and 16 label pool; monster numbers can be from visible HP differentials. V02 Injecting 20+20 in the frame shows that a 40,550 ms sample is still visible.
- **The current problem** is single colours, which can easily overlap with the top of the head as far as unification is concerned; the aggregation window does not fit well with the attribute syntax.
- ** Target performance** Figures can be read when head down/eye view, near and high frequency; the true type is determined by established facts.
- **Specific change** Use readable, equal digital fonts to fix initial anchor points and float along screen Y; merge with target and category, keep movement, pre-space blood bars and recycle from screen/out-of-view.
- ** RECOMMENDED Parameter** IBM Plex Mono Semibold Candidate to check font package licences; 1080p Normal 19-25 px, hit 26-34 px, ash`#F1F3F7`, hit ZXXQPH1QXZ, confirmable armor ZXXQPH2QXZ; 2 px depths, 1.22 x →1.0/90 ms; 450-650 ms, 56 px case-out cubic, 90 ms
- ** Code and resources**`hit_feel.gd`, ZXXQPH1QXZ, font resources and licences
- ** New material** Yes, a set of authorized fonts or re-use the type of font already in the library
- ** Pre-dependent** PD-CMB-002, PD-CMB-015, HUD shroud
- ** Difficulty achieved**
- ** Expected enhanced quality**
- **The acceptance criteria** 720p/1080p/1440p, three background categories, shotguns6 are the same target: individual aggregates do not jump back to the starting point, normal contours do not overlap with blood bars; up to 16 on screens, with no incorrect identification of categories.

#### PD-CMB-006 Hit drop point and material spectrometry

- ** Module/Priority** Combat Effects .P1
- ** The current actual performance** has achieved the role flashpoint and the scene mass spectrometry has yet to be completed.`hit_feel.gd:437–488/:552–578`now has 180 ms of hot sparks, close anchors towards the chest and trigger paint; ZXXQPH1QXZ has role, plot and contact reports.
- **Current issue** Roles close to location and location are misleading; metals, walls and wooden boxes lack differentiated exposure feedback.
- ** Target performance** Roles, soft floors, bricks and metals are differentiated by shape, colour, speed, and effects match exposure data available.
- ** Specific changes** Priority is given to the end of the real contact section of the report, missing a projection using the role chart; and four sets of shared body matter particle parameters are added to the current visual budget, all effects being read only from the current mission.
- **Recommended parameters** Role 6 light-colored short fragments/90–150 ms; metal 5 0.08–0.22 m amber short spark; stone brick 4 grains of 100–190 ms deep ash; soft ground 3 grains of 0.04–0.10 m dark green dust.
- **Code and resources**`hit_feel.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ material field
- **New material** Yes, 3-4 small bodyware or project-generated grid
- ** Predependent** PD-CMB-002, PD-CMB-003
- ** Difficulty achieved**
- ** Expected quality improvement**
- **Standard of acceptance** Four types of targets for the same type of shooting, 10 times each; video drop points with client contact points within 20 px, wall back targets unmarked, 4 recognitions without subtitles 80%.

#### PD-CMB-007 Gunshot light by gun clan

- ** Module/Priority** Combat Effects .P1
- **The current actual performance** The frame-by-frame of offline rifles has been verified and others are pending.`temporary_view.gd:894–950`uses spherical emerald cores and decorations, light/re-emerging 48/65 ms; ZXXQPH1QXZ plus 9 tricolour blocks. V01 The trigger frame clearly shows several colour fragments and the sample f03 (50 ms) has disappeared.
- ** The current problem** is that the same fireworks make light and heavy guns look the same; the close lens is colorful and bright enough to grab the stars.
- ** Target performance** Cracked core fire, shotgun wide fan and heavy artillery fire can be identified by shape.
- ** Specific changes** Main flames attached to existing gun tracks, short-range sparks and non-necessary small-scale light light; use of weapon-ethnic look parameters to share colours with each other while maintaining the respective light radius.
- ** Recommended parameters** Pistols 34–46 ms, maximum 0.18 m; automatic guns 25–36 ms, 0.22 m; shotgun fan horns 36°, 50 ms; snipers 60 ms, 0.52 m; high-end heavy guns with a maximum of 1 short light, short/pressed to 35%.
- **Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, visual configuration
- ** New material** Yes, four flash models/material program generation
- ** Predependent** PD-CMB-001, PD-CMB-003, PD-CHR-001
- ** Difficulty achieved**
- ** Anticipated higher quality** Guns have a clearer first impression and are not visible when firing
- **The acceptance standard** 60/120 fps intercepts the gun through the frame; each gun race has different contours and is attached to the gun; the central radius 48 px is unshielded, and the flash file is unobviously flashed for 20 seconds.

#### PD-CMB-008 Back seat visual, lens and aim isolation

- ** Module/Priority** Combat lens
- ** Current actual performance** frame-by-head movement of offline rifles, intensive lively. ZXXQPH0QXZ Gunshot/Flip Limit 14 px with first person ' s name 0.78; ZXXQPH1QXZ separates rendering and aim camera; headless ZXXQPH2QXZ passes. V01 f00/f03 ' s visual model position is less variable, and single-shot sampling does not confirm fast-pointing.
- ** Current issue** Existing two-stage heavy and high firepower peaks; need to verify the visual comfort and stability of narrow scenes and fast-pointing.
- ** Target performance** Arms feedback is clear and the most high-frequency segments of the picture remain targeted; players are able to adjust intensity independently.
- ** Specifically modified** to be carried by visual and short pulses, with a shot lens moving the trajectory lateral regression. A uniform image strength slide is effective for the rendering item and in no way affects the collision/ray.
- ** RECOMMENDED Parameter ** 1080p Visualized Tilt Pistols 3°, Automatic Gun 2.2°, Shot 6.5°, Sniper 8°; Recovery 90-160 ms; Total camera default 8 px, reduced action 3 px, closed to 0.
- ** Code and resources**`hit_feel.gd`, ZXXQPH1QXZ, set save interface
- **New material** No
- ** Predependency** PD-CHR-001; client performance and settings shared list
- ** Difficulty achieved**
- ** Expected quality improvement** Feedback is heavy and low interference players are comfortable to participate in high frequency combat
- **Standard of acceptance** 100 consecutive rounds of world points comparing the stylization of different stratifications, static input angle difference ≤0.01°; average camera offset in 60 seconds without accumulation and closing mode image offset to 0.

#### PD-CMB-009 trace and particle spacing

- ** Module/Priority** Combat Effects .P1
- **The current actual performance** has been achieved, H is passed and is open for visualization.`temporary_view.gd:569–603`Plug-in; ZXXQPH1QXZ colours scattered as BLID; ZXXQPH2QXZ passed.
- **The current problem** colours are determined by the bullet ID and cannot be used in gun-group recognition; long range, close range artillery and shotgun superflation require frame checking.
- ** Target performance** tracer tracks starting point and direction; core hazardous boundaries are compared more closely.
- ** Specific modifications** Fixed use of a core colour/particle spacing for the same gun race; cut tail belts with the presence of the bullet and neutral colour for the absence of the remote gun race. Reduction of the non-main particle brightness of the shotgun and delivery of the pool segment in bulk.
- **Recommended parameters** Automatic guns 0.2 – 0.45 m, sniper 0.7 – 1.3 m, single particles of shotgun 0.12 – 0.24 m, secondary particles relative to alpha 0.35; close guns with a maximum of 12 rounds of light and a total upper limit of 64 in the lower range.
- ** Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- **New material** No
- ** Predependent** PD-CMB-003, PD-CMB-007; existing ballistics maintained
- ** Difficulty achieved**
- ** Anticipated quality enhancement** I can see where to fire, where to impact, how to do it.
- **Receiving standard** 20 rounds each for first person / shoulder / shoulder / backside; 2% wide at starting point; no advance leak path; valid target for re-fired screen.

#### PD-CMB-010 Change node and finish real value

- ** Module/Priority** Combat Operations . P1
- **The current actual performance** live ammunition and offline positions have been verified and are cancelled.`main.gd:1611–1616`pre-shows the bullets with local impact and position thresholds. ZXXQPH1QXZ has each shot long and loaded, and the server handles the effective switch at ZXXQPH2QXZ. R23/R24 still completed as 39/40, R25 as 40/39; V03 rifle f11/f29 highlights the right contour, with no clear discharge/interpolation in the sample and f54 returned to position.
- **The current question** is from different data locations; different skins can move different animations, free to switch/load/no bullet ready/back to die.
- ** Target performance** Action expression unloaded, inserted, loaded and ready for action four times, with a change in size only as it is currently present.
- **Specific change** Create a read-only map with existing known time frames; phase event drive cartridge return, sound and HUD feedback, close to current positions and temporary magazines when cancelled.
- **Recommended parameter** 20% unloaded, 62% inserted, 85% loaded, 100% returned; 80-140 ms cancelled; fast/slow change rounds kept in hand 1 frame, and lastly 2% visual completion was confirmed to be reduced.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`temporary_hud.gd`
- ** New material**
- ** Predependent** PD-CMB-001, PD-AUD-007, PD-CHR-006
- ** Difficulty achieved** high
- ** Anticipated quality enhancement** Consistency action and true amount of ammunition to avoid misreading that remains unfired
- **Standard for acceptance** At least 4 gun races x are unarmed, fully loaded, partially empty, cut-guns cancelled, dead, each frame; no false count or residual cartridges are placed in line with the established state in which they can be fired again.

#### PD-CMB-011 Exchange of guns to confirm, collect and raise guns

- ** Module/Priority** Combat Operations . P1
- **The current actual performance** the results of the live equipment switch are visible, and the full frame is missing.`main.gd:1617–1622/:1802–1812`requests to select the column and to set up the weapon upon receipt of a snapshot; ZXXQPH1QXZ changes the mount directly; and rejects an error case in the empty column. R26 Laser guns are still shown 40/39; subsequent R27 has shown that engineering hammers 0/0, with a different perspective, cannot independently measure the timing of the receipt and delivery of guns.
- ** The current question** has resulted in a lack of a clear response to the situation where the change of columns, the rejection of blank columns and the replacement of guns are still ongoing.
- ** Target performance** Pressures, swaps, layers readable, and final valid columns displayed consistently and on time.
- **Specific change** Fixed exchange upon receipt of existing confirmations to take back previous actions in order; same column to maintain current position. Shortcut bar and a quasi-star share transition state labels.
- **Recommended parameters** Collection of guns 70 ms, display of switch point 80-110 ms, raising of guns 90-160 ms; consecutive switching of 80 ms into available fields for final request; reminder 600 ms.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`inventory_panel.gd`
- ** New material** Yes, 3 groups of weapons for short-activation, can operate on existing skeletons
- ** Predependent** PD-CMB-001, PD-CHR-006
- ** Difficulty achieved**
- ** Expected improvement in quality** Elimination of transient and misdirection of equipment to make failure understandable
- **Standard of acceptance** Rapid repetition 1/2/3 with blank bars, reloading and pick-up; 50 groups show the actual weapons of the server, with no photo after cancellation or old cartridges, and the timing of the weapon ' s functionality maintains the baseline.

#### PD-CMB-012 Final, empty and unprepared

- ** Module/Priority** Combat Operations . P1
- ** Current actual performance** Synthetic emptying has been achieved and is ready to be heard.`main.gd:358/:2124–2140`continued shooting requires ZXXQPH1QXZ, with a single play of dry in the chamber; ZXXQPH2QXZ sets 47 ms empty samples.
- ** The current problem** is stopped at zero and lacks a syntax that clearly consumes the last, removable and non-ballable.
- ** Target performance** The last one has a mechanical hint, short tips are available when empty and can be used to prepare for a bomb or close combat when exhausted.
- **Specific modification** The transfer from an existing munition triggers a clean airlock action sound once; the empty chamber presses down or makes a first emptiness alert; there are payloads showing existing bindings and zero bombs showing missing bombs.
- ** Recommended parameter** Near-barrel empty α stresses 160 ms, short hints 700 - 1100 ms; dry click sound 45 - 80 ms, heavy with window 300 ms; maintenance of key speed/reloading.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`aim_reticle.gd`
- ** New material** Yes, 2-3 mechanical short samples
- ** Predependent** PD-CMB-001, PD-AUD-007
- ** Difficulty achieved** low
- ** Expected quality enhancement** Significant reduction of suspected failure or repetition of invalid launches
- **The acceptance standard** 3 sets of rounds 10 times each, with a zero warning broadcast, indicating the correct action, empty guns without light, seating and hit.

#### PD-CMB-013 letter of contact with engineering hammer

- ** Cell/priority** Combat Actions . P1
- **The current actual performance** The offline engineering hammer is frame by frame and head by head, and real contact is pending.`main.gd:780–823`exposure by visual model sample, separation of work and knife, and playing generic hit note; ZXXQPH1QXZ with different preparation/volatilization/restoration and geometry; ZXXQPH2QXZ pass. V04 can be observed on standby, 217 ms starting hand, 367 ms swinging and 783 ms restoring profile; video clips do not perform close combat injuries.
- ** Current issue** The feedback language for volatilization, exposure and completion of work is closer, and non-gun shot flash paths need to be measured on a mounted basis.
- ** Target performance** Swords are light, hammer work is heavy, tools and methods are easy to tell.
- ** Specific change** Scratching point and hammerhead sampling point at the end of the vision, real contact at the mid-pit level, short sound lighted and confirmed with a separate shell layer for construction.
- ** RECOMMENDED Parameters** 65–110 ms, 0.035 m wide, α-0.55; hammer chips 4–6/160 ms; volatilization without air contact; without adjusting the current operational tempo of 500,850 ms.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`hit_feel.gd`
- ** New material** Yes, animated with hammer slash and work
- ** Predependent** PD-CMB-006, PD-AUD-008
- ** Difficulty achieved**
- ** Expected quality improvement**
- **The acceptance criteria** record knife emptiness, wooden boxes/persons, hammer emptiness/construction/completed group 6; the effect at the time of exposure is ≤1 frame after exposure to sample frames, volatilities-free points, logbooks consistent with baseline.

#### PD-CMB-014 Edges of injury and source tips

- ** Module/Priority** Combat Feedback P1
- ** Current actual performance** Universal injury has been achieved and sources are not complete.`main.gd:1926–1929`listening local HP drops; ZXXQPH1QXZ 240 ms edge and strength in full direction,`aim_reticle.gd`drawing edges.
- ** The current problem** may appear to be serious; fire zones, attacks and missing sources are all similarly suggested.
- ** Target performance** The injured distinguish between the number of injuries and the identifiable source of the hazard at first sight, with clear central targets.
- **Specific change** to keep the central mask transparent, separating HP threshold hints from the edge of the attack; only orientation segments when source is available and permission allows, fire zone or neutral edges of the current HP margin without source.
- **Recommended parameter** Screen width 6-9% height, light/weight α 13/27, 180-260 ms; up to two arcs quantifying sector 8 to support low flash; unknown direction uses full screen edge α≤.12.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- **New material** No
- ** Predependent** PD-CMB-002; retention of no-directional branch if direction source fields are not confirmed
- ** Difficulty achieved**
- ** Expected quality improvement** Visible injury giving reliable information on the direction of departure from danger
- **Acceptance standards** Near/ Far, Single/Multi-Source, Fire Zone, Unknown Reasons, 10 Groups, Central Accurate Stars remain clear and unknown, no false location; 30 seconds of continuous injury without constant red screens.

#### PD-CMB-015 Armored injury reduction signs and loss of equipment at borders

- ** Module/Priority** Combat Feedback P1
- **The current actual performance** has been achieved; no durable fragmentation systems have been found.`slice.rs:4402–4416`upper limit 60%, ZXXQPH1QXZ filled in`armorReduction`; ZXXQPH3QXZ used to predict injuries. No long-lasting or battle-breaking armour incidents were found.
- ** The current problem** displays almost the same in the armour as in the ordinary shot; it would be misleading to break the wound into pieces.
- ** Target performance** There are identifiable symbols in existing life-savings and only authoritative visible when equipment is actually released.
- **Specific change** Holds a ready-to-do field and the target is visible as a short shield slice and does not forge a broken armour. The special effects and sound color will be re-evaluated only after the design has been formally durable/breakable.
- **Recommended parameter** Blue`#86DFFF`, 90–125 ms, 3-5 squares, circle radius ≤0.24 m; remaining injury figures show real integers and remain readable below light/weight.
- ** Code and resources**`local_combat.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- ** New material** Yes, small square shield/discretion, repeat rock particles
- ** Predependent** PD-CMB-002, PD-CMB-005; no fragmentation of the current mechanism Take it.
- ** Difficulty achieved**
- ** Expected improvement in quality** Gun.
- **The acceptance standard** is 10 times common, armour light/heavy, and A-departure; colours and graphics are coded, free of false “crackers” at will.

#### PD-CMB-016 Dedicated markings for violent assault

- ** Module/Priority** Combat Feedback
- ** The current actual performance** values have been achieved and information is lacking.`activity.rs:649–652/:1842/:2431`has a skirmish settlement and test of the technical troop path; the client, ZXXQPH1QXZ, is only marked with a heavy hit on the ≥50 injury scale, and the monster, on the HP differential.
- ** The current problem** may be multiple/multiplayer supercharges, which cannot be marked by values alone.
- ** Target performance** Only recognizable strikes have been marked with a specific short mark and the hit remains independent.
- **Specific change** Checks whether there are existing consumer assault markers; where there is no stable source, the hit tags are used and the real assault is specifically ranked as dependent on approval.
- ** Recommended parameter**
- ** Code and resources**`activity.rs`, ZXXQPH1QXZ, ZXXQPH2QXZ,`aim_reticle.gd`
- ** New material** Yes, small assault status graphic
- ** Predependency** PD-CMB-002; agreement field changes to be confirmed
- ** Difficulty achieved**
- ** Anticipated quality improvement** Reliable distinction between violent assault and natural serious injury, reducing misinterpretation
- **Acceptance standard** Tests of assault samples, common injuries with the same value, two hit in the same frame; authoritative shock triggers are consistent with rule records, with no fields showing only conventional blows.

#### PD-CMB-017 Downfalls, Deaths and Precincts of War Profits

- ** Module/Priority** Combat results P1
- ** The current actual performance** has been partially achieved and the killing of the enemy is pending approval.`temporary_view.gd:2154–2172/:2174–2244`trophy generation and role disappearance/downside; ZXXQPH1QXZ relies on local models ZXXQPH2QXZ, first person ' s name needs verification; ZXXQPH3QXZ identifies ZXXQPH4QXZ.
- ** The current problem** may be updated in different states by dropping boxes, actions and the disappearance of characters; there is a lack of verifiable organization of the staggering between the knockout source and the local mirror.
- ** Target performance** Role death, world drops and downs of belonging confirm short and consistent.
- **Specific change** Locking of each entity after existing death markers, body recovery and trophy brightening each other; local visualization and follow-up to the death phase; confirmation of homicide based only on attributable data.
- **Recommended parameter**: downfall of 0-80 ms; inverted clip of 280-550 ms; battery of 120 ms upon arrival of the box; confirmation of icon ≤ 650 ms; upper limit of retirement body 6.
- **Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, Death/Default Related HUD
- ** Add material** Yes, inverted and box brightly extinguished
- ** Pre-dependent** PD-CMB-002, PD-CHR-011; available death/default information
- ** Difficulty achieved**
- ** Anticipated quality improvement** Player knows clearly that the battle is over and that it will take place
- **The acceptance criteria** are multiple, co-destination, AOI departure, monster death, five types of delay frame; only confirmed death triggers the grounding, single generation, no visible penetration and pick-up capacity consistent with baseline.

#### PD-CMB-018 Bomb warning and blast three segments

- ** Module/Priority** Combat Effects .P1
- ** Current actual performance** Early warning has been achieved and a broadcastable signal is to be exploded.`temporary_view.gd:1247–1272`generates GLB/cylindrical warning by bomb list and removes direct recovery; ZXXQPH1QXZ maintains live and visible bombs.
- ** The current problem** may be caused by explosions, out-of-scope or other conditions, which cannot be safely broadcast by mere disappearance.
- ** Target performance** Early warning, explosive heart and range residuals are in their respective roles, and the actual boundary can be read from the adjacent explosion.
- ** Specific changes** Early warning is rendered on the basis of the existing visible radius and time series. Rapid core light, vivo impact rings and light smoke can be shown at the time of the explosion; it cannot be established that only early warning is given at the time of the explosion, and that no single explosion is simulated.
- **Recommended parameters** Warning Line 2-3 px, 0.55 s Respiratory cycle; explosive heart 35-60 ms, ring 170-250 ms, expansive radius; smoke 300-650 ms, alpha0.20; low flash cancellation core light.
- ** Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ (read-only contrast), ZXXQPH3QXZ
- ** New material** Yes, alert lines, cores, hull rings and smoke
- ** Predependency** PD-CMB-002, PD-CMB-003; cause of disappearance confirmed before detonation is activated
- ** Difficulty achieved** high
- ** Expected quality improvement** More reliable hazard recognition and blast results
- **Standard of acceptance** Three radiuss tested simultaneously at the near and far end, AOI moving unexploded, determining the error of the blasting fixed ring boundary ≤0.15 m, HUD core information is unshielded.

#### PD-CMB-019 Foreshadows and effective zones for the three predators

- ** Module/Priority** Combat Effects .P1
- ** The current actual performance** has achieved an attack posture and area, to be verified in practice.`temporary_view.gd:1489–1520`changes the animation according to the ZXXQPH1QXZ key and displays it in semi-transparent red squares; ZXXQPH2QXZ builds the Dragons MultiMesh; and ZXXXQPH3QXZ attacks three types of animation.
- ** Current issue** Sharing boxes indicate repetition of the three types of enemy, with no stand-alone video ticks.
- ** Target performance** Flying Dragon guides the fire zone, heavy animal warning taps, bone dogs giving direction and continuity.
- **Specific change** Retain the security scope more precise than the configuration, with the signal extrapolated from the existing area/time series/control field; display of a continuing threat when information is not explicitly checked, and clear one-time updates before the impact is played.
- **Recommended parameters** Orange`#FF993D`, Mount Amber ZXXQPH1QXZ, Two Colours with Arrows for Pumping Powder; Warning Ground Alpha 12-26; Manually Motioned Target 180-320 ms, only in window allowed under the current rules.
- ** Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, ZXXQPH3QXZ (read-only contrast)
- ** New material** Yes, three premonition shapes and placards
- ** Predependent** PD-CMB-002, PD-CMB-003, PD-CHR-009
- ** Difficulty achieved** high
- ** Expected higher quality** Risk pre-empted and monster division stronger
- **The acceptance standard** is recorded for each category under single, multiple, shield and stable duplicate targets, with a hazard edge recognition correct rate of 85 per cent and client effects not earlier than the known valid time series.

#### PD-CMB-020 Gun Status, Gunshot and World Visible Feedback

- ** Module/Priority** Combat Effects .P2
- ** Current actual performance** Operational and close defence artillery performance achieved and H cannon inspection passed.`main.gd:910–927`plays the local cannon behind and ZXXQPH2QXZ with`lastAutoFireMs`variations; ZXXQPH3QXZ can draw the CIWS world shot flash and other types are not detected equally.
- **The current problem** should be distinguished between the continued firing, overheating, reloading and empty silos of the cannons; the target direction needs to be identified when being operated by others.
- ** Target performance** Three types of guns are easy to read and can be seen in filling/deficit state.
- ** Specific modifications** for each type of stand-alone gun, motion remix and sound; advance with the current cannon status, without the client predicting the continued world fire; cut out the recovery heat/back seating.
- **Recommended parameters** Machine gun 28-40 ms, close anti-gun brightness sub-section 35/55 ms, armour-piercing gun 70 ms, far end without eye vibration; load/deficit icon to switch 110-160 ms.
- **Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, existing ZXXQPH3QXZ, ZXXQPH4QXZ
- ** New material** Yes, cannon core fire, pipe transfer and trio sound
- ** Predependent** PD-CMB-003, PD-AUD-004
- ** Difficulty achieved**
- ** Anticipated quality enhancement** A significant increase in the presence and operational certainty of defence facilities
- **Acceptance standard** Operators, bystanders, 20 rounds each from the three angles of view. Gunshots correspond to the state, end exclusive performance of the frame after loss of control, and no excess of remote visibility.

#### PD-CMB-021 Treatment delivery, arrival and entry into force

- ** Module/Priority** Combat Feedback
- ** The current actual performance** has been achieved and the objectives are confirmed to be valid.`main.gd:970–1002`sends treatments under target/distance and skill conditions; ZXXQPH1QXZ has immediate, ongoing and group-based settlement; the current generic hit path is predominantly harmful.
- ** The current problem** does not provide a stable perception of success, blood or continuous jump, and the next-hand player may treat the hint as harm.
- ** Target performance** Clear treatment requests and effective recovery, with green and short shapes only present for identifiable results.
- **Specific change.** Play `+value` and a local pulse on an existing valid acknowledgment or an attributable HP increase. A neutral recovery plays only when HP rises. Full health and a misclick settle with short feedback.
- **Recommended parameter **`#A5F6B2`with white cross, confirm alpha 28, maintain 150 ms; merge within 250 ms for continuous treatment, 5 ms without a mandatory flash screen; interactive failure hint 500 ms.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, ZXXQPH3QXZ (read-only contrast)
- ** New material** Yes, crucifix and treatment shorts
- ** Predependency** PD-CMB-002, PD-AUD-003; only recoverable if available sources are insufficient
- ** Difficulty achieved**
- ** Anticipated quality improvement** The effectiveness and merit of medical support is more readily identifiable
- **The acceptance criteria** are full of blood, self-therapy, multi-person treatment overlaps, interruptions and failure to match 10 times each, and only the actual recovery can be verified to show the correct value and not miss the application.

#### PD-CMB-022 Paint accumulation and critical area readability

- ** Module/Priority** Combat Effects .P2
- ** The current actual performance** has been printed in body matter, and H data and historical amplifications are available.`voxel_paint.gd:3–53`uses three colours, 36 squares per pool, with life of 5 s; ZXXQPH1QXZ can be printed for each spark; and ZXXQPH2QXZ has a bright pink print for the future. V02's close contact is marked with red and red marks from f00 to f33.
- ** Current issue** Prints compete with hazardous area colours and may cover circuit edges, place valid/ineffective feedback and pick-up points when dense.
- ** Target performance** Paints maintain marking styles while making borders and interactives more visible.
- **Specific changes** Covered according to proximateness, strength, location limit; active brightness reduction when affecting the construction/fire zone edge; consolidation of paint at the same location.
- **Recommended parameters** Up to 1 cluster per 1 x 1 m; α 38 →.0 (2.0-4.5 s); visual representation does not exceed 40 per cent; old and new combined radius 0.32 m; lower class 8
- ** Code and resources**`voxel_paint.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- **New material** No
- ** Predependent** PD-CMB-003; symmetrical table with scene hazard/construction
- ** Difficulty achieved** low
- ** Expected quality improvement** retention of brand language and reduction of visual pollution in the field
- **Acceptance standard**Same-fired 20 seconds, multi-fire zone + paint + green side to identify the interactive area within 1 second; death and exit to clear out outdated footprints.

#### PD-CMB-023 Bullet casings, heat and weapons mechanical beats

- ** Module/Priority**
- ** The current actual performance** does not currently appear in the inner shell pool.`temporary_view.gd:911–950`rear seat and flash of light, ZXXQPH1QXZ armed, tracer and pick-up; no continuous shell casings were found in the search.
- ** Current issue** Few persistent physical traces of live ammunition fire; each shell is susceptible to increasing nodes and blocking the view.
- ** Target performance** Peripheral live ammunition casings slightly reflect the speed of firing, with a small amount of smoke left over.
- **Specific change** Generate pool-based shells from real shellheads using a simplified landing arc without collision; non-physical energy/medical guns are pulsed with short gas and shellless.
- ** RECOMMENDED Parameters** Shell 0.035-0.075 m, lifetime 0.45-0.9 s, maximum 12, one round per 2-3; tail smoke 0.18-0.35 s, alpha-17, low-end closure.
- ** Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, Performance Registration Form
- ** New material** Yes, 2 shell grids and 1 set of vegan smokes
- ** Predependent** PD-CMB-007, PD-CMB-003
- ** Difficulty achieved** low
- ** Anticipated quality improvement** Sensor.
- **Acceptance standard**Spect-by-scope examination of the physical shell, with the shell leaving from the correct launch point without hand-trapped or star-firing close lens; low-end 0 shell, triggers do not affect the speed of firing.

#### PD-CMB-024 Destruction of debris, impact dust and debris

- ** Module/Priority**
- ** Current actual performance** Monsters/resupply has been dissolved and is awaiting intensive implementation.`temporary_view.gd:1767–1832`is dissolved on the basis of model fragments and controlled lifetimes; some of the work status is either catalogued or removed; ZXXQPH1QXZ exists.
- ** Current problem** Dissolution is different from the particle size of the body material and AOI removal, chain damage and tradable borders need to be checked.
- ** Target performance** Collapse retention model markers in contours and end of danger clearly expressed in the final state.
- **Specific change** Reuse existing death/dismantling branch to add 2 parts of body dust and 4-8 emblematic debris; real destruction takes place only and the sustainability of debris is determined by the existing state.
- **Recommended parameters** Core debris 4-8/object, 0.25–0.55 s; two segments of dust 0.35 s, alpha.20; budget 32, near priority, low 12
- ** Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- ** New material** Yes, three types of debris and two tranches of dust. Box
- ** Predependent** PD-CMB-003, PD-CMB-017
- ** Difficulty achieved**
- ** Anticipated quality enhancement** better contours and shocks, and retention of reading charts in case of mass destruction
- **The acceptance standards** record 1 and 12 objects with the same amount of damage and check the final passability against the baseline; continuous AOI crossing without false break-ups and maintaining maximum debris/dust.

#### PD-CMB-025 battered colour and equipment contours maintained

- ** Module/Priority** Combat Feedback P1
- ** Current actual performance** Offline frame coverage has been validated and is awaiting review. Following the consolidation of the two external injection reports, the target was f00/f03 close to transmix rice white and f12 restored to the original colour;`hit_feel.gd:10–22/:386–428`is sharing an example of the material over all the grids of the visible model and changing the attitude during the slamming.
- **The current problem** The brightness of the body covers both the camps, the equipment and the joints; the window will be replaced with a continuous ordinary life.
- ** Target performance** The profile of the lifeline and exposure margin are visible and the original camp/occupational colour is still visible.
- ** Specifically modified** to change the current body layer to short-high-light edges with gradients and maintain internal contours; with target reuse material, a strategy of partial reinforcement and non-extension of the white time in a weak repeat hit; and a stand-alone treatment of heavy positions above 40 ms.
- ** RECOMMENDED Parameters** Light Edge α 46 – .66, Lightening of the inner layer 25, Warming of the inner layer 33 - 50 ms, cooling 80 - 110 ms; 10 Hz packagings have a brightness of 25 per cent of the empty mass ratio, and flash reduction slots have been eliminated.
- ** Code and resources**`hit_feel.gd`, ZXXQPH1QXZ, configurable materials/colourers
- **New material** Yes, 1 set of hit materials, ready to be produced in situ
- ** Predependent** PD-CMB-002/PD-CMB-003/PD-CMB-006, PD-CHR-008
- ** Difficulty achieved**
- ** Anticipated quality improvement** Visible target hit while maintaining enemy identification and equipment levels
- **Receiving standard** Rerun V02 and 3rd battalion 10 Hz were hit, both warm white and flash-deficit colours were identified; multiple examples of the model were only target flash; none of the injuries, removal of AOI or reconnection were flashed.

#### PD-CMB-026 Weapons identification contour and proximate materials

- ** Module/Priority** Weapons Fine Arts . P1
- ** Current actual performance** live and offline visual frames. V01/V03 The first person stated that the rifle was visible in large dark steel/Cyan plane, and that the V04/R27 project had a yellow side to the centre; that there was a gun clan branch in the`voxel_weapon_art.gd:64–143`general gun ring; and that ZXXQPH1QXZ provided catalogue assets.
- ** The current problem** is that weapons, although in different shapes, are difficult to read from on the same plane and in the whole body; the contours are not sufficiently high for direct exposure material.
- ** Target performance** Pistols, rifles, shotguns, snipers and professional tools can be distinguished from the contours, hold, control surfaces and proximate view in the same direction of neon.
- ** Specifically modified** with three views of the top of the straight side of the gun code, with hard blocks to be kept for layered stitches, logs, cartridges, pump handles/caps and a small slant structure; vision to retain contours, closing details. The control point is used for the direct exchange of ammunition, shells, fire.
- **Recommended parameter ** 3 main light zones per gun, 7 per cent light area, with the main brick edge expressed in 1 textive pixel scale rather than wide round angles; two grids, with a periscope opening and security frame accepted by CHR-001.
- ** Code and resources**`voxel_weapon_art.gd`, ZXXQPH1QXZ, occupational weapons GLB, lobby preview
- ** New material** Yes, first make a 6-gauge benchmark and engineering hammer and then fill 4-6 derivative guns
- ** Predependency** PD-CHR-001/PD-CHR-006, PD-CMB-007/PD-CMB-010, pallet and authorized audits
- ** Difficulty achieved**
- ** Anticipated Quality Improvement** Identification, Periscope and Equipment Performance Common set of assets
- **The acceptance criteria** V01/V03/V04 cross-check and intercept two angles of each gun, 85% of the profile blinding thallium, single readable parts of the mechanical phase, and matchable combat/chamber assets.

### Roles and Animations

#### PD-CHR-001 visual, shoulder behind camera and mask

- **The module/priority attached** the role lens P0
- ** Current actual performance** live frame + no head pending dynamic combination. R02/R03/R22 For the current shoulder behind image, the R22 centre points to the legs of the ship; close arms on the right side of history`first.png`account for about one third of the picture.`main.gd:1802–1805`, Quickshot Call ZXXQPH2QXZ, enters the shoulder after shoulder mode for the first time and returns the retention selection by the function as soon as it is activated; ZXXQPH3QXZ has an independent visual, shoulder behind and aim camera, ZXXQPH4QXZ passes. The live R27 switch shows a huge first-person engineering hammer on the right; offline V04 is on standby, f22 and f47 to cover the test role, f13 to cover the right half.
- ** Current issue** Near-Earth, spaceship, corner and heavy weapons can easily fit their targets in the same shield as a quasi-star; historical models differ from source code evolution.
- ** Target performance** Predictable perspectives and role shades at the current entry point, with cursors corresponding to the point that should have been hit.
- ** Specific modifications ** Difficulties in repairing per-gun visual security frames, fixed position positions and resource layers; rear-shoulder cameras only handle rendering masks and safety maps, maintaining gun/arcular rays and collisions. The current F5 behavior after being clearly shouldered with the first person.
- **Recommended parameter** 1080p HUD Central Radius 60 px to keep target readable; naked gun visual model main target below right with default coverage of 24% image; shoulder-backed response 80-120 ms to restore 140-200 ms; perspective-to-face switching or close-up prohibition of change to world point.
- ** Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`tests/check_first_person_head.gd`
- ** New material** No, start with materials and cameras
- ** Pre-dependent** Relaying of screenshots, separation of cameras from target positions; items related to the birth chart of the level
- ** Difficulty achieved** high
- ** Expected quality improvement** Directly addressing the most high-frequency reading charts and shooting availability
- **Standard of acceptance** Houses with walls, legs, fallheads/heads, heavy weapons, narrow resolution frame by frame for 30 seconds, roles/guns that do not shield stars and actual targets, ray angle error ≤0.01°, no head/arms puncture.

#### PD-CHR-002 Foot Bottom Locked and Eight-Destination

- ** Module/Priority** Role Animation . P1
- ** Current actual performance** Achieved, H action and bone rotation, to be measured by motion.`voxel_character_art.gd:54–140`soldiers have a sports and foot eight-way library, with the default hero extrapolating from the run variant; ZXXQPH1QXZ is hard-selecting and inheriting the phase at an angle and playing with the current moving slot.
- ** Current issue** Whether slippages can be avoided when mixed with heavy velocity and tilting; fixed rhythms may not match position change.
- ** Target performance** Long-range and local, running, retreating, transjecting is steady and gun-pointing can be maintained.
- **Specific changes** Marks each step of a two-foot support event, with observation of the geovelocity and current long-to-temperature play rate; aligns the support phase to the same side, using ground height for pure performance correction.
- **Recommended parameter **Recommends blend 100–150 ms; walk/run play rate limit 0.75–1.25; move foot bottom within the same support area ≤0.08 m/step, covered by visual correction on the upper layer of the collision ≤0.06 m.
- ** Code and resources**`voxel_character_art.gd`, ZXXQPH1QXZ, soldier locomotion/walk ZXXPH2QXZ
- ** New material** Yes, hero 8 to re-direct or re-directe
- ** Predependent** PD-CHR-003, animated event metadata; existing server speed maintained
- ** Difficulty achieved** high
- ** Anticipated quality improvement** Elimination of drifting, role control and body stress
- **Standard of acceptance** Three soldiers and three heroes follow a walk/run/slash/slash, load and non-burden replay 10 m, foot bottom P95 slide 0.08 m, root node shift in line with baseline.

#### PD-CHR-003 Lower Step and Upper Action Priority

- ** Module/Priority** Role Animation . P1
- ** Current actual performance** Multiple action combinations have been achieved, H route, toggle.`voxel_character_art.gd:133–176`produces a mix of gun-mounted and arm-armed positions, ZXXQPH1QXZ is partially seized through a ZXXQPH2QXZ short window, and ZXXQPH3QXZ uses bone repair.
- **The current problem** The whole layer of cover is easy to stop or jump back to preset when the bullet is switched, hit, moved, flipped simultaneously.
- ** Target performance** High-priority events take over the restricted osteoporosis, deregulated and role steps continue.
- ** Specific modification** The fixed osteoporosis priority is death/reception > topographic action > upper reloading and gun bearing > short hit; light-hit is partially mixed and enter/exit to maintain the same position and original grip.
- ** Recommended parameter** Upper body cross-fade 70–120 ms, entire terrain 90–140 ms, IK hand weight 0.95 = 0.25 ~ 0.95 = 0.95 per cent; full body cover of death; no reset cycling action phase.
- ** Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`soldier_hit_pose.gd`
- ** New material** No, already animated first round
- ** Predependent** PD-CHR-002, PD-CHR-006, PD-CMB-010
- ** Difficulty achieved** high
- ** Anticipated quality improvement**
- **Standard of acceptance** Fired/replaced/weakly injured/death during running, 20 times each on the same plane 60 fps; legally walking legs are frozen and handbone > 0.12 m single jump.

#### PD-CHR-004 Turning in place and Zero Focus

- ** Module/Priority** Role Animation . P2
- ** The current actual performance** has been pointed-in value and the turning/brake clips have not been confirmed.`temporary_view.gd:2246–2290`observation towards speed/distant direction, ZXXQPH1QXZ uses ZXXQPH2QXZ; fixed to walk ZXXQPH3QXZ single frame.
- **Current problem** fine-tuned angle to a 180° speed system with a possible slight slippage between the center of gravity and the chest.
- ** Target performance** Change in angle resolution fine tunes, turns and brakes with readable gravitational movement.
- 45/90/180° rotational position, step-to-step leg support angles, independently fine-tune chest, head and equipment.
- **Recommended parameter ** 15° pure vision deflection, pivot 100-170 ms, 90° 180-2330 ms, microcut collection 90-1555 ms; do not change orientation and ray.
- **Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, new shift segment
- ** New material**
- ** Predependent** PD-CHR-002, PD-CHR-003
- ** Difficulty achieved**
- ** Expected Quality Enhancement** Role movement is inertial but still direct
- **The acceptance standard** stands, runs and retreats 30 times each; the bottom is stabilized within 2 frames after the brakes and the rotation baseline is maintained at all times.

#### PD-CHR-005 Jumping, landing and overturning

- ** Module/Priority** Role Animation . P1
- **The current actual performance** has been achieved, H route passed, and the physical status of the site is subject to frame.`voxel_character_art.gd:90–117`has pre-jump and landing, ZXXQPH1QXZ climbs at 0.55/0.45 s positive/backplay, ZXXQPH2QXZ maintains high differential, climbing and jumping.
- ** Current issue** Space point of contact may be at the wrong location if only long-duration driven by jump, scratch and landing.
- ** Target performance** Each step is triggered by the current stage of behaviour, with only visual buffers after touching the edge of the platform.
- ** Specific modifications** Use different light positions from different sources of foot tribe land, upper and lower wall.
- **Recommended parameter** ready to jump 65-100 ms (without delay input), margin visual error 0.08 m; landing compression 80-130 ms; two-stage light/heavy dust, 0.20 s.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- **New material** Yes, 10 combo action events or 4 new action clips
- ** Predependent** PD-CHR-003, PD-CHR-006, PD-AUD-006
- ** Difficulty achieved**
- ** Anticipated quality enhancement** makes it easier to identify across barriers and synchronize perspectives and role movements
- **The acceptance criteria** are four heights, continuous flipping, shift cancellation, shock interruptions 10 times each, real foot/hand contact and no false stop; physical trajectory and collision tables are consistent with baseline.

#### PD-CHR-006 Handshake point and visual action

- ** Module/Priority** Role Animation . P1
- **The current actual performance** has been achieved with a handbone hanger/support, and local images are available.`temporary_view.gd:724–892`, in the first person ' s name/bone-mounted gun and hand hammer, ZXXQPH1QXZ binds and reconciles hand bones; historical ZXXQPH2QXZ gun highlights the weak profile of the hand. R27 With V04, both hammers can be seen and deputy/cuffs can be seen on the right side of the centre and high-weapons sight.
- **The current problem** The different weapons shakes, rangers and hammer deputies need to exclude penetration in human form/visualization frames; the gun can hide its role support.
- ** Target performance** Main hand buckled, deputy secured, hands aligned, animated contact read.
- ** Specific modifications** per gun log grip, support, eject, muzzle and camera scale to complete station, run, switch, hair, cancelled contact points; visual models can be used to match handbags.
- **Recommended parameter** Supporting position in three generic positions ≤0.025 m; reloading allowed for dismantling means with an error in the box ≤0.035 m; near-deductible face reserved ≥0.03 m; budget for vertex and display layer first included low matching.
- ** Code and resources**`soldier_weapon_pose.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`mold/skins`
- ** New material** Yes, current gun race hanger, visual modulus arm and sleeve style
- ** Predependent** PD-CHR-001, PD-CMB-010
- ** Difficulty achieved** high
- ** Anticipated quality improvement** Credible firearms and tool operation, with significant improvement in the profile
- **Standard of acceptance** Test 6 role x 7 commonly used weapons x 4 movements with a fixed shot, key frames not penetrating; lenses and high and low resolution effective.

#### PD-CHR-007 Specification of material material for the six-role role

- ** Module/Priority** Role Fine Arts P2
- ** Current actual performance** live shop models + historical rendering.`run/art-review/lineup.png`shows red blue and yellow soldiers with thick geometry, three heroes' faces, jewellery, clothing detail, and bright faces; currently R06 can see the role in the same space as the NPC/monster.`voxel_character_art.gd:26–52`consolidates six models to 1.67 m.
- ** Current issue** Material roughness, pixel particles and high light levels vary, making role appearances from different asset packages.
- ** Target performance** Under preservation form and colour, clothing, plastic nails, metals and neon have consistent roughness/reverse syntax.
- **Specific change** First round only re-mark bottom/ rough scale maps and light mask, key body matter margin clean; common bureau model and selection preview material examples.
- ** Recommended parameters** Main armor roughness.57–.72, fabric.78–.92, metal.35–.55, light mass surface 5%; pixel texture main frequency 16–32 textels/m; bright spots with warm white/cold blue not to overwhelm the team colour.
- **Code and Resources**`mold/skins/*.glb`, ZXXQPH1QXZ, Hall Rendering Resources
- ** New material** Yes, six sets of material and 6 role makeup Figure
- ** Pre-dependent** Role reference palette/light receiving field; source authorization
- ** Difficulty achieved**
- ** Expected quality improvement** Roles, weapons and environment appear to be the same project
- **Standard of acceptance** Co-camic light 6 positive contours, proximity, dark field; ash steps can identify 4 materials, no whole face whiteter in the light, and camp identification maintains CHR-008.

#### PD-CHR-008 Camps, Careers and Enemies

- ** Module/Priority** Role Fine Arts P1
- ** Current actual performance** has achieved role, player/monster blood stripe pending identification test.`temporary_view.gd:389–396/:1341–1369`has blue/Amber/red strip colours; ZXXQPH1QXZ provides 6 models; historical lineup shows 3 soldiers with approximate contours and visible dominant colours.
- ** Current issue** Colour alone may confuse role appearances and team attribution in the light and colour difference.
- ** Target performance** Before firing can recognize teams, occupations and threats from the profile behind the mask and the right to visible symbols.
- **Specific amendment** Establishment of a symbol layer for the guardian, conglomerate and antagonists, without the use of a machine chalk; professional amendment to share HUD markers in the form of shoulderware/backpacks, medical crosses etc.
- **Recommended parameter** 1080p 80 px high-role role has at least 6 px visual sign; bright contrast 3:1 in colour simulation; high density keeps details at 0-18 m and reduces decorations at distance.
- ** Code and resources**`voxel_character_art.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, 3 sets of occupational attachments
- **New material** Yes, 3-4 sample clippings and symbols
- **Pre-dependency** Established camp/vocational fields and war fog privileges, PD-CHR-007
- ** Difficulty achieved**
- ** I'm expecting a higher quality**
- **The acceptance criteria** W/S dynamic, side, backlight, colour perception pattern 30 frames blinding, 90% correct for camp, 80% occupational, no in vitro markings from AOI.

#### PD-CHR-009-type monster shapes and structures

- ** Module/Priority** Role Fine Arts P2
- **The current actual performance** is visible in real-time stores, and Fai-lone's historical frame is visible.`voxel_creature_art.gd:5–132`is assembled by wing, reload, bone dog program; ZXXQPH1QXZ wings, angles and tails are fully read and purple wide flat; R06 co-dogs/heavys and high profile roles.
- **The current problem** Part of the opium is isolated from the lack of materials in the joints; the purple/green-blocked colour of the same brightness.
- ** Target performance** The three categories of flying dragon wing displays, heavy acetal cords and low bone dogs are far from confusing and state only emphasizes readable nodes.
- ** Specific modifications** Improvement of the main contour with a face group with secondary joints, 3 colour materials without random surface noise; independent validation of existing collision baselines when grid changes.
- **Recommended parameter **Specifics 1 to 3 per sector 4 to 6 for the first and second sectors; light area 8 per cent; hierarchy target adjacent to L* ≥12; target 8 for each of the nearest categories
- **Code and resources.** `voxel_creature_art.gd`, `mold/activity/monster_*.glb`, `model_catalog.gd`, `source/monster_1.png`, `source/monster_2.png`, `source/monster_3.png`
- ** New material** Yes, three types of materials, proximity models or grids
- ** Predependency** PD-CHR-008, PD-CMB-019 and public rendering budget
- ** Difficulty achieved**
- ** Anticipated quality enhancement** Retention of body recognition and explicit threat clippings, more complete near-sighted
- **Acceptance standard** 720p Guardian Subvision, 15 frames each behind 1080p shoulder, identification of 90% thiram within 1 second of a stranger's signal; geometrical recognition of each individual's true contours.

#### PD-CHR-010 Monster Step Speed and Suspend

- ** Module/Priority** Role Animation . P2
- ** Current actual performance** Achieved, H action check passed.`temporary_view.gd:1615–1696`Monster Position Slide and Move Route; ZXXQPH1QXZ ground ZXZXH2QXZ Cycle, Flight ZXXQPH3QXZ Wing; ZXXQPH4QXZ Passed.
- **Current problem** Fixed frequency closes the ground light and heavy eccentricity; the foot and wing forces of stop/take-off/short-delay are not covered by tests.
- ** Target performance** Bone dogs fast, heavy animals sinking, dragons switching with speed and suspension.
- **Specific change** Add a step phase/play rate based on the existing speed, with two different foot sequences of the ground, and dragons hovering, moving forward at low speed and turning on visual nodes only.
- **Recommended parameter** Heavy animal 0.75–1.05 s, bone dog 0.32–0.58 s, Fai-lone fast-forward wing 70 ms, 12° across, staggered root wavering 0.06 m.
- **Code and Resources**`voxel_creature_art.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- ** New material** Yes, three types of short transition and local events
- ** Predependent** PD-CHR-009, PD-CMB-019
- ** Difficulty achieved**
- ** Anticipated quality improvement**
- **Acceptance standard** Quick-soft, repeat-soft, turn-angled and stop-show three categories; the world position baseline is the same, the post-spacing pattern 150 ms is condensed and the steady pace is in line with the geovelocity direction.

#### PD-CHR-011 Death in human form, end of body and rebirth posture

- ** Module/Priority** Role Animation . P1
- ** Current actual performance** Discrepancies have been realized, with animated H section, to be implemented on multiple ends.`voxel_character_art.gd:45–49`soldiers were loaded in deathth, ZXXQPH1QXZ had local landslide restrictions and were hit and dumped when there was no dedicated animation at the remote end, and then recovered.
- ** Current issue** Heroes close to dumping differ significantly from soldiers ' movements; location or rebirth legacy/smoke needs validation.
- ** Target performance** Human death postures are clear, short and physical and do not repeat old state.
- ** Specific changes** Collapse the three stages of confirmed death postures, crash and silence of the various players; use only authoritative death status, and can be seen behind the shoulder, with the first person claiming priority for weapons collection and smooth exit.
- **Recommended parameter ** Starts blend 50-80 ms, fall 280-500 ms, recovery time period 0.65-0.95 s; re-emergence visual model 100-170 ms, upper stage not countdown to birth.
- ** Code and resources**`temporary_view.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`mold/skins`
- ** New material** Yes, hero general down 1 set and two landing variants
- ** Predependent** PD-CMB-017, PD-CHR-003, PD-AUD-003
- ** Difficulty achieved**
- ** Expected improvement in quality** Deaths are understandable, reducing rigidity and discomfort
- **The acceptance criteria** are local/remote, indoor/outdoor, stairs, and 30 groups at both ends, with actual deaths broadcast only once; the body is closed on the floor and reborn/returned to the lobby without any after-effects.

#### PD-CHR-012 Start, maintain, defuse bone dog suppression

- ** Module/Priority** Role Animation . P1
- ** The current actual performance** The rules and texts have been achieved and are to be completed.`main.gd:306–335/:1809/:1935`reads pressured and prevents operation, displays text; ZXXQPH1QXZ saves target, suppresses and deactivates.
- **Current problem** Operations are locked in a textual interpretation, starting, continuing under pressure and unconfirming; no frame of origin needs to be clearly defined.
- ** Target performance ** Physical postures and icons are understood, desynchronizing with recovery operations.
- **Specific change** Commenced contraction of the shoulder of the recipient with an inverted bone dog; sustained maintenance of only one lock-state icon, decommissioned for damp action or short breath graphics. Use the existing`viewerDogSuppressed`to control the real value.
- **Recommended parameter** Start with 100–150 ms, continuous icon stabilization, release 130–180 ms; view centre not covered by action, low dynamic slot only with icons and single shorts.
- ** Code and resources**`main.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ,`temporary_hud.gd`
- ** New material** Yes, suppressed/defeated visual footage and icons
- ** Predependent** PD-CMB-019, PD-CHR-003, PD-AUD-009
- ** Difficulty achieved**
- ** Anticipated quality improvement** Controlled from `kicking' to understandable threat
- **Acceptance criteria** Tests were tested 10 times, released, died, and operations refused to be updated next to each other, with a time difference of 1 time between discharge and resumption, and first-time experiencers were able to state the alleged cause.

#### PD-CHR-013 Clothing and standby micro-motion

- **The module/priority attached** The role animation .P4
- **The current actual performance** is to be determined by the machine curve, and some current paths are locked into single frames.`voxel_character_art.gd:58–84`has a microhandle with a gun, ZXXQPH1QXZ takes the frame when it's not moving. History lineup can observe contours, and the current main line dynamics are subject to re-recording.
- **Current issue** Roles stand completely static like model displays; equipment continues to move with combat attention.
- ** Target performance** non-combat, market and demonstration breathing, lighting, mechanical detail clear and slightly controlled while aiming.
- ** Specific changes** Short-respiration/equipment micro-movements are shown only when safe, stationary and non-actionable, from existing roles/positions, decorative nodes do not affect bones/targeting.
- ** RECOMMENDED Parameters** Respiration 2.8–4.6 s, Visual Mode 1.5 px (1080p), Body Diversion.02 m; Market Rotation Lights 5-8 s; Staggered with each role phase, low dynamic closure.
- ** Code and resources**`voxel_character_art.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- ** New material** Yes, uniform mechanical parts/mounts 2–3 short cycle
- ** Predependent** PD-CHR-003, PD-CHR-007
- ** Difficulty achieved** low
- ** Anticipated Quality Enhancement** Increase low intensity exploration, people and role life at selection Sensor.
- **The acceptance standard** The halls and markets are static and natural cycles are visible for 20 seconds; the protostars are not pushed, cutting into the firing or moving frame 1 is suspended, and no synchronous swings are observed.

### Audio

#### PD-AUD-001 Volume bus, mixover and settings

- ** Modules/Priorities attached** Audio System . P0
- **The current actual performance** has been synthesized; bus clusters/stores are not available.`temporary_audio.gd:10–29`2D Six-9 dB, 3D hit -12 dB. The project did not find any mixer bus layout resources or volume preservation attached.`check_hit_feel`validates sample data without actual acoustic mixing. The most acoustic single-orbit source for offline samples is heavy shot, peak -1.4 dBFS, actual master still unknown.
- **Current issue** Shared default bus, with players unable to adjust for HF strikes, environment, music, UI independently; peaking and fatigue not measured.
- ** Target performance** Controlled volume and predictable residuals, full silence can take immediate effect and sound is not covered by continued gunfire.
- **Specific changes** Add Master, Webons, Impact, Movement, UI, Ambience, Music VII bus and pre-existing settings to maintain, and the System Console records the peaks and occupancy of each bus.
- **Recommended parameter** Total output target peaks −1 dBTP, standard customs connection first wheel -18 to -15 LUFS-I; total switch 30 ms smooth; 100/80/56/75/66/55% default (Master/Weapons/Impact/Movement/Ambience/Music), UI 75%; correction with actual mix.
- **Code and resources**`client/audio/temporary_audio.gd`, Settings Endurance, Godot Audio Bus`.tres`
- **New material** No, audio system resource allocation
- ** Predependency** split screen/headphone/phone test and PD-AUD-005
- ** Difficulty achieved** high
- ** Anticipated quality improvement** Sound withstands intense fighting and players control audio intensity
- **Acceptance standard** Job sound can be moved independently to 0 and restarted over time; 32 simultaneous, up to 10 minutes of recording is not peaked and volume switching is not booming; and alert borders are still heard.

#### PD-AUD-002, recognized sound for each gun race

- ** Modules/Priorities attached** Audio content
- ** Current actual performance** Code only confirmed, live audio to be recorded. The`main.gd:2132–2138`gun is split between shot and heavy shot; ZXXXPH1QXZ 24 kHz synthetic wave-shaped fixed seed, which is the same as the cue sample. The generic and heavy guns for offline PCM are 150/230 ms, respectively, with peaks −4.8/−1.4 dBFS.
- **The current problem** is that the crowd of voices is too low and the internal hearing of pistols/rifles/sub-machine guns and heavy weapons is indistinguishable, often repeating fatigue.
- ** Target performance** Weapons are identified from sound, mechanical and short tails, with synthetic language retaining sci-fi.
- ** Specific change** Prioritize pistols, assault, assault, shotguns/singleheads, snipers, six lasers, heavy machine guns and medical supplements. Puts the recording or synthesis layer to the peak of the profile and calibrates the volume on the spot.
- **Recommended parameter** 48 kHz source, 1–3 layers, 3–5 short variants per gun race, rotation cannot be repeated continuously, pitch ± 3 per cent; heavy gun subject 120–180 ms; heavy gun subject 180–300 ms; tail layer 550 ms; actual difference is blinded.
- ** Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, weapons performance parameters, authorized sample catalogue
- ** New material** Yes, first round 30 short variants and 6 tails
- ** Predependent** PD-AUD-001, PD-CMB-001, PD-CMB-007
- ** Difficulty achieved**
- ** Expected quality improvement**
- **Standard of acceptance** Turn six on one hearing 30 times, gun race 85%, 10 Hz 30 seconds without any apparent repetition of waveform machines, peaking through AUD-001.

#### PD-AUD-003 Audio syntax for hit, injured, treated and killed

- ** Modules/Priorities attached** Audio content
- ** Current actual performance** Synthesis of severe and fatal injuries has been achieved and will remain to be seen.`temporary_audio.gd:47–58`has a hit/heavy hit/hurt, ZXXQPH1QXZ route; no equivalent for treatment/kill play has been found in the current code.
- **Current issue** Simple and non-based VFX classification of injuries and injuries, confirmation of death and medical deficiency; high frequency incidents take key tips.
- ** Target performance** can also distinguish between hit, injured, confirmed homicide and treatment without looking at images.
- **Specific change** Create short sound and symbol 1:1, weaken the persistent sound of changes in health lines. If necessary, attribution is based on CMB-002 and the unknown result is neutral; long, continuous unifications and short-term interlocks are limited by the speed.
- **Recommended parameter**
- ** Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- ** New material** Yes, 5-6 short variants per group 2-3
- ** Predependency** PD-AUD-001, PD-AUD-005, PD-CMB-002; delayed killing at no present affiliation
- ** Difficulty achieved**
- ** Expected quality improvement**
- **Acceptance standard** Turns off four high-profile events with 90 per cent recognition of each category of 12 times; legions are identifiable without false shooting, false treatment.

#### PD-AUD-004 Approach to proximity, location and presence

- ** Module/Priority** Audio Space . P1
- ** Current actual performance ** Only one way near a monster's death 3D.`temporary_audio.gd:20–40`world impact is 3D, 3 m unit, 15 m cut, and the same sound is lost; regular gunfire`main.gd:2135–2137`is local 2D.
- ** The current problem** is that the location/distance, walls and doors of the multi-person battle lack details and cannot be seen through sound leaks.
- ** Target performance** The close shot will be capable of positioning after checking for hearing access, while maintaining the current layer.
- **Specific changes** 2D This machine is separated from the visible sources in 3D, starting with the broadcast of the known visible events in 3D ponds; the boundary is fading when the boundary exits using existing visible assembly and ground/wall shield data.
- ** RECOMMENDED Parameters** Near 0–5 m, 5–20 m medium, 20–35 m long segment (must have a visible/heartable ceiling); protection of 0.9–1.8 kHz, gain −6 to−12 dB; exit 100 ms or immediate prohibition of location.
- **Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, FOVS
- ** New material** Yes, close/medium/far variant, long-range tailings can be reused
- ** Predependency** PD-AUD-005, PD-CMB-002/PD-CMB-003; rules of hearingability are subject to existing definitions
- ** Difficulty achieved** high
- ** Anticipated quality improvement**
- **The acceptance criteria** are around/before/after, three distances, two walls and AOI 10 times each, with a proximity positioning of 85 per cent; unauthorised acoustic sources cannot infer precise location by sound.

#### PD-AUD-005 HF audio priority and reuse

- **The module/priority attached** the audio system
- ** Current actual performance** Cycle 6 has been achieved, monoworld voice. The`temporary_audio.gd:16–40`2D round of questions covered any subsequent voice, which was rejected in the world's airtime.
- ** Current issue** Critical injury/confirmation can easily be covered by the next round, with an inexplicable trade-off between close or continuous same voice.
- ** Target performance** Always preserves player injuries, threats and feedback, and low priority short sound is systematically recovered within budget.
- **Specific modification** bus is managed according to priority value, comparing sources, acoustics, distance and time; close to the same kind of window merges, priority is given to the recovery of environmental/remote tails and light receipt before cutting.
- **Recommended parameters** Start 2D 8/12, 3D 12/20 (low/high); set 2 tracks for key feedback; long-range 80 ms merger; recovery fades 18-35 ms; music duck maximum 4 dB.
- **Code and resources**`temporary_audio.gd`, bus, effect identification registration form
- **New material** No
- ** Predependent** PD-AUD-001, PD-CMB-002
- ** Difficulty achieved**
- ** Anticipated quality improvement** Avoiding capture of key signals and reducing the accumulation of the same sound during high fire
- **Acceptance standard** Replays simultaneous 50 incidents and 10 Hz automatic weapons for 10 minutes, loss of injury/alarm, unlimited total sound, unheard cut or peak exceeded.

#### PD-AUD-006 Footsteps, surface and landing

- ** Modules/Priorities attached** Audio content
- **The current actual performance** has not been detected for ordinary moving audio links.`temporary_audio.gd`provides commbat/world effect/beep; ZXXQPH1QXZ moves through the current state; ZXXQPH2QXZ has step resources.
- **The current problem** is the lack of a sense of hearing in the pace and the ground, and the difficulty of walking/ running and landing.
- ** Target performance** Grass, bricks, metals, shallow water and shop floors have tactile sounds, running, rushing and landing driven by the same beat.
- ** Specific modifications** Existing tile/material at each foot, pace and space only to look like; to prevent the sound of each frame when walking against a wall or animating the cycle.
- ** Recommended parameters** 4 variants per surface, walk 110-190 ms, run 90-150 ms, land 160-230 ms; local foot 12-18 dB lower than gun; start 10-12 m maximum spatial radius.
- **Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, plot classification
- ** New material** Yes, at least 5 x 4 short samples added to land and water
- ** Predependent** PD-CHR-002, PD-CHR-005, PD-AUD-004
- ** Difficulty achieved**
- ** Anticipated quality improvement** Land and velocity are easier to sense and complement environmental material experience
- **Receiving standard** 10 paces per surface, foot contact and leg noise difference 33 ms, wall, off-site, map UI no perjury; 80% blind listening group 5.

#### PD-AUD-007 Mechanical reloading, gun cutting and empty chamber tips Sound

- ** Modules/Priorities attached** Audio content
- ** Current actual performance** Air-borne synthesis exists and transmutation/cutting is not detected.`temporary_audio.gd:57`has dry, ZXXQPH1QXZ releases bullet swaps/tangles, ZXXQPH2QXZ drives cartridge actions.
- ** The current issue** is one of lack of sound and closeness of loaded, cancelled, empty and unarmed.
- ** Target performance** Reloads, loads and elbows are available, respectively, and stops are cancelled.
- **Specific changes ** Mechanical shorts from the same animated phase and merge HUD tips; use shared gun foley with gun races 1-2 variants; invalid state uses independent soft tips.
- ** Recommended parameters** Unloading 45-75 ms, position 55-95 ms, loaded 80-140 ms, visual mechanical node ± 25 ms; elimination of fading 25 ms; dry withholding cooling 300 ms.
- ** Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- Yes, 12-18 shared mechanical samples
- ** Predependent** PD-CMB-010/PD-CMB-011/PD-CMB-012, PD-AUD-001
- ** Difficulty achieved** low
- ** Anticipated quality improvement**
- **Standard for acceptance** 4 Guns x normal, empty, cancelled, switched, fully timed, non-continuous mechanical tails replayed after gun exchange.

#### PD-AUD-008 Sound of near-war air, exposure and construction

- ** Modules/Priorities attached** Audio content
- ** Current actual performance** Universal hit, voltage ue, resources, operation to be activated.`temporary_audio.gd:53`defines swing, ZXXXQPH1QXZ to play hit/heavy hit in direct close proximity, without seeing the path triggers swing.
- ** The current problem** may be quiet, construction sounds like a hit, and can easily be miscalculated.
- ** Target performance** Vacuate without silence, exposure to metals, soft targets and hammer buildings with distinct shorts.
- **Specific modification**/howosh from the vagabond key frame; exposure to the type of attack and the condition of the work; completion of the project with the use of an independent magnetic button to signal from the actual completion state.
- **Recommended parameters** 80-120 ms, 90-155 ms exposure, hammer break 130-210 ms, hammer 150-220 ms; two peaks at 35 ms, related sound from the same source.
- ** Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- ** New material** Yes, volatilisation/metallic/mechanical button, 2-3 variant
- ** Predependent** PD-CMB-013, PD-CMB-006, PD-AUD-005
- ** Difficulty achieved** low
- ** Expected quality improvement** I can hear impact and impact
- **Standard of acceptance** 10 times each of the five categories of near-war, with no impact and no impact; high frequency voltage without sound.

#### PD-AUD-009 Monster, Demolition and Artillery Threat Level

- ** Modules/Priorities attached** Audio content
- ** Current actual performance** One world hit and local artillery re-uses.`main.gd:199/:912–924`received a 3D hit with a local gun; ZXXQPH1QXZ has an alert/attack area. The various types of pre-independence signs were not detected.
- ** The current problem** is difficult to read in the same direction as the type of event, and the sound is not able to indicate the bites, dragons and blows that are being prepared; repeated alarms are tired.
- ** Target performance** Allows the threat to give a different voice print and leave voice and UI space only when there is a real state and hearing access.
- ** Specific modifications**: bright early warning of low wings, steroid gear, low foot of heavy animals; loaded/farer guns on the cannon; sound of bombs separated from the immediate end of explosions; events heavy.
- **Recommended parameters** Warning 120-240 ms, subject of explosion 150-300 ms, decay 0.5-0.8 s, consolidation within close protection 200 ms; 4 simultaneous threats, most recent/most dangerous priority.
- ** Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ
- ** New material** Yes, triple threat, three guns, early warning and blast near end
- ** Predependent**PD-CMB-018/PD-CMB-019/PD-CMB-020, PD-AUD-004/PD-AUD-005
- ** Difficulty achieved**
- ** Expected improvement in quality** Important threats are perceived earlier and sound is not widespread
- **Standard of acceptance** Four types of threats hear 80% of thorium; unidentified explosions sound silent; multi-person protection priority, silence and vision rules are in place.

#### PD-AUD-010 interface clicks, menu layers and error tips Sound

- **The module/priority attached** Audio content .P2
- ** Current actual performance** There is a simple beep achieved and the interface is not checked out.`temporary_audio.gd:81–95`constructs 8 kHz sine, search for ZXXQPH1QXZ does not find a systematic call; existing lobby/pane GDScript multiple signals.
- ** The current problem** the interface operation lacks a sense of quiet confirmation, and if all the hoovers sound loud, it makes noise.
- ** Target performance** Identification, return, masking pattern and failure each have low acoustic shorts, and keyboard and mouse results are consistent.
- **Specific changes** Unmount events at the shared buttons and operations response, suspending only UI or grid action focus to complete the intent, and rejecting voice over success.
- ** Recommended parameter** confirms 45–75 ms, returns 55–90 ms, fails 90–135 ms; hover merges 100 ms with a volume of 15–20 dB lower than the shot; bulk purchases are confirmed only once.
- **Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, interactive components
- **New material** Yes, 4-6 synthetic UI sound
- ** Predependent** PD-AUD-001, UI Unified Controls and Repackage Rules
- ** Difficulty achieved** low
- ** Anticipated quality enhancement**
- **Standard of acceptance** 20-page switch, slider, button disabled, error, message back-to-back testing, with buttons ringing up to one time, over 10 uncontinuing hearing contaminations.

#### PD-AUD-011 Lobby, Market and Field Environment Layer

- **The module/priority attached** Audio content .P2
- ** Current actual performance** no resident sound resources/routing. Resource search without`wav/ogg/mp3`. Existing ZXXQPH1QXZ only fights, world hits and beeps; environment can be determined from locations such as existing markets.
- ** Current issue** Open maps are based solely on high-frequency gunfire and are consistent with the lack of audio-visual space in the field and market.
- ** Target performance** The lobby is a clean technology floor, with wind machines/wires in the market and low frequency details of wind water in the field to switch to nature.
- **Specific change** Production of non-musical stereo bottom beds and limited 3D anchors; environmental cross-adaptation by region to limit the number of world acoustic sources; static state consistent with settings.
- **Recommended parameters** Cycle 45–100 s, seamless alignment, regional threshold 0.6 s, dim 0.8–1.4 s; 3D 2–5 anchor, simultaneous bed level targets −32 to −25 LUFS.
- **Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, Hall Status
- ** New material** Yes, 3 bottom beds + 4-6 short environmental cycles
- ** Predependent** PD-AUD-001, PD-AUD-004; environmental landmark
- ** Difficulty achieved**
- ** Anticipated quality improvement** The space atmosphere is continuous and the security zone is visible to the battlefield
- **Standard of acceptance** Every area stopped for 3 minutes, walked through the door 20 times, couldn't hear stitches, no volume jumps, no guns and threats while firing continuously.

#### PD-AUD-012 Theme, segment and closing music

- **The module/priority attached** Audio content .P2
- ** Current actual performance** No matching resources or status routing has been detected.`client/audio/temporary_audio.gd`does not have a music player; ZXXQPH1QXZ reads active, and the current delivery can be based on the lobby, preparation and winning route.
- ** The current problem** is that the picture does not have a long emotional arc, loads/reconnections can easily fit wrong paragraphs.
- ** Target performance** Quiet exploration to breathe, defense countdowns and battles to increase tension and settle short themes back to the environment.
- A PixDog science-fiction theme and two layers at the same speed set, secure, prepared, engaged and result-phased machines; back out of the lobby without replaying the same settlement.
- **Recommended parameter ** 96 – 108 BPM, 1-2 subsection transition, common change 0.7 – 1.2 s, result 1.0 – 2.0 s short quotations; heavy segment music collection 3-4 dB reserved for feedback.
- ** Code and resources**`temporary_audio.gd`, ZXXQPH1QXZ, ZXXQPH2QXZ, ZXQPH3QZ HUD
- ** New material** Yes, theme, two set, short quotes 4-5
- **Predependent**PD-AUD-001/PD-AUD-005/PD-AUD-011, syntax of active status
- ** Difficulty achieved**
- ** Expected improvement in quality**
- **The acceptance standard** covers the halls of entry twice, rebirth of death and settlement of events, the rhythm transition is unbroken, the volume of music is adjustable and the old results are not repeated.

#### PD-AUD-013 headphones match desktop sound mixer

- **The module/priority attached** Audio quality .P3
- ** The current actual performance** is not reflected in the equipment matching slot and is subject to review. The current audio sample Mono 2D or`AudioStreamPlayer3D`did not get a mix of user settings and devices.
- ** The current issue** is weak in the right and far from the desktop soundbox, and unilateral/ narrow frequency devices may mask key information.
- ** Target performance** Headphones/soundboxes/single channels understand key voices and are not sharp.
- **Specific change** The first round provides two small-scale bus presets and one-channel combination self-measures for headphones and speaker boxes, with priority given to primary adjusters, and a key pointer to retain visual equivalents.
- ** RECOMMENDED Parameter ** Headphones are dynamic, soundbox preset: 2:1 light compression threshold − 18 dB; high frequency warning narrow bands not exceeding 4 kHz; key short mono-channel stacking < 2 dB.
- **Code and resources**`temporary_audio.gd`, audio preset, settings and audio capture folders
- **New material** No, adjust with finished material bus
- ** Predependent** PD-AUD-001/PD-AUD-004/PD-AUD-009
- ** Difficulty achieved** low
- ** Expected improvement in quality** Maintenance of combat readability on physical household equipment to reduce trial fatigue
- **Standard of acceptance** Two outputs + one channel each for 10 minutes, with a key hint of 85% correct, toggle the volume set, and the one channel is not significantly different.
