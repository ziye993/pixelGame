extends RefCounted

const SKINS := ["role-blue", "role-red", "role-yellow", "hero", "hero2", "hero3"]
## Leader 03 (hero2), the one character that carries a melee weapon: the hammer.
const HAMMER_SKIN := 4
const HERO := 3
const RED := 1
const SOLDIER_MOTION := {
	"role-blue": preload("res://presentation/blue_soldier_locomotion.res"),
	"role-red": preload("res://presentation/red_soldier_locomotion.res"),
	"role-yellow": preload("res://presentation/yellow_soldier_locomotion.res"),
}
const SOLDIER_WALK := {
	"role-blue": preload("res://presentation/blue_soldier_walk.res"),
	"role-red": preload("res://presentation/red_soldier_walk.res"),
	"role-yellow": preload("res://presentation/yellow_soldier_walk.res"),
}
const ACTIONS := {
	"role-blue": preload("res://presentation/blue_soldier_actions.res"),
	"role-red": preload("res://presentation/red_soldier_actions.res"),
	"role-yellow": preload("res://presentation/yellow_soldier_actions.res"),
}
const HEIGHT := 1.67
const PREFIX := "mixamorig_"
const NeonRim = preload("res://presentation/neon_rim.gdshader")
# Edge-light colour per skin: blue team cyan, red team hot pink, yellow team
# amber, and the three leads in the arena cyan, magenta and violet.
const RIM_COLORS := {
	"role-blue": Color("#4fb8ff"), "role-red": Color("#ff4f8b"), "role-yellow": Color("#ffc04f"),
	"hero": Color("#39dfff"), "hero2": Color("#a6ff5c"), "hero3": Color("#9b6bff"),
}

static var _libraries: Dictionary = {}
static var _rims: Dictionary = {}

## Skins remodelled in Meshy (multi-view image-to-3D from the reference sheets in
## pixelGame/source, remeshed to ~30k triangles, auto-rigged and exported with the
## Mixamo skeleton template). Each file carries its own motion-captured takes;
## the old Tripo file stays beside it as the fallback.
## hero2 (Leader 03) uses the Phase 3 rebuild (records/leader03/PHASE3-PRODUCTION.md): same skeleton and takes.
## v3 (records/leader03/phase4): slimmer, solid body, separate gear. Rollback: "engineer-leader03-v2", or "engineer-meshy" (both files kept).
const MESHY_MODELS := {"hero2": "engineer-leader03-v3"}
## Meshy take names (glTF export, spaces become underscores) for each game clip.
const MESHY_TAKES := {
	"idle": &"Idle", "run": &"Running", "walk": &"Walking", "back": &"Walk_Backward",
	"climb": &"climbing_up_wall", "death": &"Shot_and_Fall_Backward",
	"hurt": &"Gunshot_Reaction", "reload": &"Standing_Reload", "aim": &"Rifle_Aim_Turn_Right",
	"armed_walk": &"Walk_Forward_While_Shooting", "jump": &"Regular_Jump", "land": &"Jump_Land_Recover",
	"melee": &"Right_Hand_Sword_Slash", "hammer": &"Heavy_Hammer_Swing",
}
## Directional jogs generated with Meshy Text to Motion.  Each take is ~3 s of
## travelling; the loop is one measured stride: [start s, stride s, metres travelled].
## The body faces +Z throughout, so the legs carry the sideways/diagonal travel
## while the chest stays on the aim line.
## Optional 5th entry: "mirror" builds the clip from the opposite-side take.
const MESHY_GAITS := {
	"strafe_left": [&"Strafe_Run_Right", 1.73, 0.88, 1.54, "mirror"],
	"strafe_right": [&"Strafe_Run_Right", 1.73, 0.88, 1.54],
	"forward_left": [&"Jog_Forward_Left", 0.50, 0.83, 1.42],
	"forward_right": [&"Jog_Forward_Right", 1.30, 0.80, 1.49],
	"back_left": [&"Jog_Back_Left", 2.13, 0.77, 0.89],
	"back_right": [&"Jog_Back_Right", 2.20, 0.67, 0.94],
	"back_run": [&"Jog_Backward", 1.83, 0.78, 1.08],
}
## Fraction of each generated stride cross-faded into its own start so the loop
## seam has no pop.
const MESHY_LOOP_SEAM := 0.3
## Share of the jump take's neck and head motion removed (toward the idle pose).
const MESHY_JUMP_HEAD_SOFTEN := 0.82
## Side runs: the take runs with the whole body turned to the travel direction.
## Re-aimed so the pelvis leads by this many degrees and the chest faces the aim,
## the usual shooter strafe instead of a square-on crab shuffle.
const MESHY_STRAFE_HIPS_YAW := 35.0

static func _skin_path(key: String) -> String:
	# Dev/audit only: PIXELGAME_SKIN_<key>=<file stem> loads a candidate remodel without
	# changing MESHY_MODELS. Unset in normal play.
	var candidate := OS.get_environment("PIXELGAME_SKIN_" + key)
	if not candidate.is_empty():
		var candidate_path := "res://mold/skins/%s.glb" % candidate
		if ResourceLoader.exists(candidate_path):
			return candidate_path
	if MESHY_MODELS.has(key):
		var remodel := "res://mold/skins/%s.glb" % MESHY_MODELS[key]
		if ResourceLoader.exists(remodel):
			return remodel
	return "res://mold/skins/%s.glb" % key

static func is_meshy_rig(animator: AnimationPlayer) -> bool:
	return animator.has_animation(MESHY_TAKES.idle) and animator.has_animation(MESHY_TAKES.run)

## Degrees the held hammer turns about its handle on this rig's hand socket so
## its working face (+X) leads the swing into the strike, not the side of the head.
static func hammer_face_turn(animator: AnimationPlayer) -> float:
	if animator != null and is_meshy_rig(animator):
		return -68.0
	return 0.0

## Skins with real eight-way locomotion (diagonal and backward-diagonal takes).
static func has_directional_gaits(key: String) -> bool:
	return SOLDIER_MOTION.has(key) or _skin_path(key) != "res://mold/skins/%s.glb" % key

static func instantiate(role: int, catalog: ModelCatalog) -> Node3D:
	var key: String = SKINS[posmod(role, SKINS.size())] if role >= 0 else SKINS[0]
	var path := _skin_path(key)
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	var model := scene.instantiate() as Node3D
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var animator := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var legacy_takes := animator != null and animator.has_animation(&"idle_001") and animator.has_animation(&"run_001")
	if skeleton == null or animator == null or skeleton.find_bone("mixamorig_RightHand") < 0 or not (legacy_takes or is_meshy_rig(animator)):
		model.free()
		return null
	var bounds := catalog.model_bounds(model)
	if bounds.size.y <= 0.01:
		model.free()
		return null
	model.scale *= HEIGHT / bounds.size.y
	if not _libraries.has(key):
		if legacy_takes:
			_libraries[key] = _author_clips(animator, skeleton, SOLDIER_MOTION.get(key), SOLDIER_WALK.get(key))
		else:
			_libraries[key] = _author_meshy_clips(animator, skeleton)
	animator.add_animation_library(&"combat", _libraries[key])
	if ACTIONS.has(key):
		var actions: AnimationLibrary = ACTIONS[key]
		if not _libraries[key].has_animation(&"death"):
			_libraries[key].add_animation(&"death", actions.get_animation(&"death"))
		model.set_meta("soldier_actions", actions)
	model.set_meta("voxel_rig", true)
	apply_neon_rim(model, key)
	_add_cloth_springs(model, skeleton, path)
	return model

## Remodels whose cape is a separate mesh skinned to the two Bone_022-027 chains, so
## the chains can swing without tearing the body (the older fused shells cannot).
## Third-person long-gun size per skin (records/leader03/phase4/HOLD-AND-BARREL.md):
## the slim v3 Leader 03 has 0.32 m arms, too short for the catalog's 1.3 m guns
## to reach the handguard. Pistols and the hammer keep their size.
const HELD_GUN_SCALE := {"hero2": 0.8}
const CLOTH_SPRING_MODELS := ["engineer-leader03-v2", "engineer-leader03-v3"]
## [root, end] of each cape chain; root hangs off Spine2.
const CLOTH_CHAINS := [["Bone_024", "Bone_022"], ["Bone_027", "Bone_025"]]

## Presentation only: secondary motion on the cape. Centred on the model root, so it
## follows the character's own animation and never reacts to teleports or network
## position snaps. Capsules on the back and thighs keep the cape out of the body.
static func _add_cloth_springs(model: Node3D, skeleton: Skeleton3D, path: String) -> void:
	if not CLOTH_SPRING_MODELS.has(path.get_file().get_basename()):
		return
	for chain in CLOTH_CHAINS:
		if skeleton.find_bone(chain[0]) < 0 or skeleton.find_bone(chain[1]) < 0:
			return
	var sim := SpringBoneSimulator3D.new()
	sim.name = "ClothSprings"
	skeleton.add_child(sim)
	for spec in [["mixamorig_Spine1", 0.095, 0.46], ["mixamorig_LeftUpLeg", 0.075, 0.40], ["mixamorig_RightUpLeg", 0.075, 0.40]]:
		var capsule := SpringBoneCollisionCapsule3D.new()
		capsule.bone_name = spec[0]
		capsule.radius = spec[1]
		capsule.height = spec[2]
		if spec[0] != "mixamorig_Spine1":
			capsule.position_offset = Vector3(0, spec[2] * 0.5, 0)  # thigh bones point down the leg
		sim.add_child(capsule)
	sim.setting_count = CLOTH_CHAINS.size()
	for i in CLOTH_CHAINS.size():
		sim.set_root_bone_name(i, CLOTH_CHAINS[i][0])
		sim.set_end_bone_name(i, CLOTH_CHAINS[i][1])
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_direction(i, SpringBoneSimulator3D.BONE_DIRECTION_PLUS_Y)
		sim.set_end_bone_length(i, 0.14)
		sim.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_NODE)
		sim.set_center_node(i, sim.get_path_to(model))
		sim.set_radius(i, 0.02)
		sim.set_stiffness(i, 3.5)
		sim.set_drag(i, 0.6)
		sim.set_gravity(i, 0.25)
		sim.set_gravity_direction(i, Vector3.DOWN)
		sim.set_enable_all_child_collisions(i, true)

static func _author_clips(animator: AnimationPlayer, skeleton: Skeleton3D, body_motion: AnimationLibrary, walk_motion: AnimationLibrary, takes: Dictionary = {}) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	var idle := animator.get_animation(takes.get("idle", &"idle_001"))
	var run := animator.get_animation(takes.get("run", &"run_001"))
	# All actors use normalized copies instead of mixing source run_001 with the
	# locally-authored armed loop.  That keeps remote and local cadence aligned.
	# The earlier 0.53 s loop read as a sprint even at normal movement speed.
	# A standing character holds one frame of the idle take and only breathes and
	# shifts its weight; the one look around comes rarely (see _calm_idle).
	library.add_animation(&"idle", _calm_idle(idle, skeleton, {
		"LeftArm": [Vector3(0, 0, IDLE_ARM_ABDUCTION), Vector3(0, 0, IDLE_ARM_ABDUCTION)],
		"RightArm": [Vector3(0, 0, -IDLE_ARM_ABDUCTION), Vector3(0, 0, -IDLE_ARM_ABDUCTION)],
	}))
	library.add_animation(&"run", _clip(run, skeleton, 0.88, true, {}))
	library.add_animation(&"back_run", _clip(run, skeleton, 0.94, true, {}, true))
	library.add_animation(&"strafe_left", _clip(run, skeleton, 0.88, true, {
		"LeftUpLeg": [Vector3(0, 0, -13), Vector3(0, 0, 8), Vector3(0, 0, -13)],
		"RightUpLeg": [Vector3(0, 0, -9), Vector3(0, 0, 12), Vector3(0, 0, -9)],
		"Spine": [Vector3(0, 0, 9), Vector3(0, 0, 6), Vector3(0, 0, 9)],
	}))
	library.add_animation(&"strafe_right", _clip(run, skeleton, 0.88, true, {
		"LeftUpLeg": [Vector3(0, 0, 9), Vector3(0, 0, -12), Vector3(0, 0, 9)],
		"RightUpLeg": [Vector3(0, 0, 13), Vector3(0, 0, -8), Vector3(0, 0, 13)],
		"Spine": [Vector3(0, 0, -9), Vector3(0, 0, -6), Vector3(0, 0, -9)],
	}))
	# A three-phase ready pose makes the weapon read as being actively supported
	# rather than frozen to the wrist between shots.  It is intentionally subtle
	# so reticle aim stays stable and this still works on every imported skin.
	library.add_animation(&"rifle_ready", _steady_torso(_clip(idle, skeleton, idle.length if body_motion else 1.15, true, {
		"RightArm": [Vector3(-42, -8, 7), Vector3(-45, -8, 8), Vector3(-42, -8, 7)],
		"RightForeArm": [Vector3(-43, 0, 0), Vector3(-46, 0, 0), Vector3(-43, 0, 0)],
		"LeftArm": [Vector3(-28, 10, -7), Vector3(-31, 10, -6), Vector3(-28, 10, -7)],
		"LeftForeArm": [Vector3(-44, -8, 0), Vector3(-47, -8, 0), Vector3(-44, -8, 0)],
		"Spine": [Vector3(1, 0, 0), Vector3(-2, 1, 0), Vector3(1, 0, 0)],
	}), AIM_TORSO_SWAY))
	# A shot holds one idle frame; the whole idle squeezed into 0.32 s shook the head.
	library.add_animation(&"rifle_fire", _clip(idle, skeleton, 0.32, false, {
		"RightArm": [Vector3(-42, -8, 7), Vector3(-54, -8, 7), Vector3(-48, -8, 7), Vector3(-42, -8, 7)],
		"RightForeArm": [Vector3(-43, 0, 0), Vector3(-54, 0, 0), Vector3(-48, 0, 0), Vector3(-43, 0, 0)],
		"LeftArm": [Vector3(-28, 10, -7), Vector3(-33, 10, -6), Vector3(-30, 10, -7), Vector3(-28, 10, -7)],
		"LeftForeArm": [Vector3(-44, -8, 0), Vector3(-49, -8, 0), Vector3(-46, -8, 0), Vector3(-44, -8, 0)],
		"Spine": [Vector3(1, 0, 0), Vector3(-8, 3, 0), Vector3(-4, 1, 0), Vector3(1, 0, 0)],
	}, false, Vector2(0.0, 0.01)))
	library.add_animation(&"reload", _clip(idle, skeleton, 1.12, false, {
		"RightArm": [Vector3(-42, -8, 7), Vector3(-31, 8, -5), Vector3(-19, 17, -11), Vector3(-31, 8, -5), Vector3(-42, -8, 7)],
		"RightForeArm": [Vector3(-43, 0, 0), Vector3(-51, 0, -5), Vector3(-64, 0, -8), Vector3(-51, 0, -5), Vector3(-43, 0, 0)],
		"LeftArm": [Vector3(-28, 0, 0), Vector3(-34, 7, 14), Vector3(-42, 11, 27), Vector3(-34, 7, 14), Vector3(-28, 0, 0)],
		"LeftForeArm": [Vector3(-44, -8, 0), Vector3(-57, -10, 8), Vector3(-68, -13, 16), Vector3(-57, -10, 8), Vector3(-44, -8, 0)],
		"Head": [Vector3.ZERO, Vector3(8, 0, 0), Vector3(14, 0, 0), Vector3(8, 0, 0), Vector3.ZERO],
	}))
	library.add_animation(&"jump", _clip(idle, skeleton, 0.68, false, {
		"LeftUpLeg": [Vector3(-18, 0, 0), Vector3(-53, 0, 0), Vector3(-12, 0, 0)],
		"RightUpLeg": [Vector3(15, 0, 0), Vector3(26, 0, 0), Vector3(-10, 0, 0)],
		"LeftLeg": [Vector3(18, 0, 0), Vector3(43, 0, 0), Vector3(16, 0, 0)],
		"RightLeg": [Vector3(27, 0, 0), Vector3(65, 0, 0), Vector3(16, 0, 0)],
		"Spine": [Vector3(11, 0, 0), Vector3(-6, 0, 0), Vector3(12, 0, 0)],
	}))
	# In-place mantle: the elevation driven by the mover lifts the body, so the
	# take's own hip rise is removed to stop the character floating above the ledge.
	var climb := animator.get_animation(&"climb_001") if takes.is_empty() else null
	if climb != null:
		library.add_animation(&"climb", _clip(climb, skeleton, climb_up_duration(CLIMB_NOMINAL_HEIGHT), false, {}, false, CLIMB_SOURCE, true))
	# Falling pose for drops: knees drawn up, arms out for balance.
	library.add_animation(&"fall", _clip(idle, skeleton, 0.5, true, {
		"LeftUpLeg": [Vector3(-34, 0, -4), Vector3(-40, 0, -4), Vector3(-34, 0, -4)],
		"RightUpLeg": [Vector3(-22, 0, 4), Vector3(-28, 0, 4), Vector3(-22, 0, 4)],
		"LeftLeg": [Vector3(38, 0, 0), Vector3(46, 0, 0), Vector3(38, 0, 0)],
		"RightLeg": [Vector3(30, 0, 0), Vector3(36, 0, 0), Vector3(30, 0, 0)],
		"LeftArm": [Vector3(-8, 0, -38), Vector3(-12, 0, -44), Vector3(-8, 0, -38)],
		"RightArm": [Vector3(-8, 0, 38), Vector3(-12, 0, 44), Vector3(-8, 0, 38)],
		"Spine": [Vector3(8, 0, 0), Vector3(10, 0, 0), Vector3(8, 0, 0)],
	}))
	library.add_animation(&"land", _clip(idle, skeleton, 0.28, false, {
		"LeftUpLeg": [Vector3(-22, 0, 0), Vector3(-29, 0, 5), Vector3.ZERO],
		"RightUpLeg": [Vector3(-22, 0, 0), Vector3(-29, 0, -5), Vector3.ZERO],
		"Spine": [Vector3(13, 0, 0), Vector3(21, 0, 0), Vector3.ZERO],
	}))
	# Knife: cock high to the right by 0.055 s, an accelerating diagonal cut down
	# and across that lands at 0.165 s (inside the blade's 0.175 s hit sweep), a
	# short hold, then the same easy return.  Keys every 0.055 s.
	library.add_animation(&"melee_swing", _clip(idle, skeleton, 0.44, false, {
		"RightArm": [Vector3(6, -14, 13), Vector3(22, -42, 36), Vector3(-6, -22, 18), Vector3(-96, 30, -30), Vector3(-99, 32, -32), Vector3(-72, 22, -22), Vector3(-40, 12, -12), Vector3(-13, 4, -4), Vector3.ZERO],
		"RightForeArm": [Vector3(-22, 0, 0), Vector3(-46, 0, 0), Vector3(-40, 0, 0), Vector3(-8, 0, 0), Vector3(-6, 0, 0), Vector3(-10, 0, 0), Vector3(-14, 0, 0), Vector3(-8, 0, 0), Vector3.ZERO],
		"Spine": [Vector3(0, -8, 0), Vector3(0, -22, 4), Vector3(4, -12, 3), Vector3(20, 32, 0), Vector3(21, 33, 0), Vector3(14, 24, 0), Vector3(8, 14, 0), Vector3(3, 5, 0), Vector3.ZERO],
	}))
	library.add_animation(&"hurt", _clip(idle, skeleton, 0.38, false, {
		"Spine": [Vector3.ZERO, Vector3(-16, 11, 7), Vector3.ZERO],
		"Head": [Vector3.ZERO, Vector3(-10, -13, -9), Vector3.ZERO],
	}))
	var ready := library.get_animation(&"rifle_ready")
	var walks := ["run", "back_run", "strafe_left", "strafe_right"]
	if not takes.is_empty():
		walks.append_array(_add_meshy_takes(library, animator, skeleton, takes))
		ready = library.get_animation(&"rifle_ready")
	if body_motion:
		# Eight in-place FBX cycles from Human Soldier Animations FREE, baked
		# onto this soldier skeleton. The recording drives the pelvis through the head
		# and both legs. Weapon hands take their pose independently.
		for gait in body_motion.get_animation_list():
			if library.has_animation(gait):
				library.remove_animation(gait)
			else:
				walks.append(gait)
			var body := _clip(body_motion.get_animation(gait), skeleton, 0.82, true, {})
			library.add_animation(gait, _with_arm_pose(body, idle))
		for gait in walk_motion.get_animation_list():
			var take := walk_motion.get_animation(gait)
			var name := walk_name(gait)
			library.add_animation(name, _with_arm_pose(_clip(take, skeleton, take.length, true, {}), idle))
			walks.append(name)
	for locomotion in walks:
		var legs := library.get_animation(locomotion)
		library.add_animation(StringName("armed_" + str(locomotion)), _steady_torso(_armed_clip(legs, ready), ARMED_TORSO_SWAY))
	return library

## Ledge traversal timing shared by the local mover and remote presentation.
## The imported climb_001 take is a 3.5 s wall climb whose hips rise about one
## body height; only 0.9-3.4 s is the actual mantle.  The clip below is that
## window made in-place, and CLIMB_RISE is its normalised hip rise sampled every
## 0.1 s, so the elevation that moves the whole body matches the hands and feet.
const CLIMB_SOURCE := Vector2(0.9, 3.4)
const CLIMB_RISE := [0.0, 0.0, 0.048, 0.163, 0.26, 0.327, 0.385, 0.442, 0.49, 0.538, 0.587, 0.654, 0.692, 0.712, 0.721, 0.76, 0.808, 0.846, 0.875, 0.894, 0.933, 0.962, 0.981, 0.99, 1.0, 1.0]
const CLIMB_NOMINAL_HEIGHT := 1.6
const DROP_STEP := 0.12
const DROP_GRAVITY := 14.0

static func climb_up_duration(height: float) -> float:
	return clampf(0.55 + 0.25 * height, 0.62, 1.0)

static func climb_rise(progress: float) -> float:
	var phase := clampf(progress, 0.0, 1.0) * (CLIMB_RISE.size() - 1)
	var first := mini(int(phase), CLIMB_RISE.size() - 2)
	return lerpf(float(CLIMB_RISE[first]), float(CLIMB_RISE[first + 1]), phase - first)

## A drop is a short step off the edge followed by a free fall.
static func drop_duration(height: float) -> float:
	return DROP_STEP + sqrt(2.0 * maxf(height, 0.05) / DROP_GRAVITY)

## Fraction of the drop height still remaining at `progress` (1 at the edge, 0 on landing).
static func drop_remaining(progress: float, height: float) -> float:
	var total := drop_duration(height)
	var fall := maxf(0.0, clampf(progress, 0.0, 1.0) * total - DROP_STEP)
	return clampf(1.0 - 0.5 * DROP_GRAVITY * fall * fall / maxf(height, 0.05), 0.0, 1.0)

static func _author_meshy_clips(animator: AnimationPlayer, skeleton: Skeleton3D) -> AnimationLibrary:
	return _author_clips(animator, skeleton, null, null, MESHY_TAKES)

## Seconds of each Meshy action take that the game plays (start, end).
const MESHY_HURT_WINDOW := Vector2(0.0, 0.7)
const MESHY_HURT_LENGTH := 0.5
const MESHY_RELOAD_LENGTH := 1.6
const MESHY_JUMP_WINDOW := Vector2(0.5, 1.1)
const MESHY_JUMP_LENGTH := 0.6
const MESHY_FALL_WINDOW := Vector2(0.85, 0.86)
const MESHY_LAND_WINDOW := Vector2(0.2, 1.3)
const MESHY_LAND_LENGTH := 0.45
const MESHY_LAND_DEPTH := 0.5
const MESHY_MELEE_WINDOW := Vector2(0.3, 1.0)
const MESHY_MELEE_LENGTH := 0.44
## Knife timeline over the 0.44 s slash, same first and last frames: a short
## cock, then the cut accelerates into contact at 0.165 s (inside the 0.175 s the
## blade's hit sweep samples, where the first-person and soldier cuts also land),
## a brief hold on the follow-through, and the original recovery.
const MESHY_MELEE_KEYS := [
	[0.0, 0.0, "", 0.0],
	[0.08, 0.10, "inout", 0.0],
	[0.165, 0.235, "in2", 0.0],
	[0.205, 0.27, "out", 0.0],
	[0.44, 0.44, "inout", 0.0],
]
## Extra forward bend through the chest across the slash (pitch, degrees).
const MESHY_MELEE_REACH := {
	"Spine": [Vector3.ZERO, Vector3.ZERO, Vector3(3, 0, 0), Vector3(8, 0, 0), Vector3(13, 0, 0), Vector3(14, 0, 0), Vector3(11, 0, 0), Vector3(6, 0, 0), Vector3(2, 0, 0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	"Spine2": [Vector3.ZERO, Vector3.ZERO, Vector3(3, 0, 0), Vector3(9, 0, 0), Vector3(15, 0, 0), Vector3(16, 0, 0), Vector3(12, 0, 0), Vector3(6, 0, 0), Vector3(2, 0, 0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	"RightArm": [Vector3.ZERO, Vector3.ZERO, Vector3(0, 0, 6), Vector3(0, 0, 16), Vector3(0, 0, 26), Vector3(0, 0, 28), Vector3(0, 0, 22), Vector3(0, 0, 12), Vector3(0, 0, 4), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
}
## Heavy hammer timeline: [clip time, take time, easing into that key, share of
## the idle pose].  The take's own swing runs at one even pace and the old window
## cut it off mid-fall at chest height.  Here the lift decelerates into a held
## peak, the drop accelerates hard into a strike at hip level and below, the blow
## holds a beat, and only then does the body straighten.  Contact lands at
## 0.37 s, inside the 0.39 s window the hammer's hit sweep samples.
const MESHY_HAMMER_KEYS := [
	[0.0, 0.62, "", 0.0],
	[0.22, 1.14, "inout", 0.0],
	[0.30, 1.22, "linear", 0.0],
	[0.37, 1.66, "in", 0.0],
	[0.47, 1.76, "out", 0.0],
	[0.75, 1.83, "inout", 0.85],
]
const MESHY_HAMMER_IMPACT := 0.37
## Ground speeds (m/s) the view's run and walk gait rates are normalised to.
const RUN_SPEED := 2.5
const WALK_SPEED := 1.5

static func _rest_hips_height(skeleton: Skeleton3D) -> float:
	var hips := skeleton.find_bone(PREFIX + "Hips")
	return skeleton.get_bone_rest(hips).origin.y if hips >= 0 else 0.0

## Replaces the procedural stand-ins with the remodel's motion-captured takes and
## returns the extra walk clips that also need armed copies.  All loops are made
## in-place (the mover owns world position); the death keeps its own root motion
## because the body falls back from where it stood.
static func _add_meshy_takes(library: AnimationLibrary, animator: AnimationPlayer, skeleton: Skeleton3D, takes: Dictionary) -> Array:
	var source := func(purpose: String) -> Animation:
		return animator.get_animation(takes[purpose]) if animator.has_animation(takes.get(purpose, &"")) else null
	var extra: Array = []
	# The take turns the head and hips up to 55 degrees every 4 s; standing still
	# holds its first frame instead, breathing, with one small glance per loop.
	var idle_take: Animation = source.call("idle")
	library.add_animation(&"idle", _calm_idle(idle_take, skeleton))
	# Two-handed rifle hold from the first frame of the aiming take.  While a gun
	# is up the body holds one idle frame and only breathes, and every shot recoils
	# from that same frame, so aiming and firing never pull the head around.
	var aim: Animation = source.call("aim")
	var aim_pose: Animation = null
	if aim != null:
		aim_pose = _clip(aim, skeleton, 0.5, true, {}, false, Vector2(0.0, 0.01))
		library.add_animation(&"rifle_ready", _armed_clip(_clip(idle_take, skeleton, 3.0, true, {
			"Spine2": [Vector3.ZERO, Vector3(-1.5, 0, 0), Vector3.ZERO],
			"Head": [Vector3.ZERO, Vector3(0.8, 0, 0), Vector3.ZERO],
		}, false, AIM_FRAME), aim_pose))
		# One held idle frame plus recoil.  Squeezing the whole 4 s idle (head
		# glancing up to 55 degrees) into each 0.32 s shot whipped the head about.
		library.add_animation(&"rifle_fire", _armed_clip(_clip(source.call("idle"), skeleton, 0.32, false, {
			"Spine": [Vector3.ZERO, Vector3(-7, 3, 0), Vector3(-3, 1, 0), Vector3.ZERO],
			"Spine2": [Vector3.ZERO, Vector3(-5, 0, 0), Vector3(-2, 0, 0), Vector3.ZERO],
			"Head": [Vector3.ZERO, Vector3(4, 0, 0), Vector3(2, 0, 0), Vector3.ZERO],
		}, false, AIM_FRAME), aim_pose))
	var run: Animation = source.call("run")
	library.add_animation(&"run", _clip(run, skeleton, run.length, true, {}))
	var walk: Animation = source.call("walk")
	if walk != null:
		library.add_animation(&"walk", _clip(walk, skeleton, walk.length, true, {}))
	var back: Animation = source.call("back")
	if back != null:
		library.add_animation(&"walk_backward", _clip(back, skeleton, back.length, true, {}))
	# Armed walking forward gets the aiming arms over the ordinary walk's legs, like
	# every other armed gait (see _armed_clip). The motion-captured shooting walk
	# (MESHY_TAKES "armed_walk") leaned the chest ~12 degrees back with the chin down
	# and took 0.33 m/s steps under a 1.5 m/s mover, so it is no longer used.
	if library.has_animation(&"walk"):
		extra.append("walk")
	if library.has_animation(&"walk_backward"):
		extra.append("walk_backward")
	# Upright directional jogs with relaxed arms.  The unarmed (knife, hammer,
	# grenade) gait plays them as they are; guns get armed_ copies with the
	# aiming arms.  Cadence is eased toward the mover's run/walk speed without
	# turning a jog into a sprint or a shuffle.
	for gait in MESHY_GAITS:
		var spec: Array = MESHY_GAITS[gait]
		if not animator.has_animation(spec[0]):
			continue
		var take := animator.get_animation(spec[0])
		var stride: float = spec[2]
		var pace: float = spec[3] / stride
		var window := Vector2(spec[1], spec[1] + stride)
		var side: bool = gait in ["strafe_left", "strafe_right"]
		var mirror: bool = spec.size() > 4 and spec[4] == "mirror"
		var shape := func(clip: Animation) -> Animation:
			if mirror:
				clip = _mirror_clip(clip, skeleton)
			return _face_forward(clip, skeleton, MESHY_STRAFE_HIPS_YAW) if side else clip
		library.add_animation(StringName(gait), shape.call(_clip(take, skeleton, stride * clampf(pace / RUN_SPEED, 0.75, 1.0), true, {}, false, window, false, MESHY_LOOP_SEAM)))
		if not gait in ["strafe_left", "strafe_right", "back_run"]:
			extra.append(gait)
		# The backward walk comes from the backpedal take unless a walk take exists.
		if gait == "back_run" and library.has_animation(&"walk_backward"):
			continue
		var walk_gait := walk_name(StringName(gait))
		library.add_animation(walk_gait, shape.call(_clip(take, skeleton, stride * clampf(pace / WALK_SPEED, 1.0, 1.35), true, {}, false, window, false, MESHY_LOOP_SEAM)))
		extra.append(str(walk_gait))
	# Jump: push-off through the tucked apex; the mover owns the height, so the
	# take's own rise is dropped.  Drops loop the apex pose; landings absorb the
	# impact and stand back up quickly enough not to stall a moving player.
	var jump: Animation = source.call("jump")
	if jump != null:
		var arms := ["Arm", "Shoulder", "Hand"]
		# The take flings the arms out wide; keep them closer to the body.
		# The take also drops the chin ~45 degrees; keep only a slight nod (HeadAim
		# owns the local player's head, this is what everyone else sees).
		var nod := ["Neck", "Head"]
		library.add_animation(&"jump", _soften(_soften(_clip(jump, skeleton, MESHY_JUMP_LENGTH, false, {}, false, MESHY_JUMP_WINDOW, true), idle_take, 0.45, arms), idle_take, MESHY_JUMP_HEAD_SOFTEN, nod))
		library.add_animation(&"fall", _soften(_soften(_clip(jump, skeleton, 0.5, true, {}, false, MESHY_FALL_WINDOW, true, 0.0, _rest_hips_height(skeleton)), idle_take, 0.45, arms), idle_take, MESHY_JUMP_HEAD_SOFTEN, nod))
	var land: Animation = source.call("land")
	if land != null:
		# The recorded landing is a deep squat for a big drop; a hop gets about half of it.
		library.add_animation(&"land", _soften(_clip(land, skeleton, MESHY_LAND_LENGTH, false, {}, false, MESHY_LAND_WINDOW), idle_take, MESHY_LAND_DEPTH))
	var melee: Animation = source.call("melee")
	if melee != null:
		# Full arm swing, but only half the take's lunge through the hips, spine and
		# head: the first-person eye rides the head, and a sword lunge read as shake.
		# The body commits more to the cut than before (hips and spine keep 75% of
		# the take) while the neck and head stay half-softened for the first-person
		# eye; the chest bends into the cut so the blade sweeps low enough for crates.
		var slash := _clip(melee, skeleton, MESHY_MELEE_LENGTH, false, MESHY_MELEE_REACH, false, MESHY_MELEE_WINDOW)
		slash = _soften(_soften(slash, idle_take, 0.75, ["Hips", "Spine"]), idle_take, 0.5, ["Neck", "Head"])
		library.add_animation(&"melee_swing", _retime(slash, MESHY_MELEE_KEYS, idle_take))
	var hammer: Animation = source.call("hammer")
	if hammer != null:
		# Two-handed overhead smash for the engineer hammer; the body leans into it
		# a little more than the knife but still spares the first-person eye.
		var swing := _clip(hammer, skeleton, hammer.length, false, {})
		library.add_animation(&"hammer_swing", _soften(_retime(swing, MESHY_HAMMER_KEYS, idle_take), idle_take, 0.8, ["Hips", "Spine", "Neck", "Head"]))
	var climb: Animation = source.call("climb")
	if climb != null:
		library.add_animation(&"climb", _clip(climb, skeleton, climb_up_duration(CLIMB_NOMINAL_HEIGHT), false, {}, false, Vector2(0.0, -1.0), true))
	var hurt: Animation = source.call("hurt")
	if hurt != null:
		library.add_animation(&"hurt", _clip(hurt, skeleton, MESHY_HURT_LENGTH, false, {}, false, MESHY_HURT_WINDOW))
	var reload: Animation = source.call("reload")
	if reload != null:
		library.add_animation(&"reload", _clip(reload, skeleton, MESHY_RELOAD_LENGTH, false, {}))
	var death: Animation = source.call("death")
	if death != null:
		var fall := death.duplicate() as Animation
		fall.loop_mode = Animation.LOOP_NONE
		library.add_animation(&"death", fall)
	return extra


## Standing idle loop (seconds) for short takes; a take of 12 s or more keeps its own
## length.  Four breaths and one slow weight shift per loop, and a single short
## look to one side halfway through, so the secondary motion is occasional.
const IDLE_LOOP := 16.0
const IDLE_BREATHS := 4
const IDLE_GLANCE_AT := 0.5
const IDLE_GLANCE_LENGTH := 3.2

## A still idle: the first frame of `take` held, with breathing through the chest
## and shoulders, a slight side-to-side weight shift (legs counter the pelvis so
## the feet stay planted) and one restrained glance (about 15-20 degrees across
## head, neck and chest) once per loop.  `base` offsets (constant arm angles)
## are added throughout.
static func _calm_idle(take: Animation, skeleton: Skeleton3D, base := {}) -> Animation:
	var loop := take.length if take.length >= 12.0 else IDLE_LOOP
	var count := int(loop * 4.0) + 1
	var offsets := {}
	for bone in ["Hips", "Spine", "Spine2", "Neck", "Head", "LeftShoulder", "RightShoulder", "LeftUpLeg", "RightUpLeg", "LeftArm", "RightArm"]:
		offsets[bone] = []
	for index in count:
		var t := loop * index / (count - 1)
		var breath := 0.5 - 0.5 * cos(TAU * IDLE_BREATHS * t / loop)
		var shift := sin(TAU * t / loop)
		var glance := Vector2.ZERO
		var u := (t - IDLE_GLANCE_AT * loop) / IDLE_GLANCE_LENGTH
		if u > 0.0 and u < 1.0:
			# Ease out to one side, hold, drift a little past centre, settle.
			var yaw := 0.0
			if u < 0.3:
				yaw = smoothstep(0.0, 1.0, u / 0.3)
			elif u < 0.55:
				yaw = 1.0 - 0.1 * (u - 0.3) / 0.25
			elif u < 0.8:
				yaw = lerpf(0.9, -0.25, smoothstep(0.0, 1.0, (u - 0.55) / 0.25))
			else:
				yaw = -0.25 * (1.0 - smoothstep(0.0, 1.0, (u - 0.8) / 0.2))
			glance = Vector2(yaw, sin(PI * u))
		offsets["Hips"].append(Vector3(0, 0.8 * shift, 1.2 * shift))
		offsets["LeftUpLeg"].append(Vector3(0, 0, -1.2 * shift))
		offsets["RightUpLeg"].append(Vector3(0, 0, -1.2 * shift))
		offsets["Spine"].append(Vector3(-0.6 * breath, -0.4 * shift, -0.9 * shift))
		offsets["Spine2"].append(Vector3(-1.2 * breath, 2.5 * glance.x, 0))
		offsets["Neck"].append(Vector3(0, 5.0 * glance.x, 0))
		offsets["Head"].append(Vector3(1.0 * breath - 2.0 * glance.y, 10.0 * glance.x, 0))
		offsets["LeftShoulder"].append(Vector3(0, 0, 0.8 * breath))
		offsets["RightShoulder"].append(Vector3(0, 0, -0.8 * breath))
		var arms: Array = base.get("LeftArm", [Vector3.ZERO])
		offsets["LeftArm"].append(arms[0] + Vector3(0, 0, 0.6 * breath))
		arms = base.get("RightArm", [Vector3.ZERO])
		offsets["RightArm"].append(arms[0] - Vector3(0, 0, 0.6 * breath))
	return _clip(take, skeleton, loop, true, offsets, false, Vector2(0.0, 0.01))

## Resamples `clip` along a piecewise timeline so one take can be given weight:
## each key is [clip time, source time, easing into it ("in", "out", "inout",
## "linear"), share of `rest`'s first frame].  Easing shapes the speed between
## keys (an "in" segment accelerates into its key), which a uniform window
## cannot do.
static func _retime(clip: Animation, keys: Array, rest: Animation) -> Animation:
	var result := Animation.new()
	var last: Array = keys[keys.size() - 1]
	result.length = float(last[0])
	result.loop_mode = Animation.LOOP_NONE
	var steps := ceili(result.length * 60.0)
	for track in clip.get_track_count():
		var kind := clip.track_get_type(track)
		var path := clip.track_get_path(track)
		var copy := result.add_track(kind)
		result.track_set_path(copy, path)
		var base := rest.find_track(path, kind)
		for index in range(steps + 1):
			var stamp := result.length * index / steps
			var segment := 1
			while segment < keys.size() - 1 and stamp > float(keys[segment][0]):
				segment += 1
			var from: Array = keys[segment - 1]
			var to: Array = keys[segment]
			var progress := clampf((stamp - float(from[0])) / maxf(float(to[0]) - float(from[0]), 0.0001), 0.0, 1.0)
			match str(to[2]):
				"in":
					progress = progress * progress * progress
				"in2":
					progress = progress * progress
				"out":
					progress = 1.0 - pow(1.0 - progress, 2.0)
				"inout":
					progress = smoothstep(0.0, 1.0, progress)
			var sample := lerpf(float(from[1]), float(to[1]), progress)
			var settle := lerpf(float(from[3]), float(to[3]), progress)
			if kind == Animation.TYPE_ROTATION_3D:
				var rotation := clip.rotation_track_interpolate(track, sample)
				if base >= 0 and settle > 0.0:
					rotation = rotation.slerp(rest.rotation_track_interpolate(base, 0.0), settle)
				result.rotation_track_insert_key(copy, stamp, rotation)
			elif kind == Animation.TYPE_POSITION_3D:
				var position := clip.position_track_interpolate(track, sample)
				if base >= 0 and settle > 0.0:
					position = position.lerp(rest.position_track_interpolate(base, 0.0), settle)
				result.position_track_insert_key(copy, stamp, position)
	return result

## Pulls `clip` part-way back toward the first frame of `rest`: `weight` 1 keeps
## the take, 0 is the rest pose.  Only bones whose name contains one of `bones`
## are touched (empty = all), so a take's legs can stay full while its arms calm.
static func _soften(clip: Animation, rest: Animation, weight: float, bones: Array = []) -> Animation:
	for track in clip.get_track_count():
		var kind := clip.track_get_type(track)
		var path := clip.track_get_path(track)
		var bone := str(path.get_concatenated_subnames())
		if not bones.is_empty() and not bones.any(func(part: String) -> bool: return part in bone):
			continue
		var base := rest.find_track(path, kind)
		if base < 0:
			continue
		for key in clip.track_get_key_count(track):
			var value = clip.track_get_key_value(track, key)
			if kind == Animation.TYPE_ROTATION_3D:
				clip.track_set_key_value(track, key, rest.rotation_track_interpolate(base, 0.0).slerp(value, weight))
			elif kind == Animation.TYPE_POSITION_3D:
				clip.track_set_key_value(track, key, rest.position_track_interpolate(base, 0.0).lerp(value, weight))
	return clip

static func _twin_bone(bone: String) -> String:
	if "Left" in bone:
		return bone.replace("Left", "Right")
	if "Right" in bone:
		return bone.replace("Right", "Left")
	return bone

## Left-right mirror of a clip on a symmetric rig: each rotation is taken to the
## global rest frame, reflected across the body's centre plane and handed to the
## opposite-side bone.  The hips' sideways offset flips with it.
static func _mirror_clip(source: Animation, skeleton: Skeleton3D) -> Animation:
	var clip := source.duplicate() as Animation
	for track in source.get_track_count():
		var kind := source.track_get_type(track)
		var path := source.track_get_path(track)
		var bone := str(path.get_concatenated_subnames())
		var twin := _twin_bone(bone)
		var from := skeleton.find_bone(bone)
		var to := skeleton.find_bone(twin)
		if from < 0 or to < 0:
			continue
		clip.track_set_path(track, NodePath(str(path).replace(":" + bone, ":" + twin)))
		if kind == Animation.TYPE_ROTATION_3D:
			var g_from := skeleton.get_bone_global_rest(from).basis.get_rotation_quaternion()
			var g_to := skeleton.get_bone_global_rest(to).basis.get_rotation_quaternion()
			var r_from := skeleton.get_bone_rest(from).basis.get_rotation_quaternion()
			var r_to := skeleton.get_bone_rest(to).basis.get_rotation_quaternion()
			for key in source.track_get_key_count(track):
				var value: Quaternion = source.track_get_key_value(track, key)
				var world := g_from * (r_from.inverse() * value) * g_from.inverse()
				var reflected := Quaternion(world.x, -world.y, -world.z, world.w)
				clip.track_set_key_value(track, key, (r_to * (g_to.inverse() * reflected * g_to)).normalized())
		elif kind == Animation.TYPE_POSITION_3D:
			var twin_track := source.find_track(NodePath(str(path).replace(":" + bone, ":" + twin)), kind)
			for key in source.track_get_key_count(track):
				var value: Vector3 = source.track_get_key_value(track, key)
				if twin == bone:
					value.x = -value.x
				elif twin_track >= 0:
					value = source.track_get_key_value(twin_track, key)
				clip.track_set_key_value(track, key, value)
	return clip

static func _clip_track(clip: Animation, bone: String) -> int:
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and str(clip.track_get_path(track).get_concatenated_subnames()) == PREFIX + bone:
			return track
	return -1

static func _heading(rotation: Quaternion) -> float:
	var ahead := Basis(rotation) * Vector3.BACK
	return atan2(ahead.x, ahead.z)

## Re-aims a run that faces its travel direction: the pelvis is turned back
## until it leads the aim by `hips_yaw` degrees, and the spine counter-twists so
## the chest (and the aiming arms on top of it) face straight ahead.  Assumes
## every track is keyed at the same times, as _clip makes them.
static func _face_forward(clip: Animation, skeleton: Skeleton3D, hips_yaw: float) -> Animation:
	var hips := _clip_track(clip, "Hips")
	var spine := [_clip_track(clip, "Spine"), _clip_track(clip, "Spine1"), _clip_track(clip, "Spine2")]
	if hips < 0 or spine.has(-1):
		return clip
	var keys := clip.track_get_key_count(hips)
	var heading := 0.0
	for key in keys:
		heading += _heading(clip.track_get_key_value(hips, key))
	heading /= keys
	var turn := Quaternion(Vector3.UP, signf(heading) * deg_to_rad(hips_yaw) - heading)
	var thighs := [_clip_track(clip, "LeftUpLeg"), _clip_track(clip, "RightUpLeg")]
	for key in keys:
		var original: Quaternion = clip.track_get_key_value(hips, key)
		var turned := (turn * original).normalized()
		clip.track_set_key_value(hips, key, turned)
		# The thighs keep their recorded world heading, so the feet still step
		# along the real travel line while only the pelvis turns toward the aim.
		for thigh in thighs:
			if thigh >= 0:
				clip.track_set_key_value(thigh, key, (turned.inverse() * original * clip.track_get_key_value(thigh, key)).normalized())
	var chest := 0.0
	for key in keys:
		var chain: Quaternion = clip.track_get_key_value(hips, key)
		for track in spine:
			chain = chain * clip.track_get_key_value(track, key)
		chest += _heading(chain)
	var share := -(chest / keys) / spine.size()
	for key in keys:
		var parent: Quaternion = clip.track_get_key_value(hips, key)
		for track in spine:
			var local: Quaternion = clip.track_get_key_value(track, key)
			var axis := (parent.inverse() * Vector3.UP).normalized()
			local = (Quaternion(axis, share) * local).normalized()
			clip.track_set_key_value(track, key, local)
			parent = parent * local
	return clip

## Share of a gait's torso sway (spine, neck, head) kept while a gun is held:
## the legs carry the stride, the chest and sights stay quiet.
const ARMED_TORSO_SWAY := 0.3
## Share of the idle look-around kept while standing with a gun raised.
const AIM_TORSO_SWAY := 0.2
## Idle frame (s) the remodel holds while a gun is raised; shots recoil from it.
const AIM_FRAME := Vector2(0.0, 0.01)

static func _steady_torso(clip: Animation, keep: float) -> Animation:
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := str(clip.track_get_path(track).get_concatenated_subnames()).trim_prefix(PREFIX)
		if not bone in ["Spine", "Spine1", "Spine2", "Neck", "Head"]:
			continue
		var keys := clip.track_get_key_count(track)
		if keys == 0:
			continue
		var first: Quaternion = clip.track_get_key_value(track, 0)
		var total := Vector4.ZERO
		for key in keys:
			var value: Quaternion = clip.track_get_key_value(track, key)
			if value.dot(first) < 0.0:
				value = -value
			total += Vector4(value.x, value.y, value.z, value.w)
		total = total.normalized()
		var mean := Quaternion(total.x, total.y, total.z, total.w)
		for key in keys:
			clip.track_set_key_value(track, key, mean.slerp(clip.track_get_key_value(track, key), keep))
	# The pelvis swings with the stride; cancel most of that at the lower spine
	# so the chest (and the gun on it) keeps a steady heading.
	var hips := _clip_track(clip, "Hips")
	var chain := [_clip_track(clip, "Spine"), _clip_track(clip, "Spine1"), _clip_track(clip, "Spine2")]
	if hips < 0 or chain.has(-1) or clip.track_get_key_count(hips) != clip.track_get_key_count(chain[0]):
		return clip
	var count := clip.track_get_key_count(hips)
	var headings: Array[float] = []
	var around := Vector2.ZERO
	for key in count:
		var q: Quaternion = clip.track_get_key_value(hips, key)
		for track in chain:
			q = q * clip.track_get_key_value(track, key)
		headings.append(_heading(q))
		around += Vector2(cos(headings[-1]), sin(headings[-1]))
	var mean_heading := around.angle()
	for key in count:
		var pelvis: Quaternion = clip.track_get_key_value(hips, key)
		var drift := wrapf(headings[key] - mean_heading, -PI, PI)
		var fix := Quaternion((pelvis.inverse() * Vector3.UP).normalized(), -drift * (1.0 - keep))
		clip.track_set_key_value(chain[0], key, (fix * clip.track_get_key_value(chain[0], key)).normalized())
	return clip

static func walk_name(gait: StringName) -> StringName:
	if gait == &"run":
		return &"walk"
	if gait == &"back_run":
		return &"walk_backward"
	return StringName("walk_" + str(gait))

static func _with_arm_pose(body: Animation, pose: Animation) -> Animation:
	for track in pose.get_track_count():
		if pose.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var path := pose.track_get_path(track)
		var bone := str(path.get_concatenated_subnames())
		if "Arm" in bone or "Hand" in bone or "Shoulder" in bone:
			var arm := body.add_track(Animation.TYPE_ROTATION_3D)
			body.track_set_path(arm, path)
			body.rotation_track_insert_key(arm, 0, pose.rotation_track_interpolate(track, 0))
	return body

static func _armed_clip(locomotion: Animation, ready: Animation) -> Animation:
	var animation := locomotion.duplicate() as Animation
	for track in animation.get_track_count():
		if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var path := animation.track_get_path(track)
		var bone := str(path.get_concatenated_subnames())
		if not ("Arm" in bone or "Hand" in bone or "Shoulder" in bone):
			continue
		var ready_track := ready.find_track(path, Animation.TYPE_ROTATION_3D)
		if ready_track < 0:
			continue
		var rotation := ready.rotation_track_interpolate(ready_track, 0.13)
		for index in animation.track_get_key_count(track):
			animation.track_set_key_value(track, index, rotation)
	return animation

## `seam` (0-1) cross-fades that last fraction of a looping window into the pose
## one window earlier, so the final frame equals the first.  `ground_y` >= 0
## pins an in-place clip's hips to that height instead of the window's start.
static func _clip(source: Animation, skeleton: Skeleton3D, duration: float, loop: bool, offsets: Dictionary, reverse := false, window := Vector2(0.0, -1.0), in_place := false, seam := 0.0, ground_y := -1.0) -> Animation:
	var window_start := clampf(window.x, 0.0, source.length)
	var window_end := source.length if window.y < 0.0 else clampf(window.y, window_start, source.length)
	var span := window_end - window_start
	var clip := Animation.new()
	clip.length = duration
	clip.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	# Fixed-rate samples preserve the imported poses and keep copies small.
	var steps := maxi(6, ceili(duration * 24))
	for source_track in source.get_track_count():
		var kind := source.track_get_type(source_track)
		var path := source.track_get_path(source_track)
		if kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_POSITION_3D:
			continue
		if source.track_get_key_count(source_track) == 0:
			continue
		var name := str(path.get_concatenated_subnames())
		var bone := skeleton.find_bone(name)
		if bone < 0:
			continue
		var track := clip.add_track(kind)
		clip.track_set_path(track, path)
		var adjustments: Array = offsets.get(name.trim_prefix(PREFIX), [])
		var axes := skeleton.get_bone_global_rest(bone).basis.orthonormalized().inverse()
		for index in range(steps + 1):
			var ratio := float(index) / steps
			var sample := lerpf(window_start, window_end, 1.0 - ratio if reverse else ratio)
			var stamp := duration * ratio
			# Seam blend weight and the matching sample one stride earlier.
			var blend := 0.0
			var earlier := maxf(0.0, sample - span)
			if seam > 0.0 and not reverse and ratio > 1.0 - seam:
				blend = smoothstep(0.0, 1.0, (ratio - (1.0 - seam)) / seam)
			if kind == Animation.TYPE_ROTATION_3D:
				var rotation := source.rotation_track_interpolate(source_track, sample)
				if blend > 0.0:
					rotation = rotation.slerp(source.rotation_track_interpolate(source_track, earlier), blend)
				if not adjustments.is_empty():
					var phase := ratio * (adjustments.size() - 1)
					var first := int(phase)
					var angle: Vector3 = adjustments[first].lerp(adjustments[mini(first + 1, adjustments.size() - 1)], phase - first)
					var shift := Quaternion(axes * Vector3.RIGHT, deg_to_rad(angle.x))
					shift *= Quaternion(axes * Vector3.UP, deg_to_rad(angle.y))
					shift *= Quaternion(axes * Vector3.BACK, deg_to_rad(angle.z))
					rotation = (rotation * shift).normalized()
				clip.rotation_track_insert_key(track, stamp, rotation)
			else:
				var position := source.position_track_interpolate(source_track, sample)
				if blend > 0.0:
					position = position.lerp(source.position_track_interpolate(source_track, earlier), blend)
				if name.ends_with("_Hips"):
					var origin := source.position_track_interpolate(source_track, window_start)
					# Horizontally the hips stay over the skeleton's own rest, not where
					# the take starts: the leaders' shared run take (roles 3 and 5)
					# starts 0.45 skeleton units forward, which ran those bodies ~0.75 m
					# ahead of their position in every view. A mid-take loop window
					# still stays over the origin.
					var home := skeleton.get_bone_rest(bone).origin
					position.x = home.x
					position.z = home.z
					if in_place:
						# Keep crouches below the start height, drop any rise above it.
						var base := origin.y if ground_y < 0.0 else ground_y
						position.y = base + minf(0.0, position.y - origin.y)
				clip.position_track_insert_key(track, stamp, position)
	return clip

## Adds the shared neon edge-light overlay to every mesh of a character.  Hit
## feedback temporarily swaps the overlay and restores this one afterwards.
static func apply_neon_rim(model: Node3D, key: String) -> void:
	if not _rims.has(key):
		var material := ShaderMaterial.new()
		material.shader = NeonRim
		material.set_shader_parameter(&"rim_color", RIM_COLORS.get(key, Color("#39dfff")))
		if _skin_path(key) != "res://mold/skins/%s.glb" % key:
			# Smooth sculpted remodels catch far more grazing angles than the
			# blocky originals, so their edge light is thinner and dimmer.
			material.set_shader_parameter(&"strength", 0.32)
			material.set_shader_parameter(&"sharpness", 5.5)
		_rims[key] = material
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		if instance.material_overlay == null:
			instance.material_overlay = _rims[key]
	model.set_meta("neon_rim", key)

## The three soldier skins have arms set close to the body's centre line, so a
## held weapon or hammer looks pinched. Lengthening each collarbone (the upper
## arm's offset from its shoulder bone) moves the whole arm outward; only the
## hips carry animated position keys, so the new rest offset holds in motion.
const SHOULDER_WIDEN := 2.0
# Upper arms angled slightly away from the body in the idle (degrees).
const IDLE_ARM_ABDUCTION := 9.0

static func _widen_shoulders(skeleton: Skeleton3D, factor: float) -> void:
	for side in ["Left", "Right"]:
		var arm := skeleton.find_bone("mixamorig_%sArm" % side)
		if arm < 0:
			continue
		var rest := skeleton.get_bone_rest(arm)
		rest.origin *= factor
		skeleton.set_bone_rest(arm, rest)
		skeleton.set_bone_pose_position(arm, rest.origin)
