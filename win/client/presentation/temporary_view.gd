extends Node3D
class_name TemporaryView

signal monster_impact(point: Vector3, damage: int)
signal reload_beat(cue: String)

const ModelCatalogScript = preload("res://presentation/model_catalog.gd")
const MinecraftStyleModelsScript = preload("res://presentation/minecraft_style_models.gd")
const CharacterArt = preload("res://presentation/voxel_character_art.gd")
const WeaponArt = preload("res://presentation/voxel_weapon_art.gd")
const WeaponMountTransition = preload("res://presentation/weapon_mount_transition.gd")
const BuildBeam = preload("res://presentation/build_beam.gd")
## The engineer's construction tool during the special event (no damage).
const BUILD_TOOL := "activity_engineer_builder"
const CreatureArt = preload("res://presentation/voxel_creature_art.gd")
const GuardianPortalScene = preload("res://mold/activity/guardian_portal.glb")
const HumanLanderScene = preload("res://mold/activity/human_defender_lander.glb")

const MarketPlazaScript = preload("res://presentation/market_plaza.gd")
const ShopRailingScript = preload("res://presentation/shop_railing.gd")
const ArenaTerrainScript = preload("res://presentation/arena_terrain.gd")
const FlatWorldTerrainScript = preload("res://presentation/flat_world_terrain.gd")
## Baked flat-world relief is a mountainside, not a climbable 1.6 m wall.
const FLAT_RELIEF_HEIGHT := 12.0
const HitFeelScript = preload("res://presentation/hit_feel.gd")
const LocalCombatScript = preload("res://prediction/local_combat.gd")
const HealthBarsScript = preload("res://ui/health_bars.gd")
const ActivityGroundMarks = preload("res://presentation/activity_ground_marks.gd")
const SpawnPreview = preload("res://presentation/spawn_preview.gd")
const NeonNightSky = preload("res://presentation/neon_night_sky.gdshader")
const NeonMotesScript = preload("res://presentation/neon_motes.gd")
const FirstPersonBodyIKScript = preload("res://presentation/first_person_body_ik.gd")
const MagazineReload = preload("res://presentation/magazine_reload.gd")
## Skins whose reload pulls, drops and seats a real magazine (MagazineReload). Leader 03 only
## this round; the other leaders keep the tuck-only reload.
const MAGAZINE_RELOAD_SKINS := ["hero2"]
const HeadAimScript = preload("res://presentation/head_aim.gd")
## Skins whose head always looks along the aim (HeadAim). Leader 03 only this round.
const HEAD_AIM_SKINS := ["hero2"]
const FireballsScript = preload("res://presentation/voxel_fireballs.gd")

const PROJECTILE_VISUAL_LIMIT := 96
const FIRST_PERSON_DETAILED_GUN_LIFT := 0.045
# Per-gun first-person tuning for the detailed models in the hip pose. Pistols
# stay a little enlarged and raised to clear the hand; the gatling, now off the
# crosshair at the lower right, keeps a heavy-weapon presence.
const FIRST_PERSON_DETAILED_SCALE := {"pistol": 1.12, "activity_medic_heal_pistol": 1.12, "activity_heavy_gatling": 0.82}
const FIRST_PERSON_DETAILED_LIFT := {"pistol": 0.07, "activity_medic_heal_pistol": 0.07, "activity_heavy_gatling": 0.0}

var marker: Node3D
var _player_bounds: AABB

# Third-person, over-the-right-shoulder framing.  Keeping the camera close to
# the avatar makes building placement and character-scale obstacles readable.
const CAMERA_HEIGHT := 14.0
const CAMERA_NORTH := 16.0
const LOOK_SOUTH := 1.8
const CAMERA_LOOK_AHEAD := LOOK_SOUTH
const MOUSE_LOOK_RADIANS_PER_PIXEL := 0.00175
var _mouse_look_gain := MOUSE_LOOK_RADIANS_PER_PIXEL
const PLAYER_TURN_SPEED := 10.0
## Ground speeds the gait clips are paced against: the sprint mover (2.5 m/s base x
## main.gd RUN_SPEED_RATIO 1.3) plays the run clip at rate 1; the walk mover is 1.5 m/s.
const GAIT_RUN_SPEED := 2.5 * 1.3
const GAIT_WALK_SPEED := 1.5
## Ground speed (m/s) a skin's walk clip covers at playback rate 1, measured from the planted
## foot (tests/probe_leader03_gait.gd). Unlisted skins are paced as if it were GAIT_WALK_SPEED.
const WALK_CLIP_SPEED := {"hero2": 1.21}
const GAIT_RATE_MIN := 0.75
const GAIT_RATE_MAX := 1.25
const ACTOR_APPEAR_MS := 100

static func appear_scale(age_ms: int) -> float:
	if age_ms >= ACTOR_APPEAR_MS:
		return 1.0
	if age_ms <= 0:
		return 0.92
	return lerpf(0.92, 1.0, float(age_ms) / float(ACTOR_APPEAR_MS))

static func bomb_leave_presents_burst() -> bool:
	return false
const FIRST_PERSON_CAMERA_FORWARD := 0.16
## Extra forward eye offset when looking straight down (presentation only).
const FIRST_PERSON_LOOK_DOWN_LEAN := 0.16
const FULL_BODY_FIRST_PERSON := true
## First person holds weapons exactly as the third-person body does (SoldierGrip
## aim pose, the animated hand for the hammer, the same support hand), seen from
## the head. false restores the separate first-person rig (FirstPersonBodyIK on
## the camera-space socket) that is kept in the code for comparison.
const FIRST_PERSON_BODY_HOLD := true
## Per view, so checks of the separate first-person rig can pin it (set before
## entering first person: the trimmed first-person mesh is cached on first use).
var first_person_body_hold := FIRST_PERSON_BODY_HOLD
## Under the body hold the gun sits at chest height, below a head-height view:
## the first-person eye drops this far (m) so the held gun is in frame at a level
## aim. Per view so a capture can sweep it. 0.15: swept 0 / 0.15 / 0.25 / 0.35
## (records/leader03/phase4/first_person): from 0.25 the eye sits on the right
## forearm (Leader 03) or inside the chest (soldiers).
var first_person_eye_drop := 0.15
# Killing blow on a monster: knockback distance (m) and the hit-stop before it breaks apart (s).
const DEATH_KNOCKBACK := 0.42
const DEATH_HIT_STOP := 0.13
## Below this ground speed (m/s) a monster's motion is a crowd nudge, not a walk:
## it is eased in without extrapolating and never turns the body.
const MONSTER_NUDGE_SPEED := 0.35
## Shortest time a monster keeps its run or idle clip before switching.
const MONSTER_CLIP_HOLD_MS := 350
## A monster whose position has not changed for this long has stopped.
const MONSTER_STOPPED_MS := 160
## Flyers cruise this high above the ground (three times the original 0.9 m).
const FLYER_HOVER := 2.7
## The flyer's death clip is authored to land from the original 0.9 m cruise height.
const FLYER_CLIP_HOVER := 0.9
## New monster bodies built per activity update (about 4 ms each). Joining a
## crowded battle streams the crowd in over a few frames instead of one long stall.
const MONSTER_BUILDS_PER_UPDATE := 12
# Eye sits slightly ahead of and above the head bone origin (base of the skull).
const FULL_BODY_EYE_OFFSET := Vector3(0.0, 0.11, 0.13)
# The rig shoulder sits where a real right shoulder is relative to the eye, so
# the body's own arm can reach the weapon socket.
# Hip pose: the gun rides in the lower right with its muzzle converging on
# the crosshair. Close enough to the body that the short arms close on the
# pistol grip, low enough that the forearm stays below the lens.
const FULL_BODY_RIG_SHOULDER := Vector3(0.21, -0.30, 0.06)
const FULL_BODY_RIG_SHOULDER_TURN := Vector3(106.0, 3.0, -6.0)
# The block-arm rig's own turn, which the melee carry was tuned against.
const FULL_BODY_RIG_SHOULDER_MELEE_TURN := Vector3(110.0, 0.0, -12.0)
# Melee tools are carried higher so the hammer head stays in view at rest.
const FULL_BODY_RIG_SHOULDER_MELEE := Vector3(0.30, -0.33, -0.30)
# The shoulder view must show the avatar's silhouette without letting its
# backpack fill the lower half of a 16:9 frame.
const FOLLOW_CAMERA_OFFSET := Vector3(0.79, 0.31, 3.15)
const FOLLOW_CAMERA_MARGIN := 0.14
const FOLLOW_AVATAR_MIN_DISTANCE := 0.72
## Closest the shoulder camera may sit to the eye. Closer than this the lens
## is inside the head and the frame goes blank against a wall.
const FOLLOW_MIN_DISTANCE := 1.25
## How long a freed camera takes to return to the shoulder offset.
## The curve is cubic ease-out: fast at first, then slow.
const FOLLOW_RECOVER_SEC := 0.5
const FOLLOW_AVATAR_LAYER := 20
const DEPLOYMENT_PITCH := -0.12
const DEPLOYMENT_NEAR_PITCH := -0.24
const DEPLOYMENT_CLEARANCE_SCORE := 13.0
const DEPLOYMENT_YAW_STEPS := [0.0, -45.0, 45.0, -90.0, 90.0, -135.0, 135.0, 180.0]
const DEPLOYMENT_FRAME_RAYS: Array[Vector2] = [
	Vector2.ZERO, Vector2(-0.40, -0.05), Vector2(0.40, -0.05),
	Vector2(-0.25, 0.28), Vector2(0.0, 0.35), Vector2(0.25, 0.28),
]
const HAMMER_IDLE_OFFSET := Vector3(0.13, -0.24, -0.09)
## Handle width over the imported model's (2026-12-06: doubled from 0.45 on request).
const HAMMER_HANDLE_THICKNESS := 0.9
## Leader 03 third-person hammer: additive socket-local tune from the animation
## studio (extra pos + socket offset combined; extra rot on top of face_turn).
## Defaults are rewritten by Animation Studio "Apply to game"; runtime uses the
## static vars so a live Apply takes effect without restarting Godot.
const HAMMER_THIRD_PERSON_EXTRA_POS := Vector3(0.035, 0.025, 0.010)
const HAMMER_THIRD_PERSON_EXTRA_ROT_DEG := Vector3(-51.0, 15.0, -9.0)
static var hammer_third_person_extra_pos: Vector3 = HAMMER_THIRD_PERSON_EXTRA_POS
static var hammer_third_person_extra_rot_deg: Vector3 = HAMMER_THIRD_PERSON_EXTRA_ROT_DEG
const RECOIL_DETAIL_LIFE := 0.125
const ROLE_KEYS: Array[String] = ["player_role_blue", "player_role_red", "player_role_yellow"]
const SoldierPose = preload("res://presentation/soldier_weapon_pose.gd")
const LegacyLegPose = preload("res://presentation/legacy_leg_pose.gd")
var _soldier_pose: SoldierPose
var _legacy_leg_pose: LegacyLegPose
var _local_role := 0
var _camera_height := CAMERA_HEIGHT
var _camera_pitch := -30.0
var _camera_side := 0.0
var _camera_back := CAMERA_NORTH
var _focus_distance := 20.554
var _render_camera: Camera3D
var _reticle_frame := -1
var _reticle_screen_point := Vector2.INF
var _hit_feel: Node
var first_person := false
# This flag only changes rendering. The look camera still supplies game rays.
var third_person_view := false
# Top-down is a third official perspective layered on the shoulder pipeline:
# body, weapon mount and the eye-level aim ray are the third-person ones, only
# the render camera sits straight above at exactly -90 degrees. Aim comes from
# a virtual cursor driven by captured mouse motion, so every input gate that
# expects a captured pointer keeps working unchanged.
var top_down_view := false
var _top_down_cursor := Vector2(-1, -1)
var _top_down_target := Vector3.INF
var _top_down_marker: Node3D
var _environment: Environment
const TOP_DOWN_HEIGHT := 24.0
const TOP_DOWN_FOV := 40.0
## Top-down leans back from straight down by this much (degrees), so models, buildings and
## terrain show a little of their sides. The camera keeps TOP_DOWN_HEIGHT above the focus and
## sits south of it (world -Z, toward screen-down) so the focus stays centred; screen-up stays
## world +Z, so WASD keep their screen directions. A var so captures can sweep it.
var top_down_tilt_deg := 22.0
## Typical crown height (m) of tall cover, for the fade test along the tilted line of sight.
const TOP_DOWN_COVER_HEIGHT := 3.0
# The view leans toward the cursor so more of the aimed-at side is on screen.
const TOP_DOWN_LOOK_AHEAD := 0.3
const TOP_DOWN_LOOK_AHEAD_MAX := 4.5
var _top_down_lead := Vector3.ZERO
## RTS mode (Guardian, top-down only): the OS cursor is free, the camera has its own
## focus that pans independently of the body, and picking uses the real cursor.
var rts_mode := false
var _rts_focus := Vector3.INF
const TOP_DOWN_AIM_HEIGHT := 0.95
const TOP_DOWN_FOG_DENSITY := 0.004
const WORLD_FOG_DENSITY := 0.021
var mounted_id := -1
var _mounted_kind := ""
var _ciws_hinge: Node3D
var _ciws_muzzles: Array[Marker3D] = []
var _ciws_body: Node3D
var mounted_eye := Vector3.ZERO
var mounted_center_yaw := 0.0
var mounted_look := Vector2.ZERO
var free_look := false
var _orbit_angles := Vector2.ZERO
var first_person_yaw := 0.0
var first_person_pitch := -0.15
var _first_person_anchor := Vector3.ZERO

func _head_bone(skeleton: Skeleton3D) -> int:
	if skeleton == null:
		return -1
	for bone in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(bone).to_lower().replace(":", "_")
		if bone_name == "head" or bone_name.ends_with("_head"):
			return bone
	return -1

func _update_local_head() -> void:
	var hide_head := first_person and not third_person_view
	if marker.get_meta("local_head_hidden", not hide_head) == hide_head:
		return
	marker.set_meta("local_head_hidden", hide_head)
	MinecraftStyleModelsScript.set_local_head_visible(marker, not hide_head)
	var skeleton := _find_skeleton(marker)
	if skeleton == null:
		return
	var head := _head_bone(skeleton)
	if head < 0:
		return
	# Remove head geometry from this instance, rather than shrinking a bone
	# whose transform may be overwritten by the animation system.
	for node in marker.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.has_meta("shadow_proxy"):
			continue
		if not mesh_node.has_meta("full_body_mesh"):
			mesh_node.set_meta("full_body_mesh", mesh_node.mesh)
			mesh_node.set_meta("headless_mesh", _headless_mesh(mesh_node, skeleton, head))
		mesh_node.mesh = mesh_node.get_meta("headless_mesh" if hide_head else "full_body_mesh")
		_sync_shadow_proxy(mesh_node, hide_head)

## The trimmed first-person body would cast a headless, armless shadow. A
## shadow-only twin of the full mesh, on the same skeleton, keeps the player's
## own shadow complete while the camera sees only the trimmed body.
func _sync_shadow_proxy(mesh_node: MeshInstance3D, trimmed: bool) -> void:
	var proxy: MeshInstance3D = mesh_node.get_meta("shadow_proxy_node") if mesh_node.has_meta("shadow_proxy_node") else null
	if trimmed and proxy == null and mesh_node.skin != null:
		proxy = MeshInstance3D.new()
		proxy.name = mesh_node.name + "ShadowProxy"
		proxy.set_meta("shadow_proxy", true)
		proxy.mesh = mesh_node.get_meta("full_body_mesh")
		proxy.skin = mesh_node.skin
		proxy.transform = mesh_node.transform
		proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		mesh_node.get_parent().add_child(proxy)
		proxy.skeleton = proxy.get_path_to(mesh_node.get_node(mesh_node.skeleton))
		mesh_node.set_meta("shadow_proxy_node", proxy)
	if proxy != null and is_instance_valid(proxy):
		proxy.visible = trimmed
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if trimmed and proxy != null else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _headless_mesh(node: MeshInstance3D, skeleton: Skeleton3D, head: int) -> Mesh:
	var source := node.mesh
	if source == null or node.skin == null:
		return source
	var head_binds := {}
	# Upper arms and shoulders sit a few centimetres from the first-person eye
	# (and a raised pistol arm passes right in front of it); their sleeves would
	# fill the frame half-clipped. Only the forearms and hands that hold the
	# weapon stay in the local view. The shadow twin and other players keep them.
	var sleeve_binds := {}
	for bind in node.skin.get_bind_count():
		var bone := node.skin.get_bind_bone(bind)
		var bone_name := node.skin.get_bind_name(bind)
		if not bone_name.is_empty():
			bone = skeleton.find_bone(bone_name)
		if bone >= 0:
			var named := skeleton.get_bone_name(bone)
			for side in ["Left", "Right"]:
				if named.ends_with(side + "Shoulder") or named.ends_with(side + "Arm"):
					sleeve_binds[bind] = true
		var ancestor := bone
		while ancestor >= 0:
			if ancestor == head:
				head_binds[bind] = true
				break
			ancestor = skeleton.get_bone_parent(ancestor)
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if bones.is_empty() or vertices.is_empty():
			return source
		var influences := bones.size() / vertices.size()
		var hidden := {}
		for vertex in vertices.size():
			var weight := 0.0
			var sleeve := 0.0
			for slot in int(influences):
				var index := vertex * int(influences) + slot
				if head_binds.has(bones[index]):
					weight += weights[index]
				if sleeve_binds.has(bones[index]):
					sleeve += weights[index]
			if weight > 0.05 or sleeve > 0.5:
				hidden[vertex] = true
		if indices.is_empty():
			for vertex in vertices.size():
				indices.append(vertex)
		var kept := PackedInt32Array()
		for triangle in range(0, indices.size() - 2, 3):
			if hidden.has(indices[triangle]) or hidden.has(indices[triangle + 1]) or hidden.has(indices[triangle + 2]):
				continue
			kept.append_array(indices.slice(triangle, triangle + 3))
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(result.get_surface_count() - 1, source.surface_get_material(surface))
	return result

## First person renders the real character (head geometry stripped) with the
## camera at its head bone and the weapon in its own hand. The old block arm
## view model is kept only as a fallback when a skin has no usable skeleton.
func _viewmodel_active() -> bool:
	return first_person and not third_person_view and not (first_person_body_hold and _full_body_first_person())

## The weapon rides the character's body the third-person way (shoulder and
## top-down views, and first person under FIRST_PERSON_BODY_HOLD).
func _body_holds() -> bool:
	return third_person_view or (first_person and first_person_body_hold and _full_body_first_person())

func _full_body_first_person() -> bool:
	return FULL_BODY_FIRST_PERSON and marker != null and _find_skeleton(marker) != null and _head_bone(_find_skeleton(marker)) >= 0

## Whether the local character's body is drawn in the current view (always,
## except first person on a body without a usable head bone).
func local_body_shown() -> bool:
	return not first_person or third_person_view or _full_body_first_person()

var _eye_height_smoothed := -1.0
var _eye_height_frame := -1
var _eye_offset_smoothed := Vector2.ZERO
## The eye's follow of the rendered head (x, z: sideways offset; y: height). Movement must
## not shake the view, only hits do (tests/check_camera_steady.gd), so the follow is lazy: the
## camera holds still while the head stays within EYE_FOLLOW_SLACK of it on every axis (the
## gait's bob and sway, up to ~5 cm each way on Leader 03's slow two-second walk) and is only
## pulled by what goes beyond that (a lean, crouch or landing), then eased over EYE_FOLLOW_TAU.
var _eye_follow_slack := Vector3.INF
var _eye_follow_stage := Vector3.INF
var _eye_follow := Vector3.INF
const EYE_FOLLOW_SLACK := 0.05
const EYE_FOLLOW_TAU := 0.2
## Furthest the first-person eye follows the rendered head sideways (m).
const FIRST_PERSON_HEAD_DRIFT := 0.14
## Under the body hold the eye is lowered into the shoulders, so it must stay with
## the head: a leaning run (roles 3 and 5 lead by 0.33 m) would otherwise leave
## the eye inside the upper back.
const FIRST_PERSON_BODY_HOLD_DRIFT := 0.4
## Melee hits shake the view this much of a gun hit of the same damage.
const MELEE_HIT_SHAKE := 0.35
## Cross-fade into an action clip, and from it back to the stride (s).
const ACTION_BLEND_IN := 0.12
const ACTION_BLEND_OUT := 0.2

## World-space eye point on the rendered head, or INF when there is no body.
func _full_body_eye(look_forward: Vector2) -> Vector3:
	if not _full_body_first_person() or not marker.visible:
		return Vector3.INF
	var skeleton := _find_skeleton(marker)
	var head := (skeleton.global_transform * skeleton.get_bone_global_pose(_head_bone(skeleton))).origin
	var forward := Vector3(look_forward.x, 0.0, look_forward.y)
	var drop := first_person_eye_drop if first_person_body_hold else 0.0
	return head + Vector3.UP * (FULL_BODY_EYE_OFFSET.y - drop) + forward * FULL_BODY_EYE_OFFSET.z

func set_first_person(enabled: bool, shoulder := false, top_down := false) -> void:
	if first_person == enabled:
		return
	_sway_primed = false
	set_free_look(false)
	first_person = enabled
	third_person_view = enabled and (shoulder or top_down)
	_set_top_down_state(enabled and top_down)
	_camera_focus_enabled = false
	_first_person_anchor = marker.position
	marker.visible = not enabled or third_person_view or _full_body_first_person()
	_refresh_weapon_mount()
	_update_local_head()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE
	_aim(marker.position)

func toggle_follow_view() -> void:
	if not first_person:
		return
	if mounted_id >= 0:
		return
	set_free_look(false)
	# F5 keeps its established first <-> shoulder toggle. From top-down it
	# drops to first person, the same as from the shoulder view.
	third_person_view = not third_person_view
	_set_top_down_state(false)
	_apply_view_mode()

## F6: the top-down perspective. Leaving it returns to the view it came from.
func toggle_top_down() -> void:
	if not first_person or mounted_id >= 0:
		return
	set_free_look(false)
	if top_down_view:
		third_person_view = _shoulder_before_top_down
		_set_top_down_state(false)
	else:
		_shoulder_before_top_down = third_person_view
		third_person_view = true
		_set_top_down_state(true)
	_apply_view_mode()

var _shoulder_before_top_down := true

func _apply_view_mode() -> void:
	marker.visible = third_person_view or _full_body_first_person()
	marker.rotation.y = first_person_yaw
	_refresh_weapon_mount()
	_update_local_head()
	_aim(_first_person_anchor)

func _refresh_weapon_mount() -> void:
	# First- and third-person use different visual hand mounts. Recreate the
	# prop on a view change so it cannot remain attached to the previous mount.
	_finish_weapon_swap()
	_reset_weapon_action()
	if _held_weapon != null and is_instance_valid(_held_weapon):
		_held_weapon.hide()
		_held_weapon.queue_free()
	_held_weapon = null
	_weapon_flash = null
	_weapon_pivot = null
	if _first_person_arm != null:
		_first_person_arm.hide()
	set_local_weapon(_local_weapon_id)

func mount_view(row: Dictionary, saved_aim: Array = []) -> void:
	set_free_look(false)
	_finish_weapon_swap()
	mounted_id = int(row.id)
	marker.hide()
	_mounted_kind = row.kind
	var span := 2.0 if row.kind in ["closeDefenseGun", "armorPiercingCannon"] else 1.0
	var height := activity_structure_height("structure-%d" % mounted_id)
	mounted_eye = Vector3(float(row.x) + span / 2, float(row.z) + height + 0.12, float(row.y) + span / 2)
	mounted_center_yaw = wrapf(_structure_heading(row) + (-PI/2 if row.kind == "closeDefenseGun" else PI), -PI, PI)
	if row.kind == "closeDefenseGun":
		_ciws_body = _activity_objects.get("structure-%d" % mounted_id)
		if is_instance_valid(_ciws_body):
			_ciws_hinge = _ciws_body.get_meta("barrel_hinge") if _ciws_body.has_meta("barrel_hinge") else null
			if _ciws_hinge:
				for side in ["Left", "Right"]:
					_ciws_muzzles.append(_ciws_hinge.get_node(side))
	mounted_look = Vector2.ZERO
	if saved_aim.size() == 2:
		mounted_look = Vector2(float(saved_aim[0]), float(saved_aim[1])) * PI / 18000.0
	look_mounted(Vector2.ZERO)

func release_mount_view() -> void:
	_ciws_body = null
	_ciws_hinge = null
	_ciws_muzzles.clear()
	mounted_id = -1
	marker.visible = third_person_view or not first_person or _full_body_first_person()
	_mounted_kind = ""
	_aim(_first_person_anchor)

func set_mouse_sensitivity(multiplier: float) -> void:
	_mouse_look_gain = MOUSE_LOOK_RADIANS_PER_PIXEL * clampf(multiplier, 0.25, 3.0)

func look_mounted(relative: Vector2) -> void:
	mounted_look -= relative * _mouse_look_gain
	if _mounted_kind == "closeDefenseGun":
		mounted_look.x = wrapf(mounted_look.x, -PI, PI)
		mounted_look.y = clampf(mounted_look.y, 0.0, PI / 2)
	else:
		mounted_look.x = clampf(mounted_look.x, -PI / 3, PI / 3)
		var pitch_limit := deg_to_rad(15.0) if _mounted_kind in ["machineGun", "armorPiercingCannon"] else PI / 4
		mounted_look.y = clampf(mounted_look.y, -pitch_limit, pitch_limit)
	_aim(_first_person_anchor)

func turret_cover_distance(row: Dictionary, reach: float) -> float:
	var direction := -_render_camera.global_basis.z
	var endpoint := mounted_eye + direction * reach
	var span := 2 if row.kind in ["closeDefenseGun", "armorPiercingCannon"] else 1
	var own := Rect2i(int(row.x), int(row.y), span, span)
	var best := reach
	for x in range(floori(minf(mounted_eye.x, endpoint.x)), floori(maxf(mounted_eye.x, endpoint.x)) + 1):
		for z in range(floori(minf(mounted_eye.z, endpoint.z)), floori(maxf(mounted_eye.z, endpoint.z)) + 1):
			var tile := Vector2i(x,z)
			var height := obstacle_top(tile)
			if own.has_point(tile) or height <= 0:
				continue
			var rect := obstacle_footprint(tile)
			var box := obstacle_box(rect, height)
			var hit: Variant = box.intersects_segment(mounted_eye, endpoint)
			if hit != null:
				best = minf(best, mounted_eye.distance_to(hit))
	if endpoint.y < 0:
		best = minf(best, -mounted_eye.y / direction.y)
	return best

func mounted_shot_effect(ammo: int) -> void:
	_hit_feel.kick_weapon(6.0 if _mounted_kind in ["armorPiercingCannon", "antiAirGun"] else 3.8)
	var tracer := WeaponArt.tracer("turret")
	add_child(tracer)
	var direction := -_render_camera.global_basis.z
	tracer.global_basis = _render_camera.global_basis
	tracer.global_position = mounted_eye + direction * 0.5 - _render_camera.global_basis.y * 0.12
	if not _ciws_muzzles.is_empty():
		var muzzle := _ciws_muzzles[(ammo + 1) % 2]
		tracer.global_position = muzzle.global_position
		var flash := _make_muzzle_flash()
		muzzle.add_child(flash)
		flash.position = Vector3.ZERO
		flash.rotation.x = -PI / 2
		flash.scale = Vector3(0.35, 1.3, 0.35)
		WeaponArt.dress_flash(flash)
		flash.show()
		var fade := flash.create_tween()
		fade.tween_interval(0.055)
		fade.tween_callback(flash.queue_free)
	var tween := create_tween()
	tween.tween_property(tracer, "global_position", tracer.global_position + direction * 7.0, 0.09)
	tween.tween_callback(tracer.queue_free)

func set_free_look(held: bool) -> void:
	var enabled := held and first_person and third_person_view and not top_down_view and mounted_id < 0
	if enabled == free_look:
		return
	free_look = enabled
	_orbit_angles = Vector2.ZERO
	_sync_render_camera()

func look_first_person(relative: Vector2) -> void:
	if free_look:
		_orbit_angles.x = wrapf(_orbit_angles.x - relative.x * _mouse_look_gain, -PI, PI)
		_orbit_angles.y = clampf(first_person_pitch + _orbit_angles.y - relative.y * _mouse_look_gain, -1.45, 1.45) - first_person_pitch
		_sync_render_camera()
		return
	if _top_down_active() and rts_mode:
		return
	if _top_down_active():
		var bounds := get_viewport().get_visible_rect().size
		if _top_down_cursor.x < 0:
			_top_down_cursor = bounds * Vector2(0.5, 0.36)
		var gain := _mouse_look_gain / MOUSE_LOOK_RADIANS_PER_PIXEL
		_top_down_cursor = (_top_down_cursor + relative * gain).clamp(Vector2(8, 8), bounds - Vector2(8, 8))
		_update_top_down_aim()
		return
	first_person_yaw -= relative.x * _mouse_look_gain
	first_person_pitch = clampf(first_person_pitch - relative.y * _mouse_look_gain, -1.45, 1.45)
	# Minecraft-style first person: yaw turns the complete player body, even
	# while idle. Pitch remains camera-only so looking up/down does not bend it.
	if marker != null:
		marker.set_meta("player_target_yaw", first_person_yaw)
		marker.rotation.y = first_person_yaw
	_aim(marker.position)

func frame_deployment(ground: Vector3, showcase_direction: Vector2) -> void:
	var yaw := first_person_yaw
	var pitch := DEPLOYMENT_PITCH
	if not showcase_direction.is_zero_approx():
		yaw = atan2(showcase_direction.x, showcase_direction.y)
		if not third_person_view:
			pitch = minf(1.45, atan2(2.1, showcase_direction.length()))
	var cover := _visual_cover()
	var best_yaw := yaw
	var best_pitch := pitch
	var preferred_score := _deployment_clearance(ground, yaw, pitch, cover)
	var best_score := preferred_score
	if preferred_score < DEPLOYMENT_CLEARANCE_SCORE:
		for step: float in DEPLOYMENT_YAW_STEPS:
			var angle := wrapf(yaw + deg_to_rad(step), -PI, PI)
			for angle_pitch: float in [DEPLOYMENT_PITCH, DEPLOYMENT_NEAR_PITCH]:
				var angle_cost := absf(step) / 220.0 + absf(angle_pitch - pitch) * 2.0
				var score := _deployment_clearance(ground, angle, angle_pitch, cover) - angle_cost
				if score > best_score + 0.25:
					best_yaw = angle
					best_pitch = angle_pitch
					best_score = score
	first_person_yaw = best_yaw
	first_person_pitch = best_pitch
	marker.set_meta("player_target_yaw", best_yaw)
	marker.rotation.y = best_yaw
	place(ground)

func _deployment_clearance(ground: Vector3, yaw: float, pitch: float, cover: Dictionary) -> float:
	var basis := Basis(Vector3.UP, PI + yaw) * Basis(Vector3.RIGHT, pitch)
	var direction := -basis.z
	var eye := ground + Vector3.UP * (player_height() * 0.9)
	eye += Vector3(direction.x, 0.0, direction.z).normalized() * FIRST_PERSON_CAMERA_FORWARD
	var camera_transform := Transform3D(basis, eye)
	var fraction := _follow_camera_fraction(camera_transform, FOLLOW_CAMERA_OFFSET) if third_person_view else 1.0
	var offset := FOLLOW_CAMERA_OFFSET * fraction
	var lens := camera_transform * offset if third_person_view else eye
	var lens_basis := basis * Basis.looking_at(Vector3(0, 0, -8) - offset) if third_person_view else basis
	var ship_visible := is_instance_valid(_activity_objects.get("ship"))
	var score := fraction * 2.0
	var five_meters := eye + Vector3(direction.x, 0.0, direction.z) * 5.0
	if Rect2(Vector2.ZERO, Vector2(_map_width, _map_height)).has_point(Vector2(five_meters.x, five_meters.z)):
		score += 1.0
	if _deployment_ray_clear(eye, eye + direction * 5.0, cover, ship_visible):
		score += 4.0
	for sample in DEPLOYMENT_FRAME_RAYS:
		var ray := -lens_basis.z + lens_basis.x * sample.x + lens_basis.y * sample.y
		var target := lens + ray * 10.0
		if _deployment_ray_clear(lens, target, cover, ship_visible):
			score += 1.0
	return score

func _deployment_ray_clear(from: Vector3, to: Vector3, cover: Dictionary, ship_visible: bool) -> bool:
	if _bar_tile_cover(from, to, cover):
		return false
	return not ship_visible or _lander_camera_box.intersects_segment(from, to) == null or not _lander_clips_camera(from, to)

func build() -> void:
	name = "TEMPORARY_VIEW"
	# AnimationPlayer advances at priority 0; resolve the head after animation.
	process_priority = 1000
	_models = ModelCatalogScript.new()
	_models.load_index()
	var world := WorldEnvironment.new()
	var env := Environment.new()
	# Keep the arena deliberately darker than its emissive paint.  The previous
	# mid-blue horizon and high ambient value flattened the voxel silhouettes
	# into the terrain, especially in GL Compatibility builds.  The neon sky
	# keeps those zenith/horizon colours and adds stars, a moon and city haze.
	var sky_gradient := ShaderMaterial.new()
	sky_gradient.shader = NeonNightSky
	sky_gradient.set_shader_parameter(&"top_color", Color("#020617"))
	sky_gradient.set_shader_parameter(&"horizon_color", Color("#172d5c"))
	sky_gradient.set_shader_parameter(&"ground_color", Color("#040817"))
	var sky := Sky.new()
	sky.sky_material = sky_gradient
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8ba9ee")
	env.ambient_light_energy = 0.38
	env.fog_enabled = true
	env.fog_light_color = Color("#16294f")
	env.fog_density = WORLD_FOG_DENSITY
	env.fog_sky_affect = 0.38
	_environment = env
	env.glow_enabled = true
	env.glow_intensity = 0.62
	env.glow_bloom = 0.14
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.88
	world.environment = env
	add_child(world)
	_activity_ground = ActivityGroundMarks.new()
	_activity_ground.name = "ActivityGroundMarks"
	add_child(_activity_ground)
	_spawn_preview = SpawnPreview.new()
	_spawn_preview.name = "SpawnPreview"
	add_child(_spawn_preview)
	_neon_motes = NeonMotesScript.new()
	add_child(_neon_motes)
	_fireballs = FireballsScript.new()
	add_child(_fireballs)

	var sun := DirectionalLight3D.new()
	sun.name = "TEMPORARY_LIGHT"
	sun.rotation_degrees = Vector3(-45, -32, 0)
	sun.light_color = Color("#ffddbd")
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 32.0
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.name = "CoolArenaRim"
	rim.rotation_degrees = Vector3(-22, 149, 0)
	rim.light_color = Color("#6dbaff")
	rim.light_energy = 0.74
	add_child(rim)
	_tune_for_renderer(env, sun, rim)

	marker = _player_model(0)
	marker.name = "TEMPORARY_MARKER"
	marker.set_meta("role_index", 0)
	_player_bounds = _models.model_bounds(marker)
	marker.position = Vector3(11.5, -_player_bounds.position.y, 5.5)
	add_child(marker)
	_set_player_animation(marker, false)

	var camera := Camera3D.new()
	camera.name = "TEMPORARY_CAMERA"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 65.0
	camera.current = false
	add_child(camera)
	_hit_feel = HitFeelScript.new()
	_hit_feel.name = "HIT_FEEL"
	add_child(_hit_feel)
	_aim(marker.position)

var _others := {}
var _drops := {}
var _cells := {}
var _obstacle_heights := {}
var obstacle_footprints := {}
var _shop_wall_heights := {}
var _terrain_tiles: Variant = ""
var _bombs := {}
var _shots := {}
var _shot_tracks := {}
var _shot_pool: Array[Node3D] = []
var _tracks := {}
var _actor_points := {}
var _terrain: ArenaTerrainScript
var _flat_terrain: Node3D
var _models: ModelCatalog
var _shops_shown := {}
var _merchants := {}
var _map_width := 16
var _map_height := 16
var _activity_objects := {}
var _activity_ground: ActivityGroundMarks
var _spawn_preview: SpawnPreview
var _neon_motes: NeonMotesScript
var _fireballs: Node3D
var _seen_fire_ids := {}
var _fire_ids_primed := false
var _lander_camera_box := AABB()
var _lander_camera_parts: Array[AABB] = []
var _activity_obstacle_heights := {}
var _activity_obstacle_footprints := {}
var _selected_monsters := {}
var _debris: Array[Dictionary] = []
var _bar_viewer_id := ""
var _bar_viewer_hp := 0
var _bar_actors := {}
var _bar_activity: Dictionary = {}
var _bar_layout: Array[Dictionary] = []
var _bar_layout_frame := -1
var _combat_cover_grid := {}
var _combat_cover_frame := -1
var _bar_suppressed := false

const BAR_SELF := Color(0.55, 1.0, 0.38)
const BAR_OWN := Color(0.18, 0.72, 0.28)
const BAR_BLUE := Color(0.25, 0.52, 1.0)
const BAR_BLUE_BRIGHT := Color(0.55, 0.84, 1.0)
const BAR_AMBER := Color(1.0, 0.58, 0.12)
const BAR_AMBER_BRIGHT := Color(1.0, 0.80, 0.28)
const BAR_ENEMY := Color(0.95, 0.16, 0.14)
const BAR_SHIP := Color(1.0, 0.86, 0.16)
var _build_preview: Node3D
var _preview_material: ShaderMaterial
var _camera_focus_enabled := false
var _monster_slide := {}
var _weapon_pivot: Node3D
var _held_weapon: Node3D
var _weapon_swap: WeaponMountTransition
var _weapon_muzzle: Marker3D
var _weapon_flash: MeshInstance3D
var _weapon_flash_time := 0.0
var _weapon_recoil_detail: Node3D
var _weapon_recoil_time := 0.0
var _weapon_action: Tween
var _weapon_action_joint: Node3D
var _weapon_rest_rotation := Vector3.ZERO
var _weapon_rest_position := Vector3.ZERO
var _hammer_support: Node3D
var _hammer_sleeve: MeshInstance3D
var _melee_probes := PackedVector3Array()
var _local_weapon_id := ""
var _first_person_arm: Node3D
var _viewmodel_moving := false
## The head's gait motion (world, from the fixed eye) and the hands' lagged
## copy of it; see _viewmodel_sway().
var _eye_bob := Vector3.ZERO
var _held_bob := Vector3.ZERO
var _follow_shown := Vector3.INF
var _follow_recover_from := Vector3.ZERO
var _follow_recovering := false
var _follow_recover_age := 0.0
var _follow_ease_frame := -1
var _hammer_idle_weight := 1.0

func _process(delta: float) -> void:
	if is_instance_valid(_weapon_swap) and not _weapon_swap.advance(delta):
		_finish_weapon_swap()
	_update_build_beam()
	if is_instance_valid(_soldier_pose):
		_soldier_pose.pitch = first_person_pitch
		_soldier_pose.aim_target = _sight_target() if _soldier_pose.active and is_instance_valid(_weapon_muzzle) else Vector3.INF
	if is_instance_valid(_head_aim):
		_head_aim.pitch = first_person_pitch
	if _hit_feel != null:
		_hit_feel.advance(delta, false)
	if _weapon_flash_time > 0.0:
		_weapon_flash_time = maxf(0.0, _weapon_flash_time - delta)
		if _weapon_flash_time == 0.0 and is_instance_valid(_weapon_flash):
			_weapon_flash.hide()
	if _weapon_recoil_time > 0.0 and is_instance_valid(_weapon_recoil_detail):
		_weapon_recoil_time = maxf(0.0, _weapon_recoil_time - delta)
		_update_recoil_detail()
	_smooth_player_turn(marker, delta)
	if _first_person_arm != null:
		_first_person_arm.visible = _viewmodel_active() and mounted_id < 0 and not is_instance_valid(_weapon_swap) and not _local_weapon_id.is_empty()
		if _weapon_action == null or not _weapon_action.is_running():
			_hammer_idle_weight = move_toward(_hammer_idle_weight, 1.0, delta * 9.0)
		_position_viewmodel()
	if is_instance_valid(_hammer_support):
		_update_hammer_support()
	for actor in _others.values():
		_smooth_player_turn(actor as Node3D, delta)
	_advance_monster_slides(delta)
	_advance_debris(delta)
	_update_local_head()
	if _top_down_active() and not rts_mode:
		# The cursor stays put on screen while the player moves, so the world
		# point under it (and the facing toward it) changes every frame.
		_update_top_down_aim()
	_update_top_down_rings()
	if first_person:
		_aim(_first_person_anchor)
		if _weapon_flash_time > 0 and is_instance_valid(_weapon_flash):
			_align_local_flash()
	else:
		_sync_render_camera()
	if _hit_feel != null:
		_hit_feel.advance_projected_numbers(delta)
	var focus := marker.position
	if _neon_motes != null:
		_neon_motes.follow(marker.position)
	if _camera_focus_enabled and not first_person and is_instance_valid(_render_camera):
		focus = _render_camera.global_position - _render_camera.global_basis.z * _focus_distance
	var local_actor: Dictionary = _bar_actors.get(_bar_viewer_id, {})
	var in_field := first_person and _bar_viewer_hp > 0 and not _bar_viewer_id.is_empty() and str(local_actor.get("shopId", "")) == ""
	_activity_ground.update_focus(Vector2(focus.x, focus.z), in_field, in_field and not _bar_is_guardian(_bar_viewer_id))
	if _flat_terrain != null:
		_flat_terrain.update_focus(focus)

func show_map(width: int, height: int, tiles) -> void:
	_bar_layout_frame = -1
	hide_spawn_preview()
	_map_width = width
	_map_height = height
	_terrain_tiles = tiles
	if _terrain != null:
		remove_child(_terrain)
		_terrain.queue_free()
		_terrain = null
	if _flat_terrain != null:
		remove_child(_flat_terrain)
		_flat_terrain.queue_free()
		_flat_terrain = null
	if tiles is BakedWorldTiles:
		_flat_terrain = FlatWorldTerrainScript.new()
		_flat_terrain.name = "FlatWorldTerrain"
		add_child(_flat_terrain)
		_flat_terrain.setup(tiles)
		return
	_terrain = ArenaTerrainScript.new()
	_terrain.name = "ArenaTerrain"
	_terrain.build(width, height, tiles)
	add_child(_terrain)


func ground_point(screen: Vector2) -> Vector3:
	var camera := get_node("TEMPORARY_CAMERA") as Camera3D
	if _top_down_active() and rts_mode and is_instance_valid(_render_camera):
		return rts_ground_point(screen)
	if _top_down_active() and is_instance_valid(_render_camera):
		var cursor := reticle_position(get_viewport().get_visible_rect().size * 0.5)
		return _ground_hit(_render_camera.project_ray_origin(cursor), _render_camera.project_ray_normal(cursor))
	if first_person:
		screen = get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	if first_person:
		# Sample the crosshair ray against the same terrain heights used for movement.
		# Never intersect ground behind the player when looking at the horizon.
		for step in range(1, 161):
			var point := origin + direction * (float(step) * 0.05)
			var tile := Vector2i(floori(point.x), floori(point.z))
			if point.y <= ClientConfig.ground_at(point.x, point.z) + obstacle_top(tile):
				return point
		return origin + direction * 8.0
	if absf(direction.y) < 0.0001:
		return origin
	var travel := ClientConfig.ray_ground(origin, direction)
	return origin + direction * (travel if travel >= 0.0 else -origin.y / direction.y)

## Where a camera ray meets the walkable ground; the y = 0 plane (or `from`
## for a ray that never descends) when the ground is not met.
func _ground_hit(from: Vector3, along: Vector3) -> Vector3:
	var travel := ClientConfig.ray_ground(from, along)
	if travel >= 0.0:
		return from + along * travel
	return from + along * (-from.y / along.y) if along.y < -0.0001 else from

func tile_at(screen: Vector2) -> Vector2i:
	var point := ground_point(screen)
	return Vector2i(int(floor(point.x)), int(floor(point.z)))

func spawn_tile_at(screen: Vector2) -> Vector2i:
	var invalid := Vector2i(-1, -1)
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	if camera == null or not viewport.get_visible_rect().has_point(screen):
		return invalid
	var origin := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
	if ray.y >= -0.0001 or origin.y <= 0.0:
		return invalid
	var ground_distance := -origin.y / ray.y
	var ground := origin + ray * ground_distance
	var floor_tile := Vector2i(floori(ground.x), floori(ground.z))
	var bounds := Rect2i(Vector2i.ZERO, Vector2i(_map_width, _map_height))
	if ground_distance > camera.far or not bounds.has_point(floor_tile):
		return invalid
	var tile := Vector2i(floori(origin.x), floori(origin.z))
	var step := Vector2i(int(signf(ray.x)), int(signf(ray.z)))
	var dx := absf(1.0 / ray.x) if absf(ray.x) > 0.000001 else INF
	var dz := absf(1.0 / ray.z) if absf(ray.z) > 0.000001 else INF
	var next_x := absf((tile.x + int(step.x > 0) - origin.x) / ray.x) if is_finite(dx) else INF
	var next_z := absf((tile.y + int(step.y > 0) - origin.z) / ray.z) if is_finite(dz) else INF
	# Pick the nearest visible gameplay surface along the pointer ray. The wall
	# or resource owns its tile even where the ground ray lands behind it.
	while true:
		var height := _spawn_obstacle_height(tile)
		if height > 0.0:
			var rect := obstacle_footprints.get(tile, Rect2(Vector2(tile), Vector2.ONE)) as Rect2
			var box := AABB(Vector3(rect.position.x, 0, rect.position.y), Vector3(rect.size.x, height, rect.size.y))
			if box.intersects_segment(origin, ground) != null:
				return tile
		if minf(next_x, next_z) >= ground_distance:
			return floor_tile
		if next_x < next_z:
			tile.x += step.x
			next_x += dx
		else:
			tile.y += step.y
			next_z += dz
	return invalid

func _spawn_obstacle_height(tile: Vector2i) -> float:
	if not Rect2i(Vector2i.ZERO, Vector2i(_map_width, _map_height)).has_point(tile):
		return 0.0
	var index := tile.y * _map_width + tile.x
	if index < _terrain_tiles.length() and _terrain_tiles.unicode_at(index) == 49:
		return _wall_height()
	return float(_shop_wall_heights.get(tile, _obstacle_heights.get(tile, 0.0)))

func spawn_preview_status(tile: Vector2i, cells: Array, actors: Dictionary, self_id: String, shops: Array) -> String:
	return SpawnPreview.candidate_status(tile, Vector2i(_map_width, _map_height), _terrain_tiles, cells, actors, self_id, shops)

func show_spawn_preview(tile: Vector2i, state: String) -> void:
	if not Rect2i(Vector2i.ZERO, Vector2i(_map_width, _map_height)).has_point(tile):
		hide_spawn_preview()
		return
	var height := _spawn_obstacle_height(tile) if state == "blocked" else 0.0
	_spawn_preview.present(tile, state, height)

func hide_spawn_preview() -> void:
	_spawn_preview.clear()

const BuildPlacement := preload("res://presentation/build_placement.gd")

func blueprint_target(kind: String, state: Dictionary, snap: bool) -> Dictionary:
	var camera := _sight_camera() if free_look else _render_camera
	var screen := get_viewport().get_visible_rect().size * 0.5 if first_person else get_viewport().get_mouse_position()
	var start := camera.project_ray_origin(screen)
	var ray_end := start + camera.project_ray_normal(screen) * (8.0 if first_person else 100.0)
	var span := BuildPlacement.footprint(kind)
	var surfaces := []
	var buildings := []
	var low := Vector2(minf(start.x,ray_end.x),minf(start.z,ray_end.z)) - Vector2.ONE * 3
	var high := Vector2(maxf(start.x,ray_end.x),maxf(start.z,ray_end.z)) + Vector2.ONE * 3
	for y in range(maxi(0,floori(low.y)), mini(_map_height,ceili(high.y))):
		for x in range(maxi(0,floori(low.x)), mini(_map_width,ceili(high.x))):
			var tile := Vector2i(x,y)
			var index := y * _map_width + x
			var code: int = _terrain_tiles.unicode_at(index) if index < _terrain_tiles.length() else 50
			var rect := Rect2(Vector2(tile),Vector2.ONE)
			if code != 50:
				var ground := _wall_height() if code == 49 else 0.0
				surfaces.append({"rect":rect,"top":float(_shop_wall_heights.get(tile,ground))})
			if _obstacle_heights.has(tile):
				surfaces.append({"rect":obstacle_footprints[tile],"top":_obstacle_heights[tile]})
	for row in state.get("structures", []):
		if int(row.hp) <= 0: continue
		var rect := Rect2(Vector2(row.x,row.y),Vector2.ONE * BuildPlacement.footprint(row.kind))
		if not rect.intersects(Rect2(low,high-low)): continue
		buildings.append({"rect":rect,"base":float(row.z),"top":float(row.z)+activity_structure_height("structure-%d" % int(row.id)), "id":int(row.id),"level":int(row.get("stackLevel",row.z)), "complete":bool(row.complete)})
	var hit := ray_end
	var found := false
	var side := Vector2.ZERO
	for surface in surfaces + buildings:
		var r: Rect2 = surface.rect
		var top: float = surface.top
		var bottom := float(surface.get("base", -0.02))
		var box := AABB(Vector3(r.position.x,bottom,r.position.y),Vector3(r.size.x,maxf(0.001,top-bottom),r.size.y))
		var point: Variant = box.intersects_segment(start,ray_end)
		if point == null or start.distance_squared_to(point) >= start.distance_squared_to(hit): continue
		hit = point
		found = true
		side = Vector2.ZERO
		if snap and surface.has("id") and hit.y < top - 0.001:
			if absf(hit.x-r.position.x)<0.001: side.x = -1
			elif absf(hit.x-r.end.x)<0.001: side.x = 1
			elif absf(hit.z-r.position.y)<0.001: side.y = -1
			else: side.y = 1
	var half := int(state.get("buildHalfExtent",10))
	var area := Rect2(Vector2(state.get("shipX",0),state.get("shipY",0))-Vector2.ONE*half,Vector2.ONE*(2*half+1))
	var target := BuildPlacement.solve(Vector2(hit.x,hit.z)+side*span*0.5,span,surfaces,buildings,snap,area)
	target.valid = target.valid and found
	return target

func show_build_preview(kind: String, tile: Vector2, level: float, valid := true, heading := 0.0) -> void:
	if not is_instance_valid(_build_preview) or _build_preview.get_meta("kind") != kind:
		if is_instance_valid(_build_preview):
			_build_preview.hide()
			_build_preview.queue_free()
		_build_preview = _models.instantiate_any(["structure_" + kind], BuildPlacement.footprint(kind))
		if _build_preview == null:
			return
		_build_preview.name = "BuildPreview"
		_build_preview.set_meta("kind", kind)
		_build_preview.set_meta("ground_offset", -_models.model_bounds(_build_preview).position.y)
		_preview_material = _apply_hologram(_build_preview)
		add_child(_build_preview)
	var center := BuildPlacement.footprint(kind) * 0.5
	_build_preview.rotation.y = heading
	_build_preview.position = Vector3(tile.x + center, level + float(_build_preview.get_meta("ground_offset")), tile.y + center)
	_preview_material.set_shader_parameter("tint", Color("#28e5eb") if valid else Color("#ff352b"))
	_build_preview.show()

func _apply_hologram(model: Node3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://presentation/build_hologram.gdshader")
	for part in model.find_children("*","MeshInstance3D",true,false):
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return material

func hide_build_preview() -> void:
	if _build_preview != null:
		_build_preview.hide()

func show_projectiles(points: Dictionary, now_ms: int, velocities := {}, families := {}) -> void:
	var visible := _projectile_visuals(points, velocities)
	for id in _shots.keys():
		if not visible.has(id):
			var retired := _shots[id] as Node3D
			retired.hide()
			_shot_pool.append(retired)
			_shots.erase(id)
			_shot_tracks.erase(id)
	for id in visible:
		var tracer := _shots.get(id) as Node3D
		if tracer == null:
			tracer = _take_projectile_visual(id, str(families.get(id, "")))
			_shots[id] = tracer
			_shot_tracks[id] = Blender.new()
			tracer.position = visible[id]
		var track := _shot_tracks[id] as Blender
		track.push(now_ms, visible[id])
		var next := track.at(now_ms, 40)
		var travel := next - tracer.position
		tracer.position = next
		var direction: Vector3 = velocities.get(id, travel)
		if direction.length_squared() > 0.00004:
			tracer.basis = Basis.looking_at(direction, Vector3.RIGHT if absf(direction.normalized().y) > 0.999 else Vector3.UP)
			tracer.show()

func _projectile_visuals(points: Dictionary, velocities: Dictionary) -> Dictionary:
	if points.size() <= PROJECTILE_VISUAL_LIMIT:
		return points
	var focus := marker.global_position
	var ranked := points.keys()
	var distances := {}
	for id in ranked:
		distances[id] = focus.distance_squared_to(points[id])
	ranked.sort_custom(func(left, right) -> bool:
		var left_local := velocities.has(left)
		var right_local := velocities.has(right)
		if left_local != right_local:
			return left_local
		if distances[left] != distances[right]:
			return distances[left] < distances[right]
		return str(left) < str(right)
	)
	var selected := {}
	for index in PROJECTILE_VISUAL_LIMIT:
		var id = ranked[index]
		selected[id] = points[id]
	return selected

func _take_projectile_visual(id, weapon := "") -> Node3D:
	if not _shot_pool.is_empty():
		var reused := _shot_pool.pop_back() as Node3D
		WeaponArt.retint_tracer(reused, id, weapon)
		reused.basis = Basis.IDENTITY
		return reused
	var tracer := WeaponArt.tracer(id, weapon)
	tracer.hide()
	tracer.name = "TEMPORARY_SHOT"
	add_child(tracer)
	return tracer

var _shot_rng := RandomNumberGenerator.new()

## Every firearm shot leaves along the real barrel (the held gun's +Y, which the
## Muzzle marker shares), never bent toward the aim point: the pose points the
## barrel at the aim and any remaining deviation is kept. Without a gun muzzle
## (build tool, no weapon) the sight ray is used.
func barrel_direction() -> Vector3:
	if is_instance_valid(_weapon_muzzle) and _weapon_muzzle.name == "Muzzle":
		var axis := _weapon_muzzle.global_basis.y
		if axis.length_squared() > 1e-8:
			return axis.normalized()
	var origin := _weapon_muzzle.global_position if is_instance_valid(_weapon_muzzle) else _sight_camera().global_position
	return origin.direction_to(_sight_target())

## Client-Trusted Architecture: the client computes the launch point and the
## barrel direction here (deterministic), and every pellet in pellet_shots();
## the server launches them as sent.
func shot_solution() -> Dictionary:
	var origin := _weapon_muzzle.global_position if is_instance_valid(_weapon_muzzle) else _sight_camera().global_position
	var direction := barrel_direction()
	var offset := origin - _first_person_anchor
	return {"aim": atan2(direction.z, direction.x), "sight": [offset.x, origin.y, offset.z, asin(clampf(direction.y, -1, 1))]}

## One trigger pull's pellets for clientAttack.shots: [yaw, pitch] per pellet,
## spread in a cone centred on the barrel (local_combat.gd SHOT_PATTERN).
## Draws fresh spread on every call: call it once per shot.
func pellet_shots() -> Array:
	var shots := []
	for pellet in LocalCombatScript.pellet_directions(barrel_direction(), _local_weapon_id, _shot_rng):
		shots.append(LocalCombatScript.yaw_pitch(pellet))
	return shots

## Angle (deg) between the barrel and the line from the muzzle to the aim point.
func barrel_aim_error_deg() -> float:
	if not is_instance_valid(_weapon_muzzle):
		return 0.0
	return rad_to_deg(barrel_direction().angle_to(_weapon_muzzle.global_position.direction_to(_sight_target())))

func _sight_target() -> Vector3:
	var camera := _sight_camera()
	var origin := camera.global_position
	var ray := -camera.global_basis.z.normalized()
	var distance := 128.0
	var ground := ClientConfig.ray_ground(origin, ray, distance)
	if ground > 0.0:
		distance = minf(distance, ground)
	var boxes := loot_cover()
	for actor: Node3D in _others.values():
		boxes.append(AABB(actor.global_position - Vector3(.35,0,.35), Vector3(.7,player_height(),.7)))
	for id in _activity_objects:
		var body: Node3D = _activity_objects[id]
		if str(id).begins_with("monster-") and body.has_meta("hit_bounds"):
			var hit := aimed_monster_distance(str(id).trim_prefix("monster-").to_int(), distance)
			if hit > 0:
				distance = minf(distance, hit)
		elif body.has_meta("interaction_bounds"):
			var box: AABB = body.get_meta("interaction_bounds")
			box.position += body.global_position
			boxes.append(box)
	for box in boxes:
		var point = box.intersects_ray(origin, ray)
		if point != null:
			distance = minf(distance, origin.distance_to(point))
	# Visit each crossed terrain tile, including thin obstacles at tile edges.
	var tile := Vector2i(floori(origin.x), floori(origin.z))
	var step := Vector2i(int(signf(ray.x)), int(signf(ray.z)))
	var dx := absf(1.0/ray.x) if absf(ray.x) > 0.000001 else INF
	var dz := absf(1.0/ray.z) if absf(ray.z) > 0.000001 else INF
	var tx := absf((tile.x + int(step.x > 0) - origin.x) / ray.x) if is_finite(dx) else INF
	var tz := absf((tile.y + int(step.y > 0) - origin.z) / ray.z) if is_finite(dz) else INF
	while true:
		var height := obstacle_top(tile)
		if height > 0:
			var rect := obstacle_footprint(tile)
			var box := obstacle_box(rect, height)
			var point = box.intersects_ray(origin, ray)
			if point != null:
				distance = minf(distance, origin.distance_to(point))
		if minf(tx,tz) >= distance:
			break
		if tx < tz:
			tile.x += step.x
			tx += dx
		else:
			tile.y += step.y
			tz += dz
	return origin + ray * distance

func place(world_point: Vector3) -> void:
	marker.position = world_point - Vector3.UP * _player_bounds.position.y
	_first_person_anchor = marker.position
	if not _camera_focus_enabled:
		_aim(ClientConfig.tile_to_world(world_point.x, world_point.z))

func focus_camera(tile: Vector2) -> void:
	_camera_focus_enabled = true
	_aim(ClientConfig.tile_to_world(tile.x, tile.y))

func use_local_role(index: int) -> void:
	var next := posmod(index, CharacterArt.SKINS.size())
	_local_role = next
	if marker != null and int(marker.get_meta("role_index", -1)) == next:
		return
	var hidden := marker != null and not marker.visible
	var where := marker.position if marker != null else Vector3(11.5, 0, 5.5)
	var heading := marker.rotation.y if marker != null else 0.0
	if marker != null:
		_soldier_pose = null
		_legacy_leg_pose = null
		remove_child(marker)
		marker.queue_free()
	marker = _player_model(next)
	marker.name = "TEMPORARY_MARKER"
	marker.set_meta("role_index", next)
	_player_bounds = _models.model_bounds(marker)
	marker.position = Vector3(where.x, where.y, where.z)
	_first_person_anchor = marker.position
	marker.rotation.y = heading
	add_child(marker)
	if is_instance_valid(_first_person_arm):
		_first_person_arm.hide()
		_first_person_arm.queue_free()
		_first_person_arm = null
	# The character instance changed, so attach the currently selected weapon to
	# the new right-hand socket immediately rather than leaving it in world space.
	_refresh_weapon_mount()
	_update_local_head()
	if hidden and not _full_body_first_person():
		marker.hide()
	_set_player_animation(marker, false)
	# Rebind the camera to the replacement marker. Without this, selecting a
	# role while already in a match leaves the camera focused on the old node.
	follow_local_player()

func _player_model(role_index: int) -> Node3D:
	var model := CharacterArt.instantiate(role_index, _models)
	return model if model != null else MinecraftStyleModelsScript.player(role_index)

func _role_index_for(actor_id: String) -> int:
	return absi(actor_id.hash()) % ROLE_KEYS.size()

func follow_local_player() -> void:
	_camera_focus_enabled = false
	_aim(ClientConfig.tile_to_world(marker.position.x, marker.position.z))

static func walk_clip_speed(role_index: int) -> float:
	var skin: String = CharacterArt.SKINS[role_index] if role_index >= 0 and role_index < CharacterArt.SKINS.size() else ""
	return float(WALK_CLIP_SPEED.get(skin, GAIT_WALK_SPEED))

## Walk playback rate for the local player at the base walk speed, so the feet keep pace with the mover.
func local_walk_pace() -> float:
	return GAIT_WALK_SPEED / walk_clip_speed(_local_role)

static func gait_playback_rate(pace: float) -> float:
	# pace is ground speed divided by the speed the current walk or run clip matches.
	if pace <= 0.05:
		return 1.0
	return clampf(pace, GAIT_RATE_MIN, GAIT_RATE_MAX)

func set_local_player_motion(move: Vector2, running := false, pace := 1.0) -> void:
	_viewmodel_moving = move.length_squared() > 0.000001
	if is_instance_valid(marker):
		marker.set_meta("gait_pace", gait_playback_rate(pace))
	_set_player_motion(marker, move, 0, running)

func _ensure_first_person_arm() -> Node3D:
	if _first_person_arm == null or not is_instance_valid(_first_person_arm):
		_first_person_arm = MinecraftStyleModelsScript.first_person_arm(_local_role)
		_render_camera.add_child(_first_person_arm)
		_bind_first_person_body()
	return _first_person_arm

## With a rigged body, the first-person rig keeps its motion but shows no block
## arm: the character's own arms are solved onto its weapon socket instead.
func _bind_first_person_body() -> void:
	if not _full_body_first_person() or not is_instance_valid(_first_person_arm):
		return
	var shoulder := _first_person_arm.get_node("FirstPersonRightShoulder") as Node3D
	_place_rig_shoulder(shoulder, _local_weapon_id)
	for part in shoulder.get_children():
		if part is MeshInstance3D:
			(part as MeshInstance3D).visible = false
	var skeleton := _find_skeleton(marker)
	var ik := skeleton.get_node_or_null("FirstPersonBodyIK")
	if ik == null:
		ik = FirstPersonBodyIKScript.new()
		ik.name = "FirstPersonBodyIK"
		skeleton.add_child(ik)
	ik.bind(shoulder.get_node("FirstPersonWeaponSocket") as Node3D)
	ik.weapon = _local_weapon_id
	ik.grip_fingers = _authored_grip_fingers(skeleton)

## Shoulder and top-down views: the body's left hand closes on the held gun's
## handguard (see FirstPersonBodyIK.support_only).  First person has its own
## two-arm solve, so this one stands down there.
func _bind_support_hand(weapon_id: String) -> void:
	var skeleton := _find_skeleton(marker)
	if skeleton == null or skeleton.find_bone("mixamorig_LeftHand") < 0:
		return
	var ik := skeleton.get_node_or_null("SupportHandIK")
	if ik == null:
		ik = FirstPersonBodyIKScript.new()
		ik.name = "SupportHandIK"
		ik.support_only = true
		skeleton.add_child(ik)
	# Run after the animation, the soldier pose and every other layer.
	skeleton.move_child(ik, -1)
	ik.active = not _viewmodel_active()
	ik.bind(_weapon_pivot)
	ik.weapon = weapon_id
	ik.grip_fingers = _authored_grip_fingers(skeleton)

## Finger rotations of the character's own two-handed rifle grip (combat/rifle_ready,
## first frame), keyed by bone: the hands close the way that clip authored them.
func _authored_grip_fingers(skeleton: Skeleton3D) -> Dictionary:
	var animator := _find_animation_player(marker)
	var fingers := {}
	if animator == null or not animator.has_animation(&"combat/rifle_ready"):
		return fingers
	var take := animator.get_animation(&"combat/rifle_ready")
	for track in take.get_track_count():
		if take.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name := str(take.track_get_path(track).get_concatenated_subnames())
		if not ("HandIndex" in bone_name or "HandMiddle" in bone_name or "HandRing" in bone_name or "HandPinky" in bone_name or "HandThumb" in bone_name):
			continue
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			fingers[bone] = take.rotation_track_interpolate(track, 0.0)
	return fingers

var _head_aim: SkeletonModifier3D

## Leader 03's head follows the aim (HeadAim), after the soldier pose and before the support hand.
func _bind_head_aim() -> void:
	var skeleton := _find_skeleton(marker)
	if skeleton == null:
		return
	var head := _head_bone(skeleton)
	var wanted: bool = head >= 0 and CharacterArt.SKINS[_local_role] in HEAD_AIM_SKINS
	var node := skeleton.get_node_or_null("HeadAim") as SkeletonModifier3D
	if not wanted:
		if node != null:
			node.active = false
		_head_aim = null
		return
	if node == null:
		node = HeadAimScript.new()
		node.name = "HeadAim"
		skeleton.add_child(node)
		node.bind(marker, head, _find_animation_player(marker))
	node.active = true
	skeleton.move_child(node, -1)
	var ik := skeleton.get_node_or_null("SupportHandIK")
	if ik != null:
		skeleton.move_child(ik, -1)
	_head_aim = node

func _release_support_hand(seconds: float) -> void:
	var skeleton := _find_skeleton(marker)
	var ik := skeleton.get_node_or_null("SupportHandIK") if skeleton != null else null
	if ik != null and not is_instance_valid(ik.magazine):
		ik.release_for(seconds)

## Leader magazine reload: cut the magazine out of the held gun and hand it, with the pose's
## reload clock, to the support hand, which then works it through the reload.
func _bind_reload_magazine(weapon_id: String) -> void:
	var skeleton := _find_skeleton(marker)
	var ik := skeleton.get_node_or_null("SupportHandIK") if skeleton != null else null
	if ik == null:
		return
	ik.magazine = null
	ik.pose = null
	if not is_instance_valid(_soldier_pose) or not _soldier_pose.active or not _soldier_pose.leader:
		return
	if not CharacterArt.SKINS[_local_role] in MAGAZINE_RELOAD_SKINS or not is_instance_valid(_held_weapon):
		return
	ik.magazine = MagazineReload.split(_held_weapon, weapon_id)
	ik.pose = _soldier_pose

func _place_rig_shoulder(shoulder: Node3D, weapon_id: String) -> void:
	var melee := weapon_id == "hammer"
	shoulder.position = FULL_BODY_RIG_SHOULDER_MELEE if melee else FULL_BODY_RIG_SHOULDER
	shoulder.rotation_degrees = FULL_BODY_RIG_SHOULDER_MELEE_TURN if melee else FULL_BODY_RIG_SHOULDER_TURN

func _melee_arm_offset() -> Vector3:
	if _local_weapon_id == "hammer":
		return Vector3(0.07,-0.24,-0.36) + HAMMER_IDLE_OFFSET * _hammer_idle_weight
	return Vector3.ZERO

## Hands carry a little inertia against the head: as the eye rides the body's
## own gait (see _aim), the held weapon trails it slightly. So the weapon moves
## on the same footsteps as the view, for any skin, gait or speed, instead of
## running a separate fixed-rate bob that drifts in and out of step with them.
const VIEWMODEL_SWAY_LAG := 0.07
const VIEWMODEL_SWAY_MAX := 0.03
## The sway last applied to the drawn rig (camera space); melee_points() takes
## it back out so a strike never depends on where the hands trail.
var _applied_sway := Vector3.ZERO
var _sway_primed := false

func _viewmodel_sway() -> Vector3:
	var delta := get_process_delta_time()
	if not _sway_primed:
		# A fresh rig (spawn, view or weapon change) starts settled on the head.
		_sway_primed = true
		_held_bob = _eye_bob
	_held_bob = _held_bob.lerp(_eye_bob, 1.0 - exp(-delta / VIEWMODEL_SWAY_LAG))
	var trail := (_held_bob - _eye_bob).limit_length(VIEWMODEL_SWAY_MAX)
	_applied_sway = _render_camera.global_basis.orthonormalized().inverse() * trail if is_instance_valid(_render_camera) else Vector3.ZERO
	return _applied_sway

## The hammer was tuned as a long two-handed sledge about a metre ahead, out of
## any arm's reach. Its whole rig is drawn scaled toward the eye by this
## factor: the picture is unchanged (a scale about the camera projects to the
## same image) but the grip comes within the hands' reach. melee_points()
## scales it back out, so the strike geometry is the tuned one.
const HAMMER_VIEW_SCALE := 0.55

func _viewmodel_scale() -> float:
	return _viewmodel_display().basis.get_scale().x

func _melee_arm_scale() -> float:
	return 0.72 if _local_weapon_id == "hammer" else 1.0

## Camera-space transform the view draws the first-person rig through, on top
## of its tuned placement (the hammer's scale toward the eye).
func _viewmodel_display() -> Transform3D:
	if not _full_body_first_person():
		return Transform3D.IDENTITY
	if _local_weapon_id == "hammer":
		return Transform3D(Basis.from_scale(Vector3.ONE * HAMMER_VIEW_SCALE), Vector3.ZERO)
	return Transform3D.IDENTITY

func _position_viewmodel() -> void:
	var placed := _viewmodel_display() * Transform3D(Basis.from_scale(Vector3.ONE * _melee_arm_scale()), _melee_arm_offset())
	placed.origin += _viewmodel_sway() + _reach_shift()
	_first_person_arm.transform = placed
	_converge_viewmodel()

## First person: turn the whole rig (gun and the hands solved onto it) about the
## grip so the barrel points from the muzzle at the aim point; shots leave along
## the barrel. Held while a weapon action plays, so the recoil kick still shows.
var _viewmodel_turn := Basis.IDENTITY
const VIEWMODEL_CONVERGE_LIMIT := deg_to_rad(20.0)

func _converge_viewmodel() -> void:
	if not _viewmodel_active() or not is_instance_valid(_weapon_muzzle) or _weapon_muzzle.name != "Muzzle" or not is_instance_valid(_weapon_pivot):
		_viewmodel_turn = Basis.IDENTITY
		return
	var pivot := _weapon_pivot.global_position
	var rig := _first_person_arm.global_transform
	if _weapon_action == null or not _weapon_action.is_running():
		var start := _weapon_muzzle.global_position
		var target := _sight_target()
		var have := _weapon_muzzle.global_basis.y.normalized()
		_viewmodel_turn = Basis.IDENTITY
		# Turning about the pivot moves the muzzle: re-aim from where it lands.
		for i in 3:
			var muzzle := pivot + _viewmodel_turn * (start - pivot)
			if muzzle.distance_to(target) <= 0.5:
				break
			var want := muzzle.direction_to(target)
			var axis := have.cross(want)
			if axis.length_squared() <= 1e-10:
				_viewmodel_turn = Basis.IDENTITY
				break
			_viewmodel_turn = Basis(axis.normalized(), minf(have.angle_to(want), VIEWMODEL_CONVERGE_LIMIT))
	_first_person_arm.global_transform = Transform3D(_viewmodel_turn * rig.basis, pivot + _viewmodel_turn * (rig.origin - pivot))

## Camera-space shift that keeps the first-person grip inside the body arm's
## natural reach (see FirstPersonBodyIK.reach_shift). It holds still while a
## weapon action plays, and melee_points() takes it back out of the hit sweep.
var _applied_reach_shift := Vector3.ZERO

## Melee arm roots move this far forward under the eye (FirstPersonBodyIK.
## shoulder_forward), so the hammer stays where it was tuned.
const MELEE_SHOULDER_FORWARD := 0.22

func _reach_shift() -> Vector3:
	_applied_reach_shift = Vector3.ZERO
	if not _full_body_first_person() or not _viewmodel_active():
		return _applied_reach_shift
	var skeleton := _find_skeleton(marker)
	var ik = skeleton.get_node_or_null("FirstPersonBodyIK") if skeleton != null else null
	if ik == null:
		return _applied_reach_shift
	ik.rig_frame = _render_camera
	ik.track_reach = _weapon_action == null or not _weapon_action.is_running()
	ik.moving = _viewmodel_moving
	ik.shoulder_forward = MELEE_SHOULDER_FORWARD if _local_weapon_id in ["hammer"] else 0.0
	_applied_reach_shift = ik.reach_shift
	return _applied_reach_shift

func set_local_weapon(weapon_id: String, animate_swap := false) -> void:
	# An empty id is empty hands: only Leader 03 carries a melee weapon.
	var next := weapon_id
	if marker == null:
		return
	# A leader holds firearms in the aim pose (SoldierGrip) but its melee and tool
	# items on the animated hand: re-pick the mount when the kind of item changes.
	if is_instance_valid(_weapon_pivot) and not _viewmodel_active() and _is_leader_skin() and (_weapon_pivot.name == "SoldierGrip") != _leader_aims(next):
		if is_instance_valid(_soldier_pose):
			_soldier_pose.active = false
		_weapon_pivot = null
	if _weapon_pivot == null or not is_instance_valid(_weapon_pivot):
		if _viewmodel_active():
			_weapon_pivot = _ensure_first_person_arm().get_node("FirstPersonRightShoulder/FirstPersonWeaponSocket") as Node3D
			_first_person_arm.visible = true
		else:
			var skeleton := _find_skeleton(marker)
			if skeleton != null and _body_holds() and (CharacterArt.SOLDIER_MOTION.has(CharacterArt.SKINS[_local_role]) or (_leader_aims(next) and skeleton.find_bone("mixamorig_RightHand") >= 0)):
				_weapon_pivot = marker.get_node_or_null("SoldierGrip")
				if _weapon_pivot == null:
					_weapon_pivot = Node3D.new()
					_weapon_pivot.name = "SoldierGrip"
					_weapon_pivot.top_level = true
					marker.add_child(_weapon_pivot)
					_soldier_pose = SoldierPose.new()
					skeleton.add_child(_soldier_pose)
					_soldier_pose.bind(marker, _weapon_pivot)
					if _soldier_pose.leader:
						_measure_leader_hold(marker, skeleton)
				_soldier_pose.active = true
			elif skeleton != null and skeleton.find_bone("mixamorig_RightHand") >= 0:
				_weapon_pivot = _rig_weapon_socket(marker, skeleton)
			else:
			# The block-style player supplies its own socket under ArmRight, so the
			# equipped weapon follows the visible hand while running and climbing.
				_weapon_pivot = marker.find_child("RightHandWeaponSocket", true, false) as Node3D
				if _weapon_pivot == null:
					_weapon_pivot = Node3D.new()
					_weapon_pivot.name = "RightHandWeaponSocket"
					# Other imported role models have incompatible skeletons; retain a
					# normalized fallback socket for those roles.
					_weapon_pivot.position = Vector3(0.29, maxf(_player_bounds.size.y * 0.61, 0.76), 0.28)
					marker.add_child(_weapon_pivot)
	if next == _local_weapon_id and _held_weapon != null and is_instance_valid(_held_weapon):
		return
	if next.is_empty() and next == _local_weapon_id and _unarmed_key == [_weapon_pivot, first_person, third_person_view]:
		return
	_sway_primed = false
	var previous_weapon := _local_weapon_id
	var retargeting := is_instance_valid(_weapon_swap)
	_finish_weapon_swap()
	var reference: Node3D
	var outgoing: Node3D
	if animate_swap and first_person and mounted_id < 0 and is_instance_valid(_held_weapon):
		reference = marker if _body_holds() else _render_camera
		if not retargeting:
			var source := _held_weapon if _body_holds() else _first_person_arm
			outgoing = WeaponMountTransition.capture(source, reference, _weapon_flash)
	_reset_weapon_action()
	_hammer_support = null
	_hammer_lift = 0.0
	_hammer_head_grow = Transform3D.IDENTITY
	if is_instance_valid(_weapon_pivot) and _weapon_pivot.has_meta("rest_position"):
		_weapon_pivot.position = _weapon_pivot.get_meta("rest_position")
	_local_weapon_id = next
	_bind_head_aim()
	var body_skeleton := _find_skeleton(marker)
	var body_ik := body_skeleton.get_node_or_null("FirstPersonBodyIK") if body_skeleton != null else null
	if body_ik != null:
		body_ik.weapon = next
		if is_instance_valid(_first_person_arm):
			_place_rig_shoulder(_first_person_arm.get_node("FirstPersonRightShoulder") as Node3D, next)
	_hammer_idle_weight = 1.0
	if is_instance_valid(_soldier_pose):
		_soldier_pose.active = _body_holds() and _weapon_pivot != null and _weapon_pivot.name == "SoldierGrip"
		_soldier_pose.weapon = next
		_soldier_pose.action = ""
	_melee_probes.clear()
	if is_instance_valid(_first_person_arm):
		var placed := _viewmodel_display() * Transform3D(Basis.from_scale(Vector3.ONE * _melee_arm_scale()), _melee_arm_offset())
		placed.origin += _applied_reach_shift
		_first_person_arm.transform = placed
	if _held_weapon != null and is_instance_valid(_held_weapon):
		_held_weapon.hide()
		_held_weapon.queue_free()
		_held_weapon = null
	if _weapon_flash != null and is_instance_valid(_weapon_flash):
		_weapon_flash.queue_free()
		_weapon_flash = null
	if next.is_empty():
		# Empty hands: nothing is held; the body keeps its own arm animation (the
		# first-person rig and the support-hand IK stand down).
		_unarmed_key = [_weapon_pivot, first_person, third_person_view]
		if is_instance_valid(_soldier_pose):
			_soldier_pose.active = false
		if is_instance_valid(_first_person_arm):
			_first_person_arm.hide()
		_bind_support_hand(next)
		_weapon_muzzle = null
		_weapon_recoil_detail = null
		if outgoing != null:
			outgoing.free()
		return
	if previous_weapon.is_empty() and is_instance_valid(_first_person_arm):
		# Leaving empty hands: the rig comes back with the new weapon.
		_first_person_arm.visible = _viewmodel_active() and mounted_id < 0
	# Held props are normalized against their own footprint.  The previous values
	# made every firearm and the engineer hammer read as a two-handed world prop
	# instead of a hand-held item beside the character.
	var size := 0.34
	if next in ["rifle", "sniper", "slug_shotgun", "shotgun", "activity_engineer_laser"]:
		size = 0.44
	elif next == "activity_heavy_gatling":
		size = 0.56
	elif next == "hammer":
		size = 0.36
	_held_weapon = _models.instantiate_any(["weapon_" + next], size)
	if _held_weapon == null:
		_held_weapon = WeaponArt.compose(next)
	_held_weapon.name = "HeldWeapon_" + next
	if next == "hammer":
		_slim_hammer_handle(_held_weapon)
	_held_weapon.position = Vector3.ZERO
	_held_weapon.rotation_degrees = Vector3.ZERO
	_weapon_pivot.add_child(_held_weapon)
	_bind_support_hand(next)
	_mark_follow_avatar_geometry()
	# Limit the longest axis, including vertical hammer handles, in world units.
	# Imported character skeletons can carry scale, so compensate the socket too.
	var weapon_bounds := _models.model_bounds(_held_weapon)
	var longest := maxf(weapon_bounds.size.x, maxf(weapon_bounds.size.y, weapon_bounds.size.z))
	var socket_scale := _weapon_pivot.global_basis.get_scale().abs()
	var inherited_scale := maxf(socket_scale.x, maxf(socket_scale.y, socket_scale.z))
	# The hammer's draw scale toward the eye (_viewmodel_scale) is a view trick
	# that must shrink the weapon along with its rig, so it is not compensated.
	inherited_scale /= _viewmodel_scale()
	var desired_length := float(ModelCatalogScript.Dimensions.LENGTHS.get("weapon_" + next, size))
	# Detailed (Meshy) guns are slimmer than the old block props, so in first
	# person they keep full length and ride a little higher in the hand (toward
	# the sights, -Z) to clear the block forearm.
	var detailed_gun := str(_held_weapon.get_meta("model_path", "")).ends_with("_meshy.glb")
	if _viewmodel_active():
		var view_scale := float(FIRST_PERSON_DETAILED_SCALE.get(next, 1.0)) if detailed_gun else 0.77
		if _full_body_first_person() and not "pistol" in next:
			view_scale *= 0.8
		desired_length = float({"hammer":0.54}.get(next,desired_length*view_scale))
	if longest > 0.0001 and inherited_scale > 0.0001:
		_held_weapon.scale *= desired_length / (longest * inherited_scale)
	if not _viewmodel_active() and next != "hammer" and not "pistol" in next:
		_held_weapon.scale *= float(CharacterArt.HELD_GUN_SCALE.get(CharacterArt.SKINS[_local_role], 1.0))
	if next == "hammer":
		_hammer_lift = _lengthen_hammer_handle(_held_weapon)
	if detailed_gun and _viewmodel_active():
		# The first-person socket maps weapon +Z to screen-up (the rig socket maps
		# -Z up), so turn the gun about its barrel to keep the sights on top.
		_held_weapon.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		_held_weapon.position = Vector3(0.0, 0.0, float(FIRST_PERSON_DETAILED_LIFT.get(next, FIRST_PERSON_DETAILED_GUN_LIFT)))
	if is_instance_valid(_soldier_pose) and _soldier_pose.active:
		_soldier_pose.bind_magazine(_held_weapon)
		if next == "hammer":
			_held_weapon.scale *= 1.45
			_held_weapon.position.y = 0.17
		elif _soldier_pose.leader:
			# The grip is the clip's own rifle_ready gun socket: no soldier offset.
			_held_weapon.position = Vector3.ZERO
		else:
			_held_weapon.position = Vector3(0,0.05,-0.045)
	_bind_reload_magazine(next)
	if next == "hammer":
		if _viewmodel_active():
			_fit_two_handed_hammer()
		elif _weapon_pivot.get_parent() is BoneAttachment3D:
			# On a skinned hand the head sat turned across the swing, so the side of
			# the head led every blow.  Turn it about the handle until the working
			# face leads the hand's path into the strike.
			_held_weapon.rotation_degrees.y = CharacterArt.hammer_face_turn(_find_animation_player(marker))
			_apply_hammer_third_person_tune(_held_weapon)
		# The working face is the outer plane of the imported +X end cap.
		for offset in [Vector2.ZERO,Vector2(-0.14,-0.14),Vector2(-0.14,0.14),Vector2(0.14,-0.14),Vector2(0.14,0.14)]:
			_melee_probes.append(Vector3(0.37,0.34+_hammer_lift+offset.x,offset.y))
	_weapon_muzzle = null
	_weapon_recoil_detail = null
	_weapon_recoil_time = 0.0
	if next == "hammer":
		_begin_weapon_swap(reference, outgoing, previous_weapon)
		return
	if next == BUILD_TOOL:
		# The build laser has no recoil or flash; its beam leaves the lens.
		_weapon_muzzle = _held_weapon.get_node_or_null("BuildEmitter") as Marker3D
		_begin_weapon_swap(reference, outgoing, previous_weapon)
		return
	_weapon_muzzle = Marker3D.new()
	_weapon_muzzle.name = "Muzzle"
	_held_weapon.add_child(_weapon_muzzle)
	var barrel_tip := (_models.model_bounds(_held_weapon).end.y - _held_weapon.position.y) / _held_weapon.scale.y
	_weapon_muzzle.position = Vector3(.09, barrel_tip, -.035) if next == "shotgun" and not detailed_gun else Vector3.UP * barrel_tip
	if is_instance_valid(_soldier_pose):
		_soldier_pose.muzzle_offset = _held_weapon.transform * _weapon_muzzle.position
	# Detailed guns kick the whole visible mesh back along the barrel; the old
	# block guns slide a small bolt block.  The muzzle socket stays put either way.
	_weapon_recoil_detail = _held_weapon.get_node_or_null("Aligned") as Node3D if detailed_gun else WeaponArt.add_recoil_detail(_held_weapon, next)
	if is_instance_valid(_weapon_recoil_detail):
		_weapon_recoil_detail.set_meta("recoil_rest", _weapon_recoil_detail.position)
		_weapon_recoil_detail.set_meta("recoil_travel", 0.03 if detailed_gun else (0.082 if next == "rifle" else 0.035))
	if next != "activity_technician_grenade":
		_weapon_flash = _make_muzzle_flash()
		_weapon_muzzle.add_child(_weapon_flash)
		_weapon_flash.position = Vector3.ZERO
		_weapon_flash.scale = Vector3(1.0, 2.0, 1.0) / _held_weapon.scale.abs()
		WeaponArt.dress_flash(_weapon_flash, next)
		_mark_follow_avatar_geometry()
	_begin_weapon_swap(reference, outgoing, previous_weapon)

func _begin_weapon_swap(reference: Node3D, outgoing: Node3D, previous_weapon: String) -> void:
	if not is_instance_valid(reference):
		return
	var source := _held_weapon if _body_holds() else _first_person_arm
	var incoming := WeaponMountTransition.capture(source, reference, _weapon_flash)
	if incoming == null:
		if outgoing != null:
			outgoing.free()
		return
	_weapon_swap = WeaponMountTransition.new()
	reference.add_child(_weapon_swap)
	_weapon_swap.begin(outgoing, incoming, previous_weapon, _local_weapon_id, not _body_holds())
	_held_weapon.hide()
	if not _body_holds():
		_first_person_arm.hide()

func _finish_weapon_swap() -> void:
	if not is_instance_valid(_weapon_swap):
		return
	_weapon_swap.hide()
	_weapon_swap.queue_free()
	_weapon_swap = null
	if is_instance_valid(_held_weapon):
		_held_weapon.show()
	if is_instance_valid(_first_person_arm):
		_first_person_arm.visible = _viewmodel_active() and mounted_id < 0 and not _local_weapon_id.is_empty()

## The imported hammer handle is nearly a third as wide as the head and buries
## the hand. Thin it and extend it a little below the grip so the fist closes
## around it; the head and the melee contact probes are untouched.
func _slim_hammer_handle(hammer: Node3D) -> void:
	var handle: MeshInstance3D
	for node in hammer.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var size := part.get_aabb().size
		if size.y > size.x * 2.5 and (handle == null or size.y > handle.get_aabb().size.y):
			handle = part
	if handle == null:
		return
	handle.scale = Vector3(HAMMER_HANDLE_THICKNESS, 1.18, HAMMER_HANDLE_THICKNESS)
	handle.position.y -= handle.get_aabb().size.y * 0.09

## The hammer every view holds: the handle runs HAMMER_HANDLE_STRETCH times
## its former visible length, and the hand (the model origin) closes on it a
## quarter of that length below the head. The head keeps its size: this runs
## after the hold is sized, so only the handle grows. Returns how far the head
## (and the contact probes on it) rose above the grip, in model units.
## 2026-12-06: 1.8x the former 2.5 on request (visible handle below the head).
const HAMMER_HANDLE_STRETCH := 4.5
## 2026-12-06: the head is drawn 1.5x its imported size (on request), grown about its seat on the handle.
const HAMMER_HEAD_SCALE := 1.5
## Model-space transform the head received from HAMMER_HEAD_SCALE. Visual only: the melee
## contact probes keep their places, so melee reach is unchanged.
var _hammer_head_grow := Transform3D.IDENTITY
const HAMMER_GRIP_FROM_HEAD := 0.25
## The grip keeps its distance below the head from the 2.5x handle (HAMMER_GRIP_FROM_HEAD of that
## length): the 1.8x longer handle runs on past the hands, so the swing, the first-person tuning
## and the two-hand spacing are unchanged.
const HAMMER_GRIP_STRETCH := 2.5
var _hammer_lift := 0.0
## View and mount the empty-handed state was set up for.
var _unarmed_key: Array = []
func _lengthen_hammer_handle(hammer: Node3D) -> float:
	var handle: MeshInstance3D
	var head_floor := INF
	var parts: Array[MeshInstance3D] = []
	for node in hammer.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var size := part.get_aabb().size
		if size.y > size.x * 2.5 and (handle == null or size.y > handle.get_aabb().size.y):
			handle = part
	_hammer_head_grow = Transform3D.IDENTITY
	if handle == null:
		return 0.0
	for node in hammer.find_children("*", "MeshInstance3D", true, false):
		if node != handle:
			parts.append(node)
			head_floor = minf(head_floor, (node.transform * (node as MeshInstance3D).get_aabb()).position.y)
	var box := handle.transform * handle.get_aabb()
	var shown := head_floor - box.position.y
	if parts.is_empty() or shown <= 0.0:
		return 0.0
	var length := shown * HAMMER_HANDLE_STRETCH
	var lift := shown * HAMMER_GRIP_STRETCH * HAMMER_GRIP_FROM_HEAD - head_floor
	for part in parts:
		part.position.y += lift
	# Grow the head about the point where the handle enters it, so it stays seated.
	var seat := Vector3(box.get_center().x, head_floor + lift, box.get_center().z)
	_hammer_head_grow = Transform3D(Basis.from_scale(Vector3.ONE * HAMMER_HEAD_SCALE), seat - seat * HAMMER_HEAD_SCALE)
	for part in parts:
		part.transform = _hammer_head_grow * part.transform
	# The handle keeps the same seat inside the head and runs down past the hand.
	var top := box.end.y + lift
	var bottom := head_floor + lift - length
	handle.scale.y *= (top - bottom) / box.size.y
	handle.position.y += (top + bottom) * 0.5 - (box.position.y + box.size.y * 0.5)
	return lift

## First person: the lower (left) hand takes the handle where the right hand
## used to hold it, so the hands stay where they were tuned on screen.
func _hammer_left_grip() -> float:
	return -0.72 + _hammer_lift

func _fit_two_handed_hammer() -> void:
	var size := _held_weapon.scale * 0.82
	var rest := Basis(Vector3.UP,deg_to_rad(22)) * Basis(Vector3.BACK,deg_to_rad(16)) * Basis(Vector3.RIGHT,deg_to_rad(5)) * Basis(Vector3.UP,PI/2)
	_held_weapon.basis = _weapon_pivot.global_basis.orthonormalized().inverse() * _render_camera.global_basis.orthonormalized() * rest * Basis.from_scale(size)
	# The head stays where it was tuned (0.72 up the handle from the palm, before
	# the head rose by _hammer_lift); the grip socket, and with it the right hand,
	# moves up the handle to a quarter of its length below the head.
	var placed := _weapon_pivot.to_local(_weapon_pivot.get_parent().get_node("FirstPersonHand").global_position) + _held_weapon.basis.y * (0.72 - _hammer_lift)
	if not _weapon_pivot.has_meta("rest_position"):
		_weapon_pivot.set_meta("rest_position", _weapon_pivot.position)
	_weapon_pivot.position += _weapon_pivot.transform.basis * placed
	_held_weapon.position = Vector3.ZERO
	_hammer_support = Node3D.new()
	_hammer_support.name = "HammerForwardGrip"
	_held_weapon.add_child(_hammer_support)
	_hammer_support.position = Vector3(0, _hammer_left_grip(), 0)
	var art := MinecraftStyleModelsScript
	art._block(_hammer_support,"LeftPalm",Vector3(0,0,-0.078),Vector3(0.21,0.19,0.12),Color("#354052"))
	art._block(_hammer_support,"LeftFingers",Vector3(0.064,0,0.018),Vector3(0.095,0.17,0.14),Color("#cea07d"))
	art._block(_hammer_support,"LeftThumb",Vector3(-0.072,0.055,0.006),Vector3(0.095,0.085,0.14),Color("#dfa985"))
	_hammer_sleeve = art._block(_hammer_support,"LeftSleeve",Vector3.ZERO,Vector3(0.14,0.14,1),Color("#30394b"))
	if _full_body_first_person():
		# The body's own left hand takes the forward grip instead of block parts.
		for part in _hammer_support.get_children():
			if part is MeshInstance3D:
				(part as MeshInstance3D).visible = false
	_update_hammer_support()

func _update_hammer_support() -> void:
	var wrist := _hammer_support.to_global(Vector3(0,0,-0.15))
	var elbow := _render_camera.to_global(Vector3(-0.33,-0.47,-0.24))
	var direction := wrist - elbow
	if direction.length_squared() < 0.0001:
		return
	_hammer_sleeve.global_transform = Transform3D(Basis.looking_at(direction, _render_camera.global_basis.y) * Basis.from_scale(Vector3(0.75,0.75,direction.length())), (wrist+elbow)*0.5)

## Leaders (no soldier take library) aim their firearms with SoldierPose's
## leader mode; melee, tools and the grenade stay on the animated hand.
func _is_leader_skin() -> bool:
	return not CharacterArt.SOLDIER_MOTION.has(CharacterArt.SKINS[_local_role])

func _leader_aims(weapon: String) -> bool:
	return _is_leader_skin() and LocalCombatScript.SHOT_PATTERN.has(weapon) and weapon != "activity_technician_grenade"

## From the clip's rifle_ready frame: the gun socket in the right hand's frame
## (the same relation _rig_weapon_socket uses), so leader mode holds the gun the
## way the clip was authored.
func _measure_leader_hold(model: Node3D, skeleton: Skeleton3D) -> void:
	var animator := _find_animation_player(model)
	if animator == null or not animator.has_animation(&"combat/rifle_ready"):
		return
	animator.play(&"combat/rifle_ready")
	animator.seek(0.0, true)
	skeleton.force_update_all_bone_transforms()
	var right := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_RightHand"))
	var ready_basis := (model.global_basis.inverse() * right.basis).orthonormalized()
	_soldier_pose.hand_socket = Transform3D(ready_basis.inverse() * Basis(Vector3.RIGHT, PI / 2), ready_basis.inverse() * Vector3(0, 0.014, 0.030))

func _rig_weapon_socket(model: Node3D, skeleton: Skeleton3D) -> Node3D:
	var existing := skeleton.get_node_or_null("WeaponGrip/RightHandWeaponSocket") as Node3D
	if existing != null:
		return existing
	var animator := _find_animation_player(model)
	animator.play(&"combat/rifle_ready")
	animator.advance(0.0)
	animator.pause()
	skeleton.force_update_all_bone_transforms()
	var hand := BoneAttachment3D.new()
	hand.name = "WeaponGrip"
	hand.bone_name = "mixamorig_RightHand"
	skeleton.add_child(hand)
	hand.transform = skeleton.get_bone_global_pose(hand.bone_idx)
	var socket := Node3D.new()
	socket.name = "RightHandWeaponSocket"
	var ready_basis := (model.global_basis.inverse() * hand.global_basis).orthonormalized()
	socket.basis = ready_basis.inverse() * Basis(Vector3.RIGHT, PI / 2)
	socket.position = ready_basis.inverse() * Vector3(0, 0.014, 0.030)
	hand.add_child(socket)
	return socket

## Studio tune baked for Leader 03's third-person hammer: same as StudioHammerTune
## (extra pos + socket offset, then extra rot) multiplied onto the face-turned mesh.
func _apply_hammer_third_person_tune(weapon: Node3D) -> void:
	var extra := Transform3D(
		Basis.from_euler(hammer_third_person_extra_rot_deg * (PI / 180.0)),
		hammer_third_person_extra_pos
	)
	weapon.transform = extra * weapon.transform

func _make_muzzle_flash() -> MeshInstance3D:
	var flash := MeshInstance3D.new()
	flash.name = "MuzzleFlash"
	var mesh := SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	flash.mesh = mesh
	flash.position = Vector3(0.0, 0.0, 0.48)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.66, 0.16, 1.0)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.26, 0.02)
	material.emission_energy_multiplier = 4.0
	flash.material_override = material
	flash.hide()
	return flash

func play_local_weapon_fire(weapon_id: String, _world_aim: float) -> void:
	_finish_weapon_swap()
	set_local_weapon(weapon_id)
	if _weapon_pivot == null or _held_weapon == null:
		return
	_reset_weapon_action()
	var melee := weapon_id in ["hammer"]
	var heavy := weapon_id in ["shotgun", "slug_shotgun", "sniper", "activity_heavy_gatling", "activity_technician_grenade", "hammer"]
	_play_player_action_animation(marker, "melee_swing" if melee else "rifle_fire")
	var in_viewmodel := _viewmodel_active()
	if in_viewmodel and weapon_id == "hammer":
		# The lowered carry pose ends before the existing contact sweep samples the tool.
		_hammer_idle_weight = 0.0
		_position_viewmodel()
	var pose_owns_grip := not in_viewmodel and is_instance_valid(_soldier_pose) and _soldier_pose.active
	# A skinned rig's melee clip swings the hand itself; the weapon sits in a
	# socket on that hand bone and must ride it, never be tweened off it.
	var hand_swings := melee and not in_viewmodel and _weapon_pivot.get_parent() is BoneAttachment3D
	if hand_swings:
		pose_owns_grip = true
	if pose_owns_grip:
		# The soldier aim pose places this free-floating grip every frame. Never
		# record and restore its world position here: restoring a position saved
		# at the first shot snapped the gun (and the shot's launch point) back to
		# where the player first fired, so bullets left from beside the player
		# and, once over 2 m away, the shots were rejected outright.
		_weapon_action_joint = null
	else:
		_weapon_action_joint = _weapon_pivot.get_parent() as Node3D if in_viewmodel else _weapon_pivot
		_weapon_rest_position = _weapon_action_joint.position
		_weapon_rest_rotation = _weapon_action_joint.rotation_degrees
	_weapon_action = create_tween()
	if pose_owns_grip and hand_swings and weapon_id == "hammer" and str(_find_animation_player(marker).assigned_animation) == "combat/hammer_swing":
		# Same 0.75 s action; the blow lands with a short kick at the clip's contact frame.
		_weapon_action.tween_interval(CharacterArt.MESHY_HAMMER_IMPACT)
		_weapon_action.tween_callback(func() -> void: _hit_feel.kick_weapon(6.0))
		_weapon_action.tween_interval(0.75 - CharacterArt.MESHY_HAMMER_IMPACT)
	elif pose_owns_grip:
		_weapon_action.tween_interval(0.75 if melee else 0.18)
	elif melee:
		# Hammer: heave it high over the shoulder, then a fast accelerating
		# overhead blow that finishes low and forward of the body.
		var windup := Vector3(78,14,20)
		var strike := Vector3(-64,-30,-8)
		var start_offset := Vector3(0.09,0.22,0.08)
		var end_offset := Vector3(-0.32,-0.46,-0.40)
		var lift := 0.24
		var sweep := 0.15
		_weapon_action.tween_property(_weapon_action_joint,"rotation_degrees",_weapon_rest_rotation+windup,lift).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_weapon_action.parallel().tween_property(_weapon_action_joint,"position",_weapon_rest_position+start_offset,lift).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_weapon_action.tween_property(_weapon_action_joint,"rotation_degrees",_weapon_rest_rotation+strike,sweep).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		_weapon_action.parallel().tween_property(_weapon_action_joint,"position",_weapon_rest_position+end_offset,sweep).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		# The blow lands: a camera kick.
		_weapon_action.tween_callback(func() -> void: _hit_feel.kick_weapon(7.5))
		_append_melee_recovery()

	else:
		var impulse := Vector3(12.0 if heavy else 7.0, 0.0, -2.5)
		_weapon_action.tween_property(_weapon_action_joint, "rotation_degrees", _weapon_rest_rotation + impulse, 0.025).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_weapon_action.tween_property(_weapon_action_joint, "rotation_degrees", _weapon_rest_rotation, 0.18 if heavy else 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if melee:
		_hit_feel.track_melee(weapon_id, _weapon_action, melee_points)
	else:
		_hit_feel.kick_weapon(5.5 if heavy else 3.2)
		if is_instance_valid(_weapon_recoil_detail):
			_weapon_recoil_time = RECOIL_DETAIL_LIFE
			_update_recoil_detail()
	if not melee and is_instance_valid(_weapon_flash):
		_weapon_flash_time = WeaponArt.flash_duration(weapon_id, heavy)
		_align_local_flash()
		_weapon_flash.show()

func _update_recoil_detail() -> void:
	var travel := float(_weapon_recoil_detail.get_meta("recoil_travel", 0.035))
	var rest: Vector3 = _weapon_recoil_detail.get_meta("recoil_rest", Vector3.ZERO)
	_weapon_recoil_detail.position = rest + Vector3.DOWN * travel * pow(_weapon_recoil_time / RECOIL_DETAIL_LIFE, 2.0)

func _append_melee_recovery() -> void:
	# Hold the contact pose a beat.
	_weapon_action.tween_interval(0.065)
	var recovery := 0.30
	_weapon_action.tween_property(_weapon_action_joint,"rotation_degrees",_weapon_rest_rotation,recovery).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_weapon_action.parallel().tween_property(_weapon_action_joint,"position",_weapon_rest_position,recovery).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func melee_points() -> PackedVector3Array:
	var probe_transform := _held_weapon.global_transform
	if _viewmodel_active() and is_instance_valid(_render_camera):
		# Everything the view adds to the displayed rig comes back out here, so
		# strikes keep the tuned geometry: the reach shift, the hammer's draw scale toward the eye,
		# and the hammer's lowered idle carry.
		var camera := _render_camera.global_transform.orthonormalized()
		var local := camera.affine_inverse() * probe_transform
		local.origin -= _applied_reach_shift + _applied_sway
		local = _viewmodel_display().affine_inverse() * local
		if _local_weapon_id == "hammer":
			local.origin -= HAMMER_IDLE_OFFSET * _hammer_idle_weight
		probe_transform = camera * local
	return probe_transform * _melee_probes

func melee_structure_contact(previous: PackedVector3Array, current: PackedVector3Array, heavy: bool) -> Dictionary:
	for key in _activity_objects:
		if not str(key).begins_with("structure-") or str(key).contains("-footing-"):
			continue
		var body: Node3D = _activity_objects[key]
		if body.global_position.distance_squared_to(marker.global_position) > 25:
			continue
		var contact := melee_body_contact(body, previous, current, 0.012 if heavy else 0.017)
		if not contact.is_empty():
			contact["structure_id"] = int(str(key).trim_prefix("structure-"))
			contact["material"] = "solid"
			contact["body"] = body
			return contact
	return {}

## The build laser's beam onto the blueprint the engineer is feeding
## (structure id, or -1 when the beam lets go). See build_beam.gd.
var _build_beam: Node3D
var _build_target := -1
func set_build_beam(structure_id: int) -> void:
	_build_target = structure_id

func pulse_build_beam() -> void:
	if is_instance_valid(_build_beam):
		_build_beam.pulse()

func _update_build_beam() -> void:
	var body: Node3D = _activity_objects.get("structure-%d" % _build_target) if _build_target >= 0 else null
	var lens_ready := is_instance_valid(_weapon_muzzle) and _weapon_muzzle.is_visible_in_tree() and not is_instance_valid(_weapon_swap)
	if body == null or not is_instance_valid(body) or _local_weapon_id != BUILD_TOOL or not lens_ready:
		if is_instance_valid(_build_beam):
			_build_beam.stop()
		return
	if not is_instance_valid(_build_beam):
		_build_beam = BuildBeam.new()
		_build_beam.name = "BuildBeam"
		add_child(_build_beam)
	var bounds := _world_bounds(body)
	var target := bounds.get_center()
	if is_instance_valid(_render_camera) and (first_person or third_person_view):
		# Land where the crosshair meets the blueprint, else on its middle.
		var eye := _render_camera.global_position
		var hit = bounds.grow(0.02).intersects_ray(eye, -_render_camera.global_basis.z)
		if hit != null:
			target = hit
	_build_beam.aim(_weapon_muzzle.global_position, target, bounds)

func _world_bounds(body: Node3D) -> AABB:
	var merged := AABB()
	var first := true
	for node in body.find_children("*", "VisualInstance3D", true, false):
		var part := node as VisualInstance3D
		if not part.is_visible_in_tree():
			continue
		var box := part.global_transform * _contact_box(part)
		merged = box if first else merged.merge(box)
		first = false
	return AABB(body.global_position, Vector3.ZERO) if first else merged

## Local bounds a blade can strike.  A batched prop's box is built once from
## its instances: the renderer's own MultiMesh bounds are not available
## everywhere (they read as empty without a GPU).
func _contact_box(part: VisualInstance3D) -> AABB:
	if not part is MultiMeshInstance3D:
		return part.get_aabb()
	if part.has_meta("contact_box"):
		return part.get_meta("contact_box")
	var batch := (part as MultiMeshInstance3D).multimesh
	var box := AABB()
	if batch != null and batch.mesh != null:
		var shape := batch.mesh.get_aabb()
		for index in batch.instance_count:
			var placed := batch.get_instance_transform(index) * shape
			box = placed if index == 0 else box.merge(placed)
	part.set_meta("contact_box", box)
	return box

func melee_body_contact(body: Node3D, previous: PackedVector3Array, current: PackedVector3Array, radius: float) -> Dictionary:
	if not is_instance_valid(body):
		return {}
	# Brick, grass and tree cells are batched voxel props (MultiMeshInstance3D);
	# searching only MeshInstance3D found no geometry there, so a blade could
	# never touch them even though a bullet breaks the same tile.
	var parts := body.find_children("*","MeshInstance3D",true,false) + body.find_children("*","MultiMeshInstance3D",true,false)
	if body is MeshInstance3D or body is MultiMeshInstance3D:
		parts.append(body)
	for part in parts:
		var local: Transform3D = part.global_transform.affine_inverse()
		var margin := local.basis.get_scale().abs() * radius
		var box: AABB = _contact_box(part)
		box = AABB(box.position-margin, box.size+margin*2)
		for i in current.size():
			var start := local * previous[i]
			var end := local * current[i]
			var point = box.intersects_segment(start, end)
			if point == null:
				if not box.has_point(end):
					continue
				point = end
			var normal := LocalCombatScript.impact_face(box, point, end - start)
			var face := box.get_support(normal)
			point += normal * (face - Vector3(point)).dot(normal)
			return {"point": part.global_transform * point, "normal": (local.basis.transposed() * normal).normalized()}
	return {}

func _align_local_flash() -> void:
	if first_person and is_instance_valid(_weapon_muzzle):
		var direction := _weapon_muzzle.global_position.direction_to(_sight_target())
		var up := Vector3.RIGHT if absf(direction.y) > .999 else Vector3.UP
		_weapon_flash.global_basis = Basis.looking_at(direction, up) * Basis(Vector3.RIGHT, -PI / 2) * Basis.from_scale(Vector3(1, 2, 1))

func _reset_weapon_action() -> void:
	if _hit_feel != null:
		_hit_feel.cancel_melee_trail()
	if is_instance_valid(_hammer_support):
		_hammer_support.position.y = _hammer_left_grip()
	if _weapon_action != null and _weapon_action.is_valid():
		_weapon_action.kill()
	if is_instance_valid(_weapon_action_joint):
		_weapon_action_joint.rotation_degrees = _weapon_rest_rotation
		_weapon_action_joint.position = _weapon_rest_position
	_weapon_action_joint = null

func set_local_climb(direction: int, facing: Vector2, duration := -1.0) -> void:
	_viewmodel_moving = false
	if duration > 0.0:
		marker.set_meta("climb_duration", duration)
	if facing != Vector2.ZERO:
		marker.set_meta("player_target_yaw", atan2(facing.x, facing.y))
	_set_player_animation(marker, false, direction)

func _wall_height() -> float:
	return FLAT_RELIEF_HEIGHT if _flat_terrain != null else ArenaTerrainScript.WALL_HEIGHT

## Forest trunks and crowns. Movement asks the view because the tile grid
## does not carry those volumes.
func tree_blocks(position: Vector2, body: float) -> bool:
	return _flat_terrain != null and _flat_terrain.has_method("tree_blocks") and _flat_terrain.tree_blocks(position, body)

func obstacle_top(tile: Vector2i) -> float:
	if tile.x < 0 or tile.x >= _map_width or tile.y < 0 or tile.y >= _map_height:
		return 0.0
	var index := tile.y * _map_width + tile.x
	if index < _terrain_tiles.length() and _terrain_tiles.unicode_at(index) == 49:
		return _wall_height()
	return float(_shop_wall_heights.get(tile, _activity_obstacle_heights.get(tile, _obstacle_heights.get(tile, 0.0))))

## An obstacle of `height` over `rect`, standing on the ground at its centre.
static func obstacle_box(rect: Rect2, height: float) -> AABB:
	var centre := rect.get_center()
	var base := ClientConfig.ground_at(centre.x, centre.y)
	return AABB(Vector3(rect.position.x, base, rect.position.y), Vector3(rect.size.x, height, rect.size.y))

func obstacle_footprint(tile: Vector2i) -> Rect2:
	return _activity_obstacle_footprints.get(tile, obstacle_footprints.get(tile, Rect2(Vector2(tile), Vector2.ONE)))

func activity_structure_height(id: String) -> float:
	var object := _activity_objects.get(id) as Node3D
	return float(object.get_meta("activity_height", 0.0)) if object != null else 0.0

func player_height() -> float:
	return CharacterArt.HEIGHT

func can_climb_height(height: float) -> bool:
	return height > 0.0 and (height <= player_height() or is_equal_approx(height, player_height()))

func set_camera(height: float, pitch_degrees: float, side: float, back: float) -> void:
	_camera_height = clampf(height, 0.2, 40.0)
	_camera_pitch = clampf(pitch_degrees, -85.0, 85.0)
	_camera_side = clampf(side, -30.0, 30.0)
	_camera_back = clampf(back, -30.0, 30.0)

func present_hits(reports: Array, impact_details := {}) -> int:
	if _hit_feel == null:
		return 0
	var scale: float = _hit_feel.shake_scale
	if _local_weapon_id in ["hammer"]:
		_hit_feel.shake_scale = scale * MELEE_HIT_SHAKE
	var dealt: int = _hit_feel.present(reports, self, first_person and not third_person_view, impact_details)
	_hit_feel.shake_scale = scale
	return dealt

func present_local_damage(damage: int, direction := Vector2.ZERO) -> void:
	_hit_feel.hurt(damage, direction)
	play_local_pose("hurt")

func play_local_pose(clip: String) -> void:
	if clip == "reload":
		_finish_weapon_swap()
	_play_player_action_animation(marker, clip)
	if clip == "reload" and _viewmodel_active() and is_instance_valid(_weapon_pivot):
		_reset_weapon_action()
		_weapon_action_joint = _weapon_pivot.get_parent() as Node3D
		_weapon_rest_position = _weapon_action_joint.position
		_weapon_rest_rotation = _weapon_action_joint.rotation_degrees
		_weapon_action = _reload_choreography(_local_weapon_id, _weapon_action_joint, _weapon_rest_position, _weapon_rest_rotation)

## First-person reload that lasts as long as the weapon's real reload and is
## built from readable beats: tilt in, magazine out, wait, magazine slammed home,
## charging handle or slide, settle.  Shotguns feed shells and pump; the
## gatling swaps a heavy box.  Each beat emits a cue for its sound.
func _reload_beat(tween: Tween, joint: Node3D, target_position: Vector3, target_rotation: Vector3, seconds: float, ease := Tween.EASE_IN_OUT, trans := Tween.TRANS_SINE) -> void:
	tween.tween_property(joint, "position", target_position, seconds).set_ease(ease).set_trans(trans)
	tween.parallel().tween_property(joint, "rotation_degrees", target_rotation, seconds).set_ease(ease).set_trans(trans)

func _reload_cue(tween: Tween, name: String) -> void:
	tween.tween_callback(func() -> void: reload_beat.emit(name))

func _reload_choreography(weapon: String, joint: Node3D, rest_position: Vector3, rest_rotation: Vector3) -> Tween:
	var profile: Vector2 = SoldierPose.RELOAD.get(weapon, Vector2(1, 1.0))
	var total := maxf(profile.y, 0.45)
	var family := "shell" if weapon in ["shotgun", "slug_shotgun"] else ("heavy" if weapon == "activity_heavy_gatling" else "magazine")
	var tilt := rest_rotation + (Vector3(26, -18, 42) if family != "heavy" else Vector3(14, -10, 22))
	var low := rest_position + (Vector3(0.0, -0.045, 0.03) if family != "heavy" else Vector3(0.02, -0.11, 0.05))
	var tween := create_tween()
	# Tilt the weapon toward the camera.
	_reload_beat(tween, joint, low, tilt, total * 0.12, Tween.EASE_OUT, Tween.TRANS_CUBIC)
	if family == "shell":
		var shells := clampi(int(profile.x), 1, 4)
		var feed := total * 0.62 / shells
		for shell in shells:
			_reload_cue(tween, "shell_insert")
			_reload_beat(tween, joint, low + Vector3(0, 0.018, -0.012), tilt + Vector3(-6, 0, 4), feed * 0.3, Tween.EASE_OUT, Tween.TRANS_QUAD)
			_reload_beat(tween, joint, low, tilt, feed * 0.7)
		_reload_beat(tween, joint, rest_position + Vector3(0, -0.01, 0), rest_rotation + Vector3(6, 0, 0), total * 0.1)
		_reload_cue(tween, "rack")
		_reload_beat(tween, joint, rest_position + Vector3(0, -0.012, 0.055), rest_rotation + Vector3(9, 0, -3), total * 0.06, Tween.EASE_OUT, Tween.TRANS_QUAD)
		_reload_beat(tween, joint, rest_position, rest_rotation, total * 0.10, Tween.EASE_OUT, Tween.TRANS_BACK)
		return tween
	# Magazine (or ammunition box) drops out with a downward jolt.
	_reload_cue(tween, "mag_out")
	_reload_beat(tween, joint, low + Vector3(0, -0.028, 0), tilt + Vector3(8, 0, 0), total * 0.06, Tween.EASE_OUT, Tween.TRANS_QUAD)
	_reload_beat(tween, joint, low, tilt, total * 0.08)
	# Hold while the fresh magazine comes up, with a slight hand drift.
	_reload_beat(tween, joint, low + Vector3(-0.006, 0.004, 0), tilt + Vector3(-2, 3, -3), total * 0.26)
	# Slam it home: a sharp upward kick that settles.
	_reload_cue(tween, "mag_in")
	_reload_beat(tween, joint, low + Vector3(0, 0.03, -0.01), tilt + Vector3(-12, 0, 2), total * 0.05, Tween.EASE_OUT, Tween.TRANS_QUAD)
	_reload_beat(tween, joint, low, tilt, total * 0.09, Tween.EASE_OUT, Tween.TRANS_BACK)
	# Rotate back toward the sights and work the action.
	_reload_beat(tween, joint, rest_position + Vector3(0, -0.015, 0.01), rest_rotation + Vector3(5, -4, 10), total * 0.12)
	if total >= 0.8:
		_reload_cue(tween, "rack")
		_reload_beat(tween, joint, rest_position + Vector3(0, -0.012, 0.05), rest_rotation + Vector3(8, -3, 6), total * 0.05, Tween.EASE_OUT, Tween.TRANS_QUAD)
	_reload_beat(tween, joint, rest_position, rest_rotation, total * 0.17, Tween.EASE_OUT, Tween.TRANS_BACK)
	return tween

func combat_feedback() -> Node:
	return _hit_feel


func visual_for_actor(id: String) -> Node3D:
	return _others.get(id, _activity_objects.get(id)) as Node3D


func _sync_render_camera() -> void:
	var camera := get_node_or_null("TEMPORARY_CAMERA") as Camera3D
	if camera == null or not is_inside_tree():
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	_reticle_frame = -1
	_bar_layout_frame = -1
	if _render_camera == null or not is_instance_valid(_render_camera):
		_render_camera = Camera3D.new()
		_render_camera.name = "HIT_FEEL_CAMERA"
		camera.add_child(_render_camera)
		_mark_follow_avatar_geometry()
	camera.current = false
	_render_camera.current = true
	_render_camera.projection = camera.projection
	_render_camera.fov = camera.fov
	_render_camera.near = camera.near
	_render_camera.far = camera.far
	_render_camera.keep_aspect = camera.keep_aspect
	var pixels := Vector2.ZERO
	if _hit_feel != null:
		pixels = _hit_feel.screen_offset()
	var height := viewport.get_visible_rect().size.y
	var meters := HitFeelScript.meters_per_pixel(_focus_distance, camera.fov, height)
	# Screen +x moves the picture right, so the render camera steps left.
	# Screen +y is down, so the render camera steps up.
	_render_camera.position = Vector3(-pixels.x, pixels.y, 0.0) * meters
	_render_camera.rotation = Vector3.ZERO
	_render_camera.set_cull_mask_value(FOLLOW_AVATAR_LAYER, true)
	if _top_down_active():
		_place_top_down_camera(pixels)
		return
	if first_person and third_person_view and mounted_id < 0:
		var orbit := Basis.IDENTITY
		if free_look:
			# Express the orbit in the aim camera's local space, with world-up yaw.
			var facing := Basis(Vector3.UP, PI + first_person_yaw + _orbit_angles.x) * Basis(Vector3.RIGHT, first_person_pitch + _orbit_angles.y)
			orbit = camera.global_basis.inverse() * facing
		var shake := _render_camera.position
		var requested := orbit * FOLLOW_CAMERA_OFFSET
		var offset := _presented_follow_offset(camera.global_transform, requested)
		_render_camera.position = offset + shake
		_render_camera.basis = orbit * Basis.looking_at(Vector3(0, 0, -8) - orbit.inverse() * offset)
		_render_camera.set_cull_mask_value(FOLLOW_AVATAR_LAYER, offset.length() >= FOLLOW_AVATAR_MIN_DISTANCE)

## Forward+ is the target renderer. The values set in build() are the GL
## Compatibility tuning and stay as the automatic fallback on GPUs without
## Vulkan/D3D12 (rendering_device/fallback_to_opengl3).
static func uses_forward_plus() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"

func _tune_for_renderer(env: Environment, sun: DirectionalLight3D, rim: DirectionalLight3D) -> void:
	if not uses_forward_plus():
		return
	# Screen-space occlusion grounds every voxel edge, prop and character
	# foot; indirect light then replaces much of the flat ambient fill.
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.2
	env.ssao_power = 1.7
	env.ssao_detail = 0.7
	env.ssao_horizon = 0.06
	env.ssao_light_affect = 0.12
	env.ssil_enabled = true
	env.ssil_radius = 3.5
	env.ssil_intensity = 0.75
	env.ambient_light_energy = 0.30
	# Only real emissive paint should bloom, not lit walls.
	env.glow_hdr_threshold = 0.85
	env.glow_intensity = 0.55
	env.glow_bloom = 0.06
	env.tonemap_exposure = 0.86
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	sun.shadow_blur = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	# The top-down camera sits 24 m up, so shadows must reach past it.
	sun.directional_shadow_max_distance = 64.0
	sun.light_angular_distance = 0.6
	rim.light_energy = 0.6

func _top_down_active() -> bool:
	return first_person and top_down_view and mounted_id < 0

## Enter or leave RTS mode. Entering keeps the picture where it is (the camera
## focus starts at the current top-down focus); leaving hands the camera back to
## the body. Only meaningful while the top-down camera is active.
func set_rts_mode(enabled: bool) -> void:
	enabled = enabled and _top_down_active()
	if enabled == rts_mode:
		return
	rts_mode = enabled
	_rts_focus = (marker.global_position + _top_down_lead) if enabled and marker != null else Vector3.INF
	if is_instance_valid(_top_down_marker):
		_top_down_marker.visible = not enabled and marker != null and marker.visible
	if not enabled:
		_top_down_cursor = Vector2(-1, -1)

## Ground point (y = 0 plane) under a real screen position, through the shown camera.
func rts_ground_point(screen: Vector2) -> Vector3:
	var camera := _render_camera if is_instance_valid(_render_camera) else get_viewport().get_camera_3d()
	return _ground_hit(camera.project_ray_origin(screen), camera.project_ray_normal(screen))

## Screen position of a world point through the shown camera; INF when behind it.
func world_to_screen(world: Vector3) -> Vector2:
	var camera := _render_camera if is_instance_valid(_render_camera) else get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(world):
		return Vector2.INF
	return camera.unproject_position(world)

## Slide the RTS camera so the picture moves by -pixels (pixels = how far the view
## should travel on screen: +x right, +y down), measured on the ground plane.
func pan_rts(pixels: Vector2) -> void:
	if not rts_mode or not _rts_focus.is_finite():
		return
	var center := get_viewport().get_visible_rect().size * 0.5
	var shift := rts_ground_point(center + pixels) - rts_ground_point(center)
	_set_rts_focus(_rts_focus + Vector3(shift.x, 0.0, shift.z))

## Center the RTS camera on a map tile coordinate (tile x -> world x, tile y -> world z).
func focus_rts_tile(tile: Vector2) -> void:
	if not rts_mode:
		return
	_set_rts_focus(Vector3(tile.x, _rts_focus.y if _rts_focus.is_finite() else 0.0, tile.y))

func rts_focus_tile() -> Vector2:
	return Vector2(_rts_focus.x, _rts_focus.z) if rts_mode and _rts_focus.is_finite() else Vector2(-1, -1)

func _set_rts_focus(point: Vector3) -> void:
	_rts_focus = Vector3(
		clampf(point.x, 0.0, float(maxi(1, _map_width))),
		point.y,
		clampf(point.z, 0.0, float(maxi(1, _map_height))),
	)

func _set_top_down_state(enabled: bool) -> void:
	top_down_view = enabled
	rts_mode = false
	_rts_focus = Vector3.INF
	_top_down_cursor = Vector2(-1, -1)
	_top_down_target = Vector3.INF
	_top_down_lead = Vector3.ZERO
	if _environment != null:
		# From 19 m up the street-level haze would grey out the whole map.
		_environment.fog_density = TOP_DOWN_FOG_DENSITY if enabled else WORLD_FOG_DENSITY
	if is_instance_valid(_top_down_marker):
		_top_down_marker.visible = false
	if not enabled:
		_fade_top_down_canopies(Vector3.INF)

## Leaned back top_down_tilt_deg from straight down (a slightly angled overhead, not
## isometric), at TOP_DOWN_HEIGHT above the focus; screen-up = world +Z so WASD keeps the
## same screen directions as the legacy overhead camera.
func _place_top_down_camera(pixels: Vector2) -> void:
	var viewport := get_viewport()
	var tilt := deg_to_rad(top_down_tilt_deg)
	var distance := TOP_DOWN_HEIGHT / cos(tilt)
	var meters := HitFeelScript.meters_per_pixel(distance, TOP_DOWN_FOV, viewport.get_visible_rect().size.y)
	var focus := _rts_focus if rts_mode and _rts_focus.is_finite() else marker.global_position + _top_down_lead
	var forward := Vector3(0.0, -cos(tilt), sin(tilt))
	var basis := Basis.looking_at(forward, Vector3.BACK)
	# Moving the picture by +pixels (right, down) steps the camera left and up
	# in its own screen plane.
	var shake := (-basis.x * pixels.x + basis.y * pixels.y) * meters
	_render_camera.fov = TOP_DOWN_FOV
	_render_camera.near = 0.5
	_render_camera.far = 120.0
	_render_camera.global_transform = Transform3D(
		basis,
		Vector3(focus.x, focus.y + TOP_DOWN_HEIGHT, focus.z - TOP_DOWN_HEIGHT * tan(tilt)) + shake,
	)
	_render_camera.set_cull_mask_value(FOLLOW_AVATAR_LAYER, true)
	_focus_distance = distance

func _update_top_down_aim() -> void:
	if marker == null or _render_camera == null or not is_instance_valid(_render_camera):
		return
	var bounds := get_viewport().get_visible_rect().size
	if _top_down_cursor.x < 0:
		_top_down_cursor = bounds * Vector2(0.5, 0.36)
	var origin := _render_camera.project_ray_origin(_top_down_cursor)
	var ray := _render_camera.project_ray_normal(_top_down_cursor)
	if ray.y > -0.0001:
		return
	var feet := marker.global_position
	var plane_y := feet.y + TOP_DOWN_AIM_HEIGHT
	var target := origin + ray * ((plane_y - origin.y) / ray.y)
	_top_down_target = target
	var flat := Vector2(target.x - feet.x, target.z - feet.z)
	if flat.length() > 0.35:
		first_person_yaw = atan2(flat.x, flat.y)
		# Aim at chest height but never steeper than a 6 m reach, so a shot at a
		# close cursor still carries on to targets standing behind it.
		var eye := (get_node("TEMPORARY_CAMERA") as Camera3D).global_position
		first_person_pitch = clampf(atan2(plane_y - eye.y, maxf(flat.length(), 6.0)), -0.5, 0.2)
		marker.set_meta("player_target_yaw", first_person_yaw)
		marker.rotation.y = first_person_yaw
	# Ease the lead so the cursor's world point (which depends on the camera)
	# settles instead of feeding back into a jitter.
	var lead := Vector3(flat.x, 0.0, flat.y) * TOP_DOWN_LOOK_AHEAD
	lead = lead.limit_length(TOP_DOWN_LOOK_AHEAD_MAX)
	_top_down_lead = _top_down_lead.lerp(lead, clampf(get_process_delta_time() * 4.0, 0.0, 1.0))
	_update_top_down_marker(feet, flat)
	_fade_top_down_canopies(feet)

func _update_top_down_marker(feet: Vector3, flat: Vector2) -> void:
	if not is_instance_valid(_top_down_marker):
		_top_down_marker = _build_top_down_marker()
		add_child(_top_down_marker)
	_top_down_marker.visible = marker.visible
	_top_down_marker.global_position = Vector3(feet.x, feet.y + 0.035, feet.z)
	_top_down_marker.rotation = Vector3(0.0, first_person_yaw, 0.0)
	var beam := _top_down_marker.get_node("AimBeam") as MeshInstance3D
	var reach := clampf(flat.length() - 0.55, 0.0, 7.0)
	beam.visible = reach > 0.2
	beam.scale = Vector3(1.0, 1.0, maxf(reach, 0.01))
	beam.position = Vector3(0.0, 0.0, 0.55 + reach * 0.5)

## Team ring under the feet, a chevron for facing and a fading aim beam, all
## unshaded so they read on every ground material from straight above.
func _build_top_down_marker() -> Node3D:
	var root := Node3D.new()
	root.name = "TopDownMarker"
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(0.22, 0.91, 0.96, 0.85)
	glow.no_depth_test = false
	glow.render_priority = 1
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.40
	torus.outer_radius = 0.48
	torus.rings = 32
	torus.ring_segments = 6
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.08, 1.0)
	ring.material_override = glow
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var chevron := MeshInstance3D.new()
	var tip := PrismMesh.new()
	tip.size = Vector3(0.34, 0.26, 0.02)
	chevron.mesh = tip
	chevron.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	chevron.position = Vector3(0.0, 0.0, 0.62)
	chevron.material_override = glow
	chevron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(chevron)
	var beam_material := glow.duplicate() as StandardMaterial3D
	beam_material.albedo_color = Color(0.22, 0.91, 0.96, 0.28)
	var beam := MeshInstance3D.new()
	beam.name = "AimBeam"
	var strip := BoxMesh.new()
	strip.size = Vector3(0.05, 0.01, 1.0)
	beam.mesh = strip
	beam.material_override = beam_material
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	return root

## From 24 m up a character is ~30 px tall, so in top-down every other player
## and every monster gets a ground ring in the same side colour its health bar
## uses (one rule, two readouts). Hostiles also carry four outward ticks, so
## the threat reads by shape as well as colour. Players get a facing notch.
## Visual only: no gameplay, hit or network state is read or changed here.
const TD_RING_PLAYER := 0.46
const TD_RING_MONSTER := {"dog": 0.62, "flying": 0.72, "heavy": 1.15}
const TD_RING_CEASEFIRE := Color(0.92, 0.94, 1.0)
var _top_down_rings := {}
var _top_down_ring_root: Node3D

func _update_top_down_rings() -> void:
	var active := _top_down_active() and marker != null and marker.visible
	if not active:
		if is_instance_valid(_top_down_ring_root) and _top_down_ring_root.visible:
			_top_down_ring_root.hide()
		return
	if not is_instance_valid(_top_down_ring_root):
		_top_down_ring_root = Node3D.new()
		_top_down_ring_root.name = "TopDownRings"
		add_child(_top_down_ring_root)
		_top_down_rings.clear()
	_top_down_ring_root.show()
	var seen := {}
	for entry in top_down_ring_targets():
		var id := str(entry.id)
		seen[id] = true
		var ring := _top_down_rings.get(id) as Node3D
		if not is_instance_valid(ring) or ring.get_meta("ring_shape", "") != entry.shape:
			if is_instance_valid(ring):
				ring.queue_free()
			ring = _build_top_down_ring(float(entry.radius), bool(entry.hostile), bool(entry.facing))
			ring.set_meta("ring_shape", entry.shape)
			_top_down_ring_root.add_child(ring)
			_top_down_rings[id] = ring
		_tint_top_down_ring(ring, entry.color)
		ring.global_position = entry.at
		ring.rotation = Vector3(0.0, float(entry.yaw), 0.0)
	for id in _top_down_rings.keys():
		if not seen.has(id):
			var stale := _top_down_rings[id] as Node3D
			if is_instance_valid(stale):
				stale.queue_free()
			_top_down_rings.erase(id)

## Everyone who should wear a top-down ring this frame, with side colour and
## shape. Public so checks can verify the side rules without rendering.
func top_down_ring_targets() -> Array:
	var targets: Array = []
	var phase := str(_bar_activity.get("phase", ""))
	var ceasefire := phase == "globalCeasefire"
	var viewer_is_guardian := _bar_is_guardian(_bar_viewer_id)
	# Outside an activity (and in free-for-all) every other player is a rival.
	var activity_teams := not _bar_activity.is_empty() and phase != "freeForAll"
	for actor_id: String in _others:
		var node := _others[actor_id] as Node3D
		if not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		var record: Dictionary = _bar_actors.get(actor_id, {})
		if record.has("hp") and int(record.hp) <= 0:
			continue
		var color := _bar_player_color(actor_id, viewer_is_guardian) if activity_teams else BAR_ENEMY
		var hostile := color == BAR_ENEMY
		if ceasefire:
			color = TD_RING_CEASEFIRE
			hostile = false
		var feet := node.global_position - Vector3.UP * float(node.get_meta("ground_offset", 0.0))
		targets.append({"id": actor_id, "kind": "player", "at": feet + Vector3.UP * 0.03, "radius": TD_RING_PLAYER,
			"color": color, "hostile": hostile, "facing": true, "yaw": node.global_rotation.y,
			"shape": "p%d" % int(hostile)})
	for monster in _bar_activity.get("monsters", []):
		if int(monster.get("hp", 0)) <= 0:
			continue
		var id := "monster-%d" % int(monster.get("id", -1))
		var node := _activity_objects.get(id) as Node3D
		if not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		var kind := str(monster.get("kind", "dog"))
		var color := _bar_monster_color(kind, viewer_is_guardian)
		var hostile := color == BAR_ENEMY and not ceasefire
		if ceasefire:
			color = TD_RING_CEASEFIRE
		var at := node.global_position
		# Flyers hover; their ring marks the ground under them, like a shadow.
		at.y = ClientConfig.ground_at(at.x, at.z) + 0.03
		var radius := float(TD_RING_MONSTER.get(kind, 0.62))
		targets.append({"id": id, "kind": kind, "at": at, "radius": radius, "color": color,
			"hostile": hostile, "facing": false, "yaw": 0.0, "shape": "m%.2f%d" % [radius, int(hostile)]})
	return targets

func _build_top_down_ring(radius: float, hostile: bool, facing: bool) -> Node3D:
	var root := Node3D.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.render_priority = 1
	root.set_meta("ring_material", glow)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.07
	torus.outer_radius = radius
	torus.rings = 32
	torus.ring_segments = 6
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.08, 1.0)
	root.add_child(ring)
	var parts: Array[MeshInstance3D] = [ring]
	if hostile:
		for i in 4:
			var tick := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.07, 0.01, 0.18)
			tick.mesh = box
			var angle := PI * 0.25 + i * PI * 0.5
			tick.position = Vector3(sin(angle), 0.0, cos(angle)) * (radius + 0.1)
			tick.rotation.y = angle
			root.add_child(tick)
			parts.append(tick)
	if facing:
		var notch := MeshInstance3D.new()
		var tip := PrismMesh.new()
		tip.size = Vector3(0.22, 0.16, 0.02)
		notch.mesh = tip
		notch.rotation = Vector3(PI / 2.0, 0.0, 0.0)
		notch.position = Vector3(0.0, 0.0, radius + 0.1)
		root.add_child(notch)
		parts.append(notch)
	for part in parts:
		part.material_override = glow
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root

func _tint_top_down_ring(ring: Node3D, color: Color) -> void:
	var glow := ring.get_meta("ring_material") as StandardMaterial3D
	var tint := Color(color.r, color.g, color.b, 0.85)
	if glow.albedo_color != tint:
		glow.albedo_color = tint

var _faded_canopies: Array[Node3D] = []
const CANOPY_FADE_RADIUS := 2.4
const CANOPY_FADE := 0.62
const SHIP_FADE := 0.55

## Tree crowns and the lander are taller than anyone on foot; from directly
## above they would hide whoever stands under them. Crowns near the local
## player, other players or monsters turn see-through, and so does the
## lander while anyone stands under its hull. Only nodes whose state changes
## are touched, so a still scene costs nothing per frame.
func _fade_top_down_canopies(feet: Vector3) -> void:
	var wanted: Array[Node3D] = []
	if feet.is_finite():
		var points := top_down_occluded_points(feet)
		# The camera leans back toward -Z, so cover in the way stands a little south of
		# each point, at its crown height along the line of sight.
		var lean := TOP_DOWN_COVER_HEIGHT * tan(deg_to_rad(top_down_tilt_deg))
		if lean > 0.01:
			for i in points.size():
				points.append(points[i] - Vector2(0.0, lean))
		for id in _cells:
			var cell := _cells[id] as Node3D
			if cell == null or str(cell.get_meta("cell_kind", "")) != "tree":
				continue
			for point: Vector2 in points:
				if Vector2(cell.position.x, cell.position.z).distance_to(point) < CANOPY_FADE_RADIUS:
					wanted.append(cell)
					break
		var ship := _activity_objects.get("ship") as Node3D
		if is_instance_valid(ship) and _lander_camera_box.has_volume():
			var hull := Rect2(Vector2(_lander_camera_box.position.x, _lander_camera_box.position.z),
				Vector2(_lander_camera_box.size.x, _lander_camera_box.size.z)).grow(0.6)
			for point: Vector2 in points:
				if hull.has_point(point):
					wanted.append(ship)
					break
	for node in _faded_canopies:
		if is_instance_valid(node) and not wanted.has(node):
			_set_cell_transparency(node, 0.0)
	for node in wanted:
		if not _faded_canopies.has(node):
			_set_cell_transparency(node, SHIP_FADE if node == _activity_objects.get("ship") else CANOPY_FADE)
	_faded_canopies = wanted

## Ground positions (x, z) that tall cover must not hide in top-down: the
## local player, every other visible player and every live monster.
func top_down_occluded_points(feet: Vector3) -> Array[Vector2]:
	var points: Array[Vector2] = [Vector2(feet.x, feet.z)]
	for actor in _others.values():
		var node := actor as Node3D
		if is_instance_valid(node) and node.is_visible_in_tree():
			points.append(Vector2(node.global_position.x, node.global_position.z))
	for id in _activity_objects:
		if str(id).begins_with("monster-"):
			var monster := _activity_objects[id] as Node3D
			if is_instance_valid(monster) and monster.is_visible_in_tree():
				points.append(Vector2(monster.global_position.x, monster.global_position.z))
	return points

func _set_cell_transparency(cell: Node3D, amount: float) -> void:
	for item in cell.find_children("*", "GeometryInstance3D", true, false):
		(item as GeometryInstance3D).transparency = amount

func _mark_follow_avatar_geometry() -> void:
	for item in marker.find_children("*", "GeometryInstance3D", true, false):
		var geometry := item as GeometryInstance3D
		geometry.layers = 1 << (FOLLOW_AVATAR_LAYER - 1)

## Shoulder offset that stays far enough from the eye to see the character.
## A boom that would end inside the head is replaced by a raised or sideways
## one that still clears the wall. Recovery back to the natural offset is
## eased; the push itself is immediate.
func _presented_follow_offset(camera_transform: Transform3D, requested: Vector3) -> Vector3:
	return _ease_follow_offset(_resolve_follow_offset(camera_transform, requested), requested)

func _resolve_follow_offset(camera_transform: Transform3D, requested: Vector3) -> Vector3:
	var clear := _follow_camera_fraction(camera_transform, requested)
	var reach := maxf(requested.length(), 0.001)
	if clear * reach >= FOLLOW_MIN_DISTANCE:
		return requested * clear
	var up := camera_transform.basis.inverse() * Vector3.UP
	var side := Vector3(1.0 if requested.x >= 0.0 else -1.0, 0.0, 0.0)
	var best := up * FOLLOW_MIN_DISTANCE
	var best_score := -100.0
	for back_i in 4:
		var back := 1.0 - float(back_i) * 0.24
		for lift_i in 4:
			var lift := float(lift_i) * 0.8
			for slide_i in 3:
				var slide := float(slide_i) * 0.75
				var candidate := requested * back + up * lift + side * slide
				if candidate.length() < FOLLOW_MIN_DISTANCE:
					continue
				var fraction := _follow_camera_fraction(camera_transform, candidate)
				if fraction * candidate.length() < FOLLOW_MIN_DISTANCE - 0.05:
					continue
				var score := fraction - 0.045 * lift - 0.03 * slide - 0.08 * (1.0 - back)
				if score > best_score:
					best_score = score
					best = candidate * fraction
	if best_score < -10.0:
		var overhead := up * (FOLLOW_MIN_DISTANCE + 0.35) + requested.normalized() * 0.45
		var overhead_clear := _follow_camera_fraction(camera_transform, overhead)
		if overhead_clear * overhead.length() >= FOLLOW_MIN_DISTANCE - 0.05:
			return overhead * overhead_clear
		return up * FOLLOW_MIN_DISTANCE
	return best

func _ease_follow_offset(target: Vector3, natural: Vector3) -> Vector3:
	var frame := Engine.get_process_frames()
	var advance := frame != _follow_ease_frame
	if advance:
		_follow_ease_frame = frame
	if not _follow_shown.is_finite():
		_follow_shown = target
		return _follow_shown
	# Opening the boom (or putting it back on the shoulder) eases. Closing it,
	# or lifting it off a wall, happens on this frame. A second update in the
	# same frame follows the new target without spending the recover time twice.
	var opening := target.distance_squared_to(natural) + 0.0015 < _follow_shown.distance_squared_to(natural)
	if not opening:
		_follow_shown = target
		_follow_recovering = false
		return _follow_shown
	if not _follow_recovering:
		_follow_recovering = true
		_follow_recover_from = _follow_shown
		_follow_recover_age = 0.0
	if advance:
		_follow_recover_age = minf(_follow_recover_age + minf(get_process_delta_time(), 0.05), FOLLOW_RECOVER_SEC)
	var u := _follow_recover_age / FOLLOW_RECOVER_SEC
	var eased := 1.0 - pow(1.0 - u, 3.0)
	_follow_shown = _follow_recover_from.lerp(target, eased)
	if u >= 1.0:
		_follow_shown = target
		_follow_recovering = false
	return _follow_shown

func _follow_camera_fraction(camera_transform: Transform3D, requested: Vector3) -> float:
	var eye := camera_transform.origin
	var goal := camera_transform * requested
	var fraction := 1.0
	var range_min := Vector2(minf(eye.x, goal.x), minf(eye.z, goal.z)) - Vector2.ONE * FOLLOW_CAMERA_MARGIN
	var range_max := Vector2(maxf(eye.x, goal.x), maxf(eye.z, goal.z)) + Vector2.ONE * FOLLOW_CAMERA_MARGIN
	# Use the full cells here, matching the conservative shoulder camera boundary.
	for z in range(floori(range_min.y), floori(range_max.y) + 1):
		for x in range(floori(range_min.x), floori(range_max.x) + 1):
			var height := obstacle_top(Vector2i(x, z))
			if height > 0.0:
				var box := obstacle_box(Rect2(x, z, 1.0, 1.0), height)
				fraction = minf(fraction, _camera_box_fraction(box.grow(FOLLOW_CAMERA_MARGIN), eye, goal))
	# On rolling ground, pull in before the boom dips into a rising slope.
	for k in (range(1, 9) if ClientConfig.has_ground() else []):
		var probe := eye.lerp(goal, float(k) / 8.0)
		if probe.y < ClientConfig.ground_at(probe.x, probe.z) + FOLLOW_CAMERA_MARGIN:
			fraction = minf(fraction, float(k - 1) / 8.0)
			break
	if _lander_camera_parts.is_empty() or not is_instance_valid(_activity_objects.get("ship")):
		return fraction
	var sight_gate := camera_transform * Vector3(0, 0, -2.0)
	if not _lander_camera_box.has_point(eye) and _lander_camera_box.intersects_segment(goal, sight_gate) == null:
		return fraction
	for box in _lander_camera_parts:
		fraction = minf(fraction, _camera_box_fraction(box, eye, goal))
	if free_look or _lander_clips_camera(eye, sight_gate):
		return fraction
	# A landing leg can hide the crosshair even when the boom itself passes clear.
	# Keep the aim eye's nearby sight line available by retracting along that same boom.
	while fraction > 0.001 and _lander_clips_camera(eye.lerp(goal, fraction), sight_gate):
		fraction *= 0.68
	return fraction

func _camera_box_fraction(box: AABB, eye: Vector3, goal: Vector3) -> float:
	if box.has_point(eye):
		return 0.0
	var contact = box.intersects_segment(eye, goal)
	if contact == null:
		return 1.0
	return maxf(0.0, (eye.distance_to(contact) - 0.025) / eye.distance_to(goal))

func _lander_clips_camera(from: Vector3, to: Vector3) -> bool:
	for box in _lander_camera_parts:
		if box.has_point(from) or box.intersects_segment(from, to) != null:
			return true
	return false

## Compass bearing (0 = north = -Z, clockwise) of where the body faces.
func facing_bearing() -> float:
	return fposmod(rad_to_deg(atan2(sin(first_person_yaw), -cos(first_person_yaw))), 360.0)

func reticle_position(center: Vector2) -> Vector2:
	if _top_down_active():
		return _top_down_cursor if _top_down_cursor.x >= 0 else center
	if not third_person_view or mounted_id >= 0:
		return center
	var frame := Engine.get_process_frames()
	if _reticle_frame != frame:
		_reticle_frame = frame
		var target := _sight_target()
		_reticle_screen_point = Vector2.INF if _render_camera.is_position_behind(target) else _render_camera.unproject_position(target)
	return _reticle_screen_point if _reticle_screen_point.is_finite() else center


func _aim(world_point: Vector3) -> void:
	var camera := get_node("TEMPORARY_CAMERA") as Camera3D
	if mounted_id >= 0:
		if is_instance_valid(_ciws_hinge):
			_pose_turret(_ciws_body, "closeDefenseGun", mounted_look)
			mounted_eye = _ciws_hinge.to_global(Vector3(0.30, 0.19, 0.0))
		camera.position = mounted_eye
		camera.rotation = Vector3(mounted_look.y, mounted_center_yaw + mounted_look.x, 0)
		_sync_render_camera()
		return
	if first_person:
		camera.near = 0.03
		marker.position = _first_person_anchor
		# Keep the established eye height fixed; character pose is visual only.
		camera.position = _first_person_anchor + Vector3(0, _player_bounds.position.y + player_height() * 0.9, 0)
		# Sit just ahead of the head, like a first-person voxel camera. This is
		# presentation-only and deliberately does not affect the player position.
		var look_forward := Vector2(0.0, 1.0).rotated(-first_person_yaw)
		camera.global_position += Vector3(look_forward.x, 0.0, look_forward.y) * FIRST_PERSON_CAMERA_FORWARD
		# Looking down, lean the eye out over the chest so the player sees their
		# own torso, belt and legs instead of into the trimmed neck opening.
		var look_down := smoothstep(0.35, 1.45, -first_person_pitch)
		var head_eye := _full_body_eye(look_forward)
		if head_eye.is_finite():
			# Follow the rendered head so the view matches where the body is,
			# with the height smoothed so a gait bob does not shake the view.
			# Attacks and landings move the head a lot; the view only follows a
			# damped, capped share of that so a hammer swing never lurches the screen.
			var fixed_eye := camera.global_position
			var drift := head_eye - fixed_eye
			var flat := Vector2(drift.x, drift.z).limit_length(FIRST_PERSON_BODY_HOLD_DRIFT if first_person_body_hold else FIRST_PERSON_HEAD_DRIFT)
			var target := Vector3(fixed_eye.x + flat.x, head_eye.y, fixed_eye.z + flat.y)
			if _eye_height_frame != Engine.get_process_frames():
				_eye_height_frame = Engine.get_process_frames()
				# Height relative to the anchor's eye, so climbing or falling is followed at once.
				var want := Vector3(flat.x, target.y - fixed_eye.y, flat.y)
				if _eye_height_smoothed < 0.0 or not _eye_follow.is_finite():
					_eye_follow_slack = want
					_eye_follow_stage = want
					_eye_follow = want
				var beyond := want - _eye_follow_slack
				_eye_follow_slack += beyond - beyond.clamp(-Vector3.ONE * EYE_FOLLOW_SLACK, Vector3.ONE * EYE_FOLLOW_SLACK)
				var k := 1.0 - exp(-get_process_delta_time() / EYE_FOLLOW_TAU)
				_eye_follow_stage = _eye_follow_stage.lerp(_eye_follow_slack, k)
				_eye_follow = _eye_follow.lerp(_eye_follow_stage, k)
				_eye_height_smoothed = fixed_eye.y + _eye_follow.y
				_eye_offset_smoothed = Vector2(_eye_follow.x, _eye_follow.z)
			camera.global_position = Vector3(fixed_eye.x + _eye_offset_smoothed.x, _eye_height_smoothed, fixed_eye.z + _eye_offset_smoothed.y)
			_eye_bob = camera.global_position - fixed_eye
		camera.global_position += Vector3(look_forward.x, 0.0, look_forward.y) * FIRST_PERSON_LOOK_DOWN_LEAN * look_down
		camera.rotation = Vector3(first_person_pitch, PI + first_person_yaw, 0)
		_focus_distance = 8.0
		_sync_render_camera()
		return
	camera.near = 0.05
	# Positive X places the camera on the avatar's right shoulder. Positive
	# back offset sits the camera behind the avatar, toward -tile y.
	camera.position = world_point + Vector3(_camera_side, _camera_height, -_camera_back)
	if ClientConfig.has_ground():
		camera.position.y = maxf(camera.position.y, ClientConfig.ground_at(camera.position.x, camera.position.z) + 0.5)
	var flat := Vector2(-_camera_side, CAMERA_LOOK_AHEAD + _camera_back).length()
	var look_y := _camera_height + tan(deg_to_rad(_camera_pitch)) * maxf(flat, 0.05)
	var target := world_point + Vector3(0.0, look_y, CAMERA_LOOK_AHEAD)
	if camera.position.distance_squared_to(target) < 0.0004:
		target.y += 0.2
	camera.look_at(target, Vector3.UP)
	_focus_distance = maxf(camera.global_position.distance_to(target), 0.2)
	_sync_render_camera()

func show_shops(rows: Array) -> void:
	_bar_layout_frame = -1
	for row in rows:
		var id := str(row.get("id", ""))
		if _shops_shown.has(id):
			continue
		_shops_shown[id] = true
		_build_shop(row)

func _build_shop(shop: Dictionary) -> void:
	var origin_x := int(shop.get("x", 0))
	var origin_y := int(shop.get("y", 0))
	var w := int(shop.get("w", 1))
	var h := int(shop.get("h", 1))
	var doors := {}
	for door in shop.get("doors", []):
		doors[Vector2i(int(door.get("x", 0)), int(door.get("y", 0)))] = true
	# The rim's height is still the shop_wall model's normalized height (what
	# collision and blueprint surfaces used before); only the look changed.
	var probe := _model_or_box(["shop_wall"], 1.0, Vector3(1.0, 1.7, 1.0), Color(0.55, 0.36, 0.22))
	var wall_height := _models.model_bounds(probe).size.y
	probe.free()
	for y in h:
		for x in w:
			var tile := Vector2i(origin_x + x, origin_y + y)
			var rim := x == 0 or y == 0 or x == w - 1 or y == h - 1
			if rim and not doors.has(tile):
				_shop_wall_heights[tile] = wall_height
	add_child(ShopRailingScript.new().build(Vector2i(origin_x, origin_y), w, h, doors, wall_height))
	var plaza := MarketPlazaScript.new()
	plaza.position = Vector3(origin_x, 0, origin_y)
	add_child(plaza)
	plaza.build(shop)

func show_merchants(rows: Array) -> void:
	var keep := {}
	for row in rows:
		var id := int(row.id)
		if id < 0 or id >= MarketPlazaScript.NAME_KEYS.size():
			continue
		keep[id] = true
		if not _merchants.has(id):
			var merchant := MarketPlazaScript.build_merchant(id, _models)
			add_child(merchant)
			_merchants[id] = merchant
		(_merchants[id] as Node3D).position = Vector3(float(row.x), 0, float(row.y))
	for id in _merchants.keys():
		if not keep.has(id):
			(_merchants[id] as Node3D).hide()
			(_merchants[id] as Node3D).queue_free()
			_merchants.erase(id)

func show_cells(rows: Array) -> void:
	_bar_layout_frame = -1
	var keep := {}
	for cell in rows:
		var id := "%s,%s" % [int(cell.get("x", 0)), int(cell.get("y", 0))]
		keep[id] = true
		if not _cells.has(id):
			var kind := str(cell.get("kind", ""))
			var mesh: Node3D
			if kind == "brick" or kind == "tree" or kind == "grass":
				var prop := ArenaTerrainScript.new()
				prop.build_prop(kind)
				_models.apply_dimensions(prop, "cell_" + kind, 0.86)
				mesh = prop
			else:
				mesh = _model_or_box(["cell_" + kind], 0.86, Vector3(0.86, 0.7, 0.86), _cell_color(kind))
			add_child(mesh)
			mesh.set_meta("cell_kind", kind)
			_cells[id] = mesh
			mesh.set_meta("contact_material", LocalCombatScript.CELL_MATERIALS.get(kind, "solid"))
			if kind in ["crate", "brick", "grass", "iron", "tree"]:
				var bounds := _models.model_bounds(mesh)
				var tile := Vector2i(int(cell.x), int(cell.y))
				_obstacle_heights[tile] = bounds.size.y
				var origin := Vector2(tile) + Vector2(0.5, 0.5) + Vector2(bounds.position.x, bounds.position.z)
				obstacle_footprints[tile] = Rect2(origin, Vector2(bounds.size.x, bounds.size.z))
				mesh.set_meta("ground_offset", -bounds.position.y)
		var tx := float(cell.get("x", 0)) + 0.5
		var ty := float(cell.get("y", 0)) + 0.5
		var cell_mesh := _cells[id] as Node3D
		var ground := ClientConfig.tile_to_world(tx, ty)
		cell_mesh.position = ground + Vector3.UP * float(cell_mesh.get_meta("ground_offset", 0.4))
		_ground_contact(cell_mesh, ground)
	for id in _cells.keys():
		if not keep.has(str(id)):
			var mesh := _cells[id] as Node3D
			var tile := Vector2i(floori(mesh.position.x), floori(mesh.position.z))
			mesh.queue_free()
			_cells.erase(id)
			_obstacle_heights.erase(tile)
			obstacle_footprints.erase(tile)
	_prune_contacts()

## Soft square contact shadows under map cells (crate, brick, tree...) and
## built activity structures, so props sit on the ground in every renderer and
## from straight above, where the sun shadow falls to one side.
## They live in their own container, not under the prop: hit flashes, fades
## and the break-apart effect walk a prop's meshes and must never pick up a
## shadow quad. Each shadow is keyed by its owner and pruned once the owner
## is gone.
const CONTACT_SIZE := 1.45
var _contact_material: StandardMaterial3D
var _contact_root: Node3D
var _contacts := {}

func _ground_contact(owner: Node3D, ground: Vector3, footprint := 1.0) -> void:
	if not is_instance_valid(_contact_root):
		_contact_root = Node3D.new()
		_contact_root.name = "ContactShadows"
		add_child(_contact_root)
		_contacts.clear()
	var key := owner.get_instance_id()
	var contact := _contacts.get(key) as MeshInstance3D
	if not is_instance_valid(contact):
		if _contact_material == null:
			var fade := Gradient.new()
			fade.set_color(0, Color(0, 0, 0, 0.55))
			fade.set_color(1, Color(0, 0, 0, 0.0))
			fade.set_offset(0, 0.45)
			var texture := GradientTexture2D.new()
			texture.gradient = fade
			texture.fill = GradientTexture2D.FILL_SQUARE
			texture.fill_from = Vector2(0.5, 0.5)
			texture.fill_to = Vector2(1.0, 0.5)
			texture.width = 64
			texture.height = 64
			_contact_material = StandardMaterial3D.new()
			_contact_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_contact_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_contact_material.albedo_texture = texture
			_contact_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		contact = MeshInstance3D.new()
		contact.name = "Contact_%d" % key
		var quad := PlaneMesh.new()
		quad.size = Vector2.ONE * CONTACT_SIZE
		contact.mesh = quad
		contact.material_override = _contact_material
		contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_contact_root.add_child(contact)
		_contacts[key] = contact
	var basis := Basis.from_scale(Vector3(footprint, 1.0, footprint))
	if ClientConfig.has_ground():
		var gx := ClientConfig.ground_at(ground.x + 0.5, ground.z) - ClientConfig.ground_at(ground.x - 0.5, ground.z)
		var gz := ClientConfig.ground_at(ground.x, ground.z + 0.5) - ClientConfig.ground_at(ground.x, ground.z - 0.5)
		basis = Basis(Quaternion(Vector3.UP, Vector3(-gx, 1.0, -gz).normalized())) * basis
	contact.transform = Transform3D(basis, ground + Vector3.UP * 0.02)

func _drop_contact(owner: Node3D) -> void:
	var contact := _contacts.get(owner.get_instance_id()) as Node
	if is_instance_valid(contact):
		contact.queue_free()
	_contacts.erase(owner.get_instance_id())

## Drop shadows whose owner was freed or is on its way out.
func _prune_contacts() -> void:
	for key in _contacts.keys():
		var owner := instance_from_id(key) as Node
		if owner == null or owner.is_queued_for_deletion():
			var contact := _contacts[key] as Node
			if is_instance_valid(contact):
				contact.queue_free()
			_contacts.erase(key)

## Contact shadow for the node now standing for this owner, for checks.
func contact_shadow_for(owner: Node3D) -> MeshInstance3D:
	return _contacts.get(owner.get_instance_id()) as MeshInstance3D

func show_bombs(rows: Array) -> void:
	var keep := {}
	for bomb in rows:
		var id := str(bomb.get("id", ""))
		keep[id] = true
		if not _bombs.has(id):
			var radius := float(bomb.get("radius", 1.0))
			var mesh := _models.instantiate_any(["bomb"], radius * 2.0)
			if mesh == null:
				mesh = MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = radius
				cyl.bottom_radius = radius
				cyl.height = 0.12
				(mesh as MeshInstance3D).mesh = cyl
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(0.85, 0.25, 0.2, 0.35)
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				(mesh as MeshInstance3D).material_override = mat
			add_child(mesh)
			_bombs[id] = mesh
		(_bombs[id] as Node3D).position = ClientConfig.tile_to_world(float(bomb.get("x", 0)), float(bomb.get("y", 0))) + Vector3.UP * 0.2
	for id in _bombs.keys():
		if not keep.has(str(id)):
			# Leaving the visible list is not proof of detonation.
			if bomb_leave_presents_burst():
				push_warning("Bomb leave cannot invent a blast.")
			(_bombs[id] as Node).queue_free()
			_bombs.erase(id)

func set_selected_monsters(ids: Array) -> void:
	_bar_layout_frame = -1
	_selected_monsters.clear()
	for id in ids:
		_selected_monsters[int(id)] = true

func set_health_roster(viewer_id: String, viewer_hp: int, actors: Dictionary, activity: Dictionary) -> void:
	_bar_layout_frame = -1
	_bar_viewer_id = viewer_id
	_bar_viewer_hp = viewer_hp
	_bar_actors = actors
	_bar_activity = activity

func set_health_bars_suppressed(suppressed: bool) -> void:
	if _bar_suppressed != suppressed:
		_bar_suppressed = suppressed
		_bar_layout_frame = -1

func health_bar_layout() -> Array[Dictionary]:
	var frame := Engine.get_process_frames()
	if frame != _bar_layout_frame:
		_bar_layout_frame = frame
		_bar_layout.clear()
		var bars := health_bars()
		var camera := get_viewport().get_camera_3d()
		if camera != null and not bars.is_empty():
			var viewport := get_viewport().get_visible_rect()
			var focus := viewport.get_center()
			if not free_look:
				focus = reticle_position(focus)
			_bar_layout = HealthBarsScript.project_layout(camera, viewport, bars, _health_bar_sight.bind(camera.global_position, _visual_cover()), focus)
	return _bar_layout

func combat_target_clear(id: String, head: Vector3, torso: Vector3, eye: Vector3) -> bool:
	return _health_bar_sight({"kind": id, "world": head, "body": torso}, eye, _visual_cover())

func _visual_cover() -> Dictionary:
	var frame := Engine.get_process_frames()
	if _combat_cover_frame != frame:
		_combat_cover_frame = frame
		var cover := loot_cover()
		for id in ["guardian-portal-flying", "guardian-portal-dog", "guardian-portal-heavy"]:
			var portal := _activity_objects.get(id) as Node3D
			if is_instance_valid(portal) and portal.has_meta("bar_cover"):
				var bounds: AABB = portal.get_meta("bar_cover")
				bounds.position += portal.global_position
				cover.append(bounds)
		_combat_cover_grid = _bar_cover_grid(cover)
	return _combat_cover_grid

func health_bars() -> Array:
	if _bar_suppressed or _bar_viewer_hp <= 0 or _bar_activity.is_empty() or str(_bar_activity.get("phase", "")) == "freeForAll":
		return []
	var viewer_is_guardian := _bar_is_guardian(_bar_viewer_id)
	var bars: Array = []
	var viewer_max := _bar_max_hp(_bar_viewer_id, _bar_viewer_hp)
	if viewer_is_guardian and not first_person and marker.visible and HealthBarsScript.bar_is_visible(_bar_viewer_hp, viewer_max):
		var origin := marker.global_position
		bars.append(_health_entry("self", "self", origin + Vector3.UP * (player_height() + 0.25), origin + Vector3.UP * (player_height() * 0.66), _bar_viewer_hp, viewer_max, BAR_SELF))
	for actor_id: String in _others:
		var record: Dictionary = _bar_actors.get(actor_id, {})
		var hp := int(record.get("hp", 0))
		var max_hp := _bar_max_hp(actor_id, hp)
		var node := _others[actor_id] as Node3D
		if not HealthBarsScript.bar_is_visible(hp, max_hp) or not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		var origin := node.global_position
		bars.append(_health_entry(actor_id, "player", origin + Vector3.UP * (player_height() + 0.11), origin + Vector3.UP * (player_height() * 0.66), hp, max_hp, _bar_player_color(actor_id, viewer_is_guardian)))
	for monster in _bar_activity.get("monsters", []):
		var hp := int(monster.get("hp", 0))
		var kind := str(monster.get("kind", "dog"))
		var maximum := _monster_max_hp(kind)
		if not HealthBarsScript.bar_is_visible(hp, maximum):
			continue
		var monster_id := int(monster.get("id", -1))
		var id := "monster-%d" % monster_id
		var node := _activity_objects.get(id) as Node3D
		if not is_instance_valid(node) or not node.is_visible_in_tree() or not node.has_meta("hit_bounds"):
			continue
		var bounds: AABB = node.get_meta("hit_bounds")
		var body := node.to_global(bounds.get_center())
		var world := Vector3(body.x, node.to_global(Vector3(0, bounds.end.y + 0.16, 0)).y, body.z)
		bars.append(_health_entry(id, kind, world, body, hp, maximum, _bar_monster_color(kind, viewer_is_guardian), _selected_monsters.has(monster_id)))
	var ship_hp := int(_bar_activity.get("shipHp", 0))
	var ship := _activity_objects.get("ship") as Node3D
	if is_instance_valid(ship) and ship.is_visible_in_tree() and _lander_camera_box.has_volume() and HealthBarsScript.bar_is_visible(ship_hp, 10000):
		var body := _lander_camera_box.get_center()
		var world := Vector3(body.x, _lander_camera_box.end.y + 0.12, body.z)
		var ship_color := BAR_ENEMY if viewer_is_guardian else BAR_SHIP
		bars.append(_health_entry("ship", "ship", world, body, ship_hp, 10000, ship_color))
	return bars

func _health_entry(id: String, kind: String, world: Vector3, body: Vector3, hp: int, max_hp: int, color: Color, selected := false) -> Dictionary:
	return {"id": id, "kind": kind, "world": world, "body": body, "hp": hp, "maxHp": max_hp, "color": color, "selected": selected}

func _bar_cover_grid(boxes: Array[AABB]) -> Dictionary:
	var grid := {}
	for box in boxes:
		for z in range(floori(box.position.z), floori(box.end.z) + 1):
			for x in range(floori(box.position.x), floori(box.end.x) + 1):
				var tile := Vector2i(x, z)
				if not grid.has(tile):
					grid[tile] = []
				grid[tile].append(box)
	return grid

func _health_bar_sight(bar: Dictionary, eye: Vector3, cover: Dictionary) -> bool:
	for target: Vector3 in [bar.body, bar.world]:
		if _bar_tile_cover(eye, target, cover):
			return false
		if bar.kind != "ship" and _lander_camera_box.has_volume() and is_instance_valid(_activity_objects.get("ship")):
			if (_lander_camera_box.has_point(eye) or _lander_camera_box.intersects_segment(eye, target) != null) and _lander_clips_camera(eye, target):
				return false
	return true

func _bar_tile_cover(eye: Vector3, target: Vector3, cover: Dictionary) -> bool:
	var ray := target - eye
	var tile := Vector2i(floori(eye.x), floori(eye.z))
	var step := Vector2i(int(signf(ray.x)), int(signf(ray.z)))
	var dx := absf(1.0 / ray.x) if absf(ray.x) > 0.000001 else INF
	var dz := absf(1.0 / ray.z) if absf(ray.z) > 0.000001 else INF
	var next_x := absf((tile.x + int(step.x > 0) - eye.x) / ray.x) if is_finite(dx) else INF
	var next_z := absf((tile.y + int(step.y > 0) - eye.z) / ray.z) if is_finite(dz) else INF
	while true:
		var height := _spawn_obstacle_height(tile)
		if height > 0.0 and _bar_bounds_intersect(eye, target, obstacle_footprints.get(tile, Rect2(Vector2(tile), Vector2.ONE)), height):
			return true
		var structure_height := float(_activity_obstacle_heights.get(tile, 0.0))
		if structure_height > 0.0 and _bar_bounds_intersect(eye, target, _activity_obstacle_footprints.get(tile, Rect2(Vector2(tile), Vector2.ONE)), structure_height):
			return true
		if cover.has(tile):
			for box: AABB in cover[tile]:
				if box.has_point(eye) or box.intersects_segment(eye, target) != null:
					return true
		if minf(next_x, next_z) >= 1.0:
			break
		if next_x < next_z:
			tile.x += step.x
			next_x += dx
		else:
			tile.y += step.y
			next_z += dz
	return false

func _bar_bounds_intersect(eye: Vector3, target: Vector3, rect: Rect2, height: float) -> bool:
	var cover := obstacle_box(rect, height)
	return cover.has_point(eye) or cover.intersects_segment(eye, target) != null

func _bar_max_hp(player_id: String, hp: int) -> int:
	var listed := int(_bar_activity.get("playerMaxHp", {}).get(player_id, 100))
	return maxi(listed, hp)

func _monster_max_hp(kind: String) -> int:
	if kind == "heavy":
		return 10000
	return 3000

func _bar_is_guardian(player_id: String) -> bool:
	for guardian in _bar_activity.get("guardians", []):
		if str(guardian.get("playerId", "")) == player_id:
			return true
	return false

func _bar_owned_kinds(player_id: String) -> Array:
	var kinds: Array = []
	for kind in ["flying", "heavy", "dog"]:
		for guardian in _bar_activity.get("guardians", []):
			if str(guardian.get("kind", "")) == kind and str(guardian.get("playerId", "")) == player_id:
				kinds.append(kind)
	return kinds

func _bar_kind_style(kind: String) -> Dictionary:
	var mine := _bar_owned_kinds(_bar_viewer_id)
	if mine.has(kind):
		return {"monster": BAR_OWN, "player": BAR_SELF}
	var others: Array = []
	for candidate in ["flying", "heavy", "dog"]:
		if not mine.has(candidate):
			others.append(candidate)
	if others.find(kind) <= 0:
		return {"monster": BAR_BLUE, "player": BAR_BLUE_BRIGHT}
	return {"monster": BAR_AMBER, "player": BAR_AMBER_BRIGHT}

func _bar_player_color(player_id: String, viewer_is_guardian: bool) -> Color:
	var guardian := _bar_is_guardian(player_id)
	if viewer_is_guardian:
		if not guardian:
			return BAR_ENEMY
		var kinds := _bar_owned_kinds(player_id)
		if kinds.is_empty():
			return BAR_BLUE_BRIGHT
		return _bar_kind_style(str(kinds[0]))["player"]
	if guardian:
		return BAR_ENEMY
	return BAR_BLUE

func _bar_monster_color(kind: String, viewer_is_guardian: bool) -> Color:
	if not viewer_is_guardian:
		return BAR_ENEMY
	return _bar_kind_style(kind)["monster"]

func activity_ship_anchor() -> Node3D:
	return _activity_objects.get("ship") as Node3D

func show_activity(state: Dictionary) -> void:
	_bar_layout_frame = -1
	_combat_cover_frame = -1
	_activity_ground.show_regions(state)
	if state.is_empty():
		_activity_ground.show_attack_areas([])
		_activity_ground.show_fire_zones([])
		for id in _activity_objects.keys():
			_retire_activity_model(id)
		_activity_objects.clear()
		_monster_slide.clear()
		_activity_obstacle_heights.clear()
		_activity_obstacle_footprints.clear()
		return
	_activity_obstacle_heights.clear()
	_activity_obstacle_footprints.clear()
	var ship_x := float(state.get("shipX", 0)) + 0.5
	var ship_y := float(state.get("shipY", 0)) + 0.5
	var half := float(state.get("buildHalfExtent", 10))
	var phase := str(state.get("phase", ""))
	# Once the defence is over the lander has left; do not keep recreating it
	# merely because the post-activity state remains available for settlement.
	var activity_ended := phase in ["invaderVictory", "guardianVictory", "freeForAll"]
	var keep := {}
	if not activity_ended:
		_show_activity_model("ship", ["activity_human_lander"], Vector3(ship_x, 0.0, ship_y), 2.0)
		keep["ship"] = true
	# Match Activity::monster_pad: a permanent pad for every guardian faction.
	# The model is visual-only, so it never changes routing or the server's rules.
	if phase != "freeForAll":
		_show_activity_model("guardian-portal-flying", ["activity_guardian_portal"], Vector3(2.5, 0.0, 2.5), 2.7)
		_show_activity_model("guardian-portal-heavy", ["activity_guardian_portal"], Vector3(ship_x + half + 3.0, 0.0, ship_y + half + 3.0), 2.7)
		_show_activity_model("guardian-portal-dog", ["activity_guardian_portal"], Vector3(2.5, 0.0, ship_y + half + 3.0), 2.7)
		keep["guardian-portal-flying"] = true
		keep["guardian-portal-heavy"] = true
		keep["guardian-portal-dog"] = true
	var gallery_id := "animation-gallery"
	if state.has("shipX") and state.get("structures", []).any(func(row): return row.get("ownerId", "") == "developer-structure-showcase"):
		keep[gallery_id] = true
		if not _activity_objects.has(gallery_id):
			var gallery := Node3D.new()
			gallery.name = "AnimationGallery"
			add_child(gallery)
			gallery.position = Vector3(ship_x,0,ship_y-6)
			_activity_objects[gallery_id] = gallery
			_build_animation_gallery(gallery)
	for row in state.get("structures", []):
		var id := "structure-%d" % int(row.id)
		keep[id] = true
		var kind := str(row.get("kind", "wall"))
		var level := float(row.get("z", 0))
		var footprint := 2.0 if kind in ["closeDefenseGun", "armorPiercingCannon"] else 1.0
		var model_key := ("structure_" if bool(row.get("complete", false)) else "blueprint_") + kind
		_show_activity_catalog_model(id, model_key, Vector3(float(row.get("x", 0)) + footprint * 0.5, level, float(row.get("y", 0)) + footprint * 0.5), footprint, _structure_heading(row))
		# Built structures sit on a contact shadow; holographic blueprints do not.
		if bool(row.get("complete", false)) and is_instance_valid(_activity_objects.get(id)):
			_ground_contact(_activity_objects[id], Vector3(float(row.get("x", 0)) + footprint * 0.5, level, float(row.get("y", 0)) + footprint * 0.5), footprint)
		var pads: Array = row.get("placement", {}).get("pads", [])
		for i in pads.size():
			var pad: Array = pads[i]
			var size := Vector3(pad[2],pad[4],pad[3]) / 1000.0
			var center := Vector3(row.x + pad[0]/1000.0, level-size.y, row.y + pad[1]/1000.0) + size*0.5
			var pad_id := "%s-footing-%d" % [id,i]
			_show_activity_box(pad_id,center,size,Color("#536273"))
			keep[pad_id] = true
		var aim: Array = state.get("turretAim", {}).get(str(int(row.id)), [])
		var body: Node3D = _activity_objects[id]
		if aim.size() == 2:
			var angles := mounted_look if int(row.id) == mounted_id else Vector2(deg_to_rad(float(aim[0])/100.0), deg_to_rad(float(aim[1])/100.0))
			_pose_turret(body, kind, angles)
		elif body.has_meta("manual_pivot"):
			_pose_turret(body, kind, Vector2.ZERO)
		if kind == "closeDefenseGun" and bool(row.get("complete", false)):
			if aim.is_empty():
				_update_ciws(body, row, state)
			_ciws_world_flash(body, row)
		if bool(row.get("complete", false)) and int(row.get("hp", 0)) > 0:
			_register_activity_structure_obstacle(row, id)
	for row in state.get("supplyPackages", []):
		var id := "supply-%d" % int(row.id)
		if int(row.get("hp", 1)) <= 0:
			_dismantle_model(id)
			continue
		keep[id] = true
		_show_activity_catalog_model(id, "supply_package", Vector3(float(row.get("x", 0)) + 0.5, 0.0, float(row.get("y", 0)) + 0.5), 0.78)
	var attack_areas := {}
	var observed_hits := {}
	var swings := _monster_swings(state.get("monsters", []))
	var builds_left := MONSTER_BUILDS_PER_UPDATE
	for row in state.get("monsters", []):
		var id := "monster-%s" % str(int(row.id))
		var hp := int(row.get("hp", 0))
		if hp <= 0:
			var dying := _activity_objects.get(id) as Node3D
			if dying != null:
				var remaining := int(dying.get_meta("visual_hp", 0))
				if remaining > 0:
					_hit_feel._spawn_number({"target": id, "damage": remaining}, self)
			_dismantle_model(id, true)
			_monster_slide.erase(str(int(row.id)))
			continue
		keep[id] = true
		if not _activity_objects.has(id):
			if builds_left <= 0:
				continue
			builds_left -= 1
		var kind := str(row.get("kind", "dog"))
		var hover := FLYER_HOVER if kind == "flying" else 0.0
		var mark_flyer: bool = kind == "flying" and row.get("ownerId") == "developer-showcase"
		if mark_flyer:
			hover = 4.0
		var dest := Vector3(float(row.get("x", 0)) + 0.5, hover, float(row.get("y", 0)) + 0.5)
		if row.has("posXMilli"):
			dest = Vector3(float(row.get("posXMilli", 0)) / 1000.0, hover, float(row.get("posYMilli", 0)) / 1000.0)
		dest.y += ClientConfig.ground_at(dest.x, dest.z)
		_show_monster(id, kind, _slide_monster(str(int(row.id)), dest), _selected_monsters.has(int(row.get("id", -1))))
		# Idle (stopped or holding on its own tile, no route): any motion is the
		# crowd shouldering it aside, drawn as a nudge rather than a walk.
		var resting := str(row.get("stance", "")) in ["stop", "hold"] and (row.get("route", []) as Array).is_empty()
		var on_own_tile := int(row.get("targetX", -1)) == int(row.get("x", -2)) and int(row.get("targetY", -1)) == int(row.get("y", -2))
		_monster_slide[str(int(row.id))]["idle"] = resting and on_own_tile
		var monster := _activity_objects[id] as Node3D
		var prior_hp := int(monster.get_meta("visual_hp", hp))
		monster.set_meta("visual_hp", hp)
		if hp < prior_hp:
			observed_hits[id] = prior_hp - hp
			monster_impact.emit(monster.global_position, prior_hp - hp)
			# A flinch never cuts off a swing that is already landing.
			if not str(_monster_animator(monster).current_animation if _monster_animator(monster) != null else "").begins_with("attack"):
				_play_monster_animation(monster, "hurt")
		var swing := str(swings.get(int(row.get("id", -1)), ""))
		if swing != "":
			_face_monster_target(monster, row)
			_play_monster_animation(monster, swing)
		# These are shared commands, rendered for every participant rather than
		# only the guardian who issued them.
		var route: Array = row.get("route", [])
		for index in route.size():
			var point: Dictionary = route[index]
			var route_id := "route-%s-%d" % [str(int(row.id)), index]
			keep[route_id] = true
			_show_activity_box(route_id, Vector3(float(point.get("x", 0)) + 0.5, 0.08, float(point.get("y", 0)) + 0.5), Vector3(0.28, 0.16, 0.28), Color("55e6ff"))
		# The server deliberately emits `null` when this monster has no attack
		# area.  A typed Dictionary cannot accept that value; treating it as an
		# optional variant prevents one bad visual field from stopping rendering.
		var attack_area_value: Variant = row.get("attackArea", {})
		var attack_area: Dictionary = attack_area_value if attack_area_value is Dictionary else {}
		if not attack_area.is_empty():
			var attack_mark := "%s:%s:%s:%s" % [str(attack_area.get("x", "")), str(attack_area.get("y", "")), str(attack_area.get("halfExtent", "")), str(attack_area.get("targetId", ""))]
			if str(monster.get_meta("attack_mark", "")) != attack_mark:
				monster.set_meta("attack_mark", attack_mark)
				# Block-built monsters swing when a hit really lands (_monster_swings);
				# the older models still mark the new order with their attack.
				if not monster.has_meta("voxel_kind"):
					_play_monster_animation(monster, "attack")
			var area_half := float(attack_area.get("halfExtent", 1))
			var origin := Vector2(float(attack_area.get("x", 0)), float(attack_area.get("y", 0))) - Vector2.ONE * area_half
			attack_areas[Rect2(origin, Vector2.ONE * (area_half * 2.0 + 1.0))] = kind
		else:
			monster.set_meta("attack_mark", "")
	var attack_rects := attack_areas.keys()
	var attack_kinds: Array = []
	for rect in attack_rects:
		attack_kinds.append(attack_areas[rect])
	_activity_ground.show_attack_areas(attack_rects, attack_kinds)
	var fire_rows: Array = state.get("fireZones", [])
	_launch_breath(fire_rows)
	_activity_ground.show_fire_zones(fire_rows)
	for id in _activity_objects.keys():
		if not keep.has(id):
			if str(id).begins_with("supply-") and state.has("supplyPackages"):
				_dismantle_model(id)
				continue
			_retire_activity_model(id)
			_activity_objects.erase(id)
	var live_monsters := {}
	for monster_id in _monster_slide.keys():
		if keep.has("monster-%s" % str(monster_id)):
			live_monsters[monster_id] = _monster_slide[monster_id]
	_monster_slide = live_monsters
	_hit_feel.present_world_hits(observed_hits, self)

func activity_use_distance(id: String, player: Vector2) -> float:
	var body := _activity_objects.get(id) as Node3D
	if body == null or not body.has_meta("interaction_bounds") or not is_instance_valid(_render_camera):
		return -1.0
	var bounds: AABB = body.get_meta("interaction_bounds")
	bounds.position += body.global_position
	var sight := _interaction_ray(first_person)
	var origin: Vector3 = sight[0]
	var hit: Variant = bounds.intersects_ray(origin, sight[1])
	if hit == null or player.distance_to(Vector2(hit.x, hit.z)) > 2.6:
		return -1.0
	var distance := origin.distance_to(hit)
	# The overhead camera is ~24 m up: there the player's own reach (above) is
	# the whole limit, as it is for loot.
	return -1.0 if first_person and not _top_down_active() and distance > 3.2 else distance

## The ray the crosshair points along for "use" (loot, supply crates, building
## sites). In the top-down view the reticle is a cursor that moves freely, so
## the ray goes through it from the overhead camera; otherwise it is the screen
## centre (or the mouse, in the legacy free-cursor view). Reach is limited by
## the callers, and the server lists only loot within pickup reach.
func _interaction_ray(centered: bool) -> Array:
	if _top_down_active():
		var cursor := reticle_position(get_viewport().get_visible_rect().size * 0.5)
		return [_render_camera.project_ray_origin(cursor), _render_camera.project_ray_normal(cursor)]
	var camera := _sight_camera()
	var screen := get_viewport().get_visible_rect().size * 0.5 if centered else get_viewport().get_mouse_position()
	return [camera.project_ray_origin(screen), camera.project_ray_normal(screen)]

func _sight_camera() -> Camera3D:
	return get_node("TEMPORARY_CAMERA") as Camera3D if first_person and third_person_view and mounted_id < 0 else _render_camera

func aimed_monster_distance(id: int, reach: float) -> float:
	var body := _activity_objects.get("monster-%d"%id) as Node3D
	if body == null:
		return -1
	var camera := _sight_camera()
	var origin := camera.global_position
	var end := origin - camera.global_basis.z * reach
	if body.has_meta("voxel_parts"):
		# The wing tips move outside the bounds of the imported rest pose.
		if Geometry3D.get_closest_point_to_segment(body.global_position + Vector3.UP, origin, end).distance_squared_to(body.global_position + Vector3.UP) > 9.0:
			return -1.0
		var nearest := INF
		for part: Dictionary in body.get_meta("voxel_parts"):
			# Each merged part first, then only its blocks: as precise as one box per block.
			var mesh := part.mesh as MeshInstance3D
			if mesh.get_aabb().intersects_segment(mesh.to_local(origin), mesh.to_local(end)) == null:
				continue
			var part_xform := (part.node as Node3D).global_transform
			for block: Dictionary in part.blocks:
				var xform: Transform3D = part_xform * (block.xform as Transform3D)
				var size: Vector3 = block.size
				var inverse := xform.affine_inverse()
				var local_hit: Variant = AABB(-size * 0.5, size).intersects_segment(inverse * origin, inverse * end)
				if local_hit != null:
					nearest = minf(nearest, origin.distance_to(xform * (local_hit as Vector3)))
		return -1.0 if is_inf(nearest) else nearest
	var box: AABB = body.global_transform * (body.get_meta("hit_bounds") as AABB)
	var hit = box.intersects_segment(origin,end)
	return origin.distance_to(hit) if hit != null else -1.0

func monster_world(monster_id: int, fallback: Vector3) -> Vector3:
	var slide: Dictionary = _monster_slide.get(str(monster_id), {})
	if slide.is_empty():
		return fallback
	return slide["pos"] as Vector3

func _slide_monster(monster_id: String, dest: Vector3) -> Vector3:
	var now := Time.get_ticks_msec()
	if not _monster_slide.has(monster_id):
		_monster_slide[monster_id] = {
			"pos": dest,
			"dest": dest,
			"velocity": Vector3.ZERO,
			"time": now,
		}
		return dest
	var slide: Dictionary = _monster_slide[monster_id]
	var previous: Vector3 = slide["dest"]
	if previous.distance_squared_to(dest) > 0.0000001:
		var elapsed := maxi(now - int(slide["time"]), 1)
		var velocity := (dest - previous) / (float(elapsed) / 1000.0)
		if velocity.length() > 6.0:
			velocity = velocity.limit_length(6.0)
		slide["velocity"] = velocity
		slide["dest"] = dest
		slide["time"] = now
	return slide["pos"]

func _advance_monster_slides(delta: float) -> void:
	for monster_id in _monster_slide.keys():
		var slide: Dictionary = _monster_slide[monster_id]
		var pos: Vector3 = slide["pos"]
		var dest: Vector3 = slide["dest"]
		var velocity: Vector3 = slide["velocity"]
		# No new position for a few snapshots: the body has stopped. Dropping the
		# stale speed keeps it from coasting past its spot and being pulled back.
		if Time.get_ticks_msec() - int(slide["time"]) > MONSTER_STOPPED_MS and velocity != Vector3.ZERO:
			velocity = Vector3.ZERO
			slide["velocity"] = velocity
		var start := pos
		var error := dest - pos
		if error.length() >= 2.0:
			pos = dest
		else:
			# Follow the last observed speed, and close the snapshot gap within
			# about one tenth of a second. The body therefore moves on every
			# rendered frame instead of waiting for the next network sample.
			# Crowd nudges (slower than a walk) are eased in over a quarter of a
			# second without extrapolating, so small corrections do not twitch.
			var nudge := velocity.length() < MONSTER_NUDGE_SPEED or bool(slide.get("idle", false))
			var travel := ((Vector3.ZERO if nudge else velocity) + error / (0.25 if nudge else 0.08)) * delta
			# A walking body that ran ahead of a late snapshot waits for it rather
			# than stepping back (a visible stutter); a real correction (>0.5 m) still applies.
			if not nudge and travel.dot(velocity) < 0.0 and error.length() < 0.5:
				travel = Vector3.ZERO
			if error.length_squared() > 0.0 and travel.dot(error) > 0.0 and travel.length() > error.length() + velocity.length() * delta:
				pos = dest
			else:
				pos += travel
		slide["pos"] = pos
		# Smoothed ground speed of the body as drawn (teleports excluded): drives the gait rate.
		var step_speed := Vector2(pos.x - start.x, pos.z - start.z).length() / maxf(delta, 0.0001)
		if step_speed < 6.0:
			slide["speed"] = lerpf(float(slide.get("speed", step_speed)), step_speed, 1.0 - exp(-delta * 6.0))
		var object := _activity_objects.get("monster-%s" % str(monster_id)) as Node3D
		if object != null:
			object.position = pos
			var flat := Vector2(velocity.x, velocity.z)
			# Face the way it walks, turning smoothly; a crowd nudge, or a stop-start
			# creep along the edge of a pack (slow on screen), never turns it.
			var idle := bool(slide.get("idle", false))
			if flat.length() > MONSTER_NUDGE_SPEED and float(slide.get("speed", 0.0)) > MONSTER_NUDGE_SPEED and not idle:
				object.rotation.y = lerp_angle(object.rotation.y, atan2(flat.x, flat.y), 1.0 - exp(-delta * 14.0))
			var animator := _monster_animator(object)
			if animator != null:
				if int(object.get_meta("monster_action_until", 0)) > Time.get_ticks_msec():
					continue
				var moving := pos.distance_squared_to(dest) > 0.002 or (Time.get_ticks_msec() - int(slide["time"]) < 160 and flat.length_squared() > 0.04)
				# Crowd nudges (monster collision) are slow shuffles, not a run: the
				# gait starts above 0.35 m/s and holds down to 0.2 m/s.
				var pace := float(slide.get("speed", 0.0))
				moving = moving and not idle and pace > (0.2 if animator.assigned_animation == &"run" else 0.35)
				var clip: StringName = &"run" if moving and animator.has_animation(&"run") else &"idle"
				# Hold a clip a moment before switching, so a stop-start creep does
				# not flicker between running and standing.
				var now_ms := Time.get_ticks_msec()
				var held := now_ms - int(slide.get("clip_since", 0)) < MONSTER_CLIP_HOLD_MS
				if animator.assigned_animation != clip and animator.is_playing() and held:
					clip = animator.assigned_animation
				if animator.assigned_animation != clip or not animator.is_playing():
					slide["clip_since"] = now_ms
					# Heavy bodies settle more slowly between walking and standing.
					animator.play(clip, 0.22 if object.has_meta("voxel_kind") else 0.10)
				# The gait is authored for the server's 1 m/s; play it at the real
				# speed (half on wire) so planted feet do not skate.
				var authored := float(CreatureArt.AUTHORED_SPEED.get(str(object.get_meta("monster_kind", "")), 1.0))
				animator.speed_scale = clampf(pace / authored, 0.45, 1.6) if clip == &"run" else 1.0

func _show_monster(id: String, kind: String, position: Vector3, selected: bool) -> void:
	var body: Node3D = _activity_objects.get(id) as Node3D
	if body != null and str(body.get_meta("monster_kind", "")) != kind:
		body.queue_free()
		_activity_objects.erase(id)
		body = null
	if body == null:
		body = _build_monster(kind)
		body.set_meta("hit_bounds",_models.model_bounds(body))
		body.name = "Activity_" + id
		body.set_meta("monster_kind", kind)
		add_child(body)
		_activity_objects[id] = body
		_find_animation_player(body).play(&"idle")
	body.position = position
	if bool(body.get_meta("selected", false)) == selected:
		return
	body.set_meta("selected", selected)
	if body.has_meta("voxel_kind") or body.has_meta("voxel_parts"):
		# Merged meshes: brighten them with an additive overlay instead of per-block colours.
		for child in body.find_children("*", "MeshInstance3D", true, false):
			(child as MeshInstance3D).material_overlay = _monster_select_overlay() if selected else null
		return
	for child in body.find_children("*", "MeshInstance3D", true, false):
		if not (child is MeshInstance3D) or not child.has_meta("base_color"):
			continue
		var material := (child as MeshInstance3D).material_override as StandardMaterial3D
		var base: Color = child.get_meta("base_color")
		material.albedo_color = base.lightened(0.45) if selected else base

const GALLERY_CLIP_KEYS := {
	"idle": "gallery.clip.idle",
	"run": "gallery.clip.run",
	"back_run": "gallery.clip.backRun",
	"strafe_left": "gallery.clip.strafeLeft",
	"strafe_right": "gallery.clip.strafeRight",
	"rifle_ready": "gallery.clip.rifleReady",
	"armed_run": "gallery.clip.armedRun",
	"armed_back_run": "gallery.clip.armedBackRun",
	"armed_strafe_left": "gallery.clip.armedStrafeLeft",
	"armed_strafe_right": "gallery.clip.armedStrafeRight",
	"rifle_fire": "gallery.clip.rifleFire",
	"reload": "gallery.clip.reload",
	"melee_swing": "gallery.clip.meleeSwing",
	"jump": "gallery.clip.jump",
	"land": "gallery.clip.land",
	"hurt": "gallery.clip.hurt",
	"idle_001": "gallery.clip.idleLegacy",
	"run_001": "gallery.clip.runLegacy",
	"climb_001": "gallery.clip.climb",
	"swim_001": "gallery.clip.swim",
}
const GALLERY_CREATURE_KEYS := {
	"dog": "gallery.creature.dog",
	"heavy": "gallery.creature.heavy",
	"flying": "gallery.creature.flying",
}
const GALLERY_ACTION_KEYS := {
	"idle": "gallery.action.idle",
	"run": "gallery.action.run",
	"attack": "gallery.action.attack",
	"hurt": "gallery.action.hurt",
	"hover": "gallery.action.hover",
	"fly": "gallery.action.fly",
	"attack_gore": "gallery.action.gore",
	"attack_claw": "gallery.action.claw",
	"death": "gallery.action.death",
}
const GALLERY_CREATURE_CLIPS := {
	"dog": ["idle", "run", "attack", "attack_claw", "hurt", "death"],
	"heavy": ["idle", "run", "attack", "attack_gore", "hurt", "death"],
	"flying": ["idle", "run", "attack", "hurt", "death"],
}

func _build_animation_gallery(gallery: Node3D) -> void:
	var slot := 0
	for clip: String in GALLERY_CLIP_KEYS:
		var model := _player_model(slot % CharacterArt.SKINS.size())
		gallery.add_child(model)
		var x := float(slot % 5 - 2)*3.2
		var z := -floorf(slot/5.0)*3.6
		model.position = Vector3(x,-_models.model_bounds(model).position.y,z)
		if clip.begins_with("armed_") or clip in ["rifle_ready","rifle_fire","reload","melee_swing"]:
			var skeleton := _find_skeleton(model)
			if skeleton != null:
				var socket := _rig_weapon_socket(model,skeleton)
				var weapon_key := "weapon_hammer" if clip == "melee_swing" else "weapon_rifle"
				var weapon := _models.instantiate_any([weapon_key],0.45)
				if weapon != null:
					socket.add_child(weapon)
					weapon.scale /= socket.global_basis.get_scale().abs()
					if clip == "melee_swing":
						weapon.rotation_degrees.y = CharacterArt.hammer_face_turn(_find_animation_player(model))
						_apply_hammer_third_person_tune(weapon)
		var name_in_rig := clip if clip.ends_with("_001") else "combat/" + clip
		_gallery_loop(model,name_in_rig)
		_gallery_label(gallery, Locale.tr_key(str(GALLERY_CLIP_KEYS[clip])), Vector3(x,2.15,z))
		slot += 1
	var row := 4
	for kind: String in ["dog","heavy","flying"]:
		var clips: Array = GALLERY_CREATURE_CLIPS[kind]
		for i in clips.size():
			var model := _build_monster(kind)
			gallery.add_child(model)
			var x := (i-2.5)*3.2
			var z := -row*3.6
			model.position = Vector3(x,1.0 if kind=="flying" else 0.0,z)
			_gallery_loop(model,clips[i])
			var action_key: String = "hover" if kind == "flying" and clips[i] == "idle" else ("fly" if kind == "flying" and clips[i] == "run" else clips[i])
			var creature := Locale.tr_key(str(GALLERY_CREATURE_KEYS[kind]))
			var action := Locale.tr_key(str(GALLERY_ACTION_KEYS[action_key]))
			_gallery_label(gallery, creature + " · " + action, Vector3(x,2.6 if kind=="flying" else 2.1,z))
		row += 1

func _gallery_loop(model: Node3D, clip: StringName) -> void:
	var player := _find_animation_player(model)
	if player == null or not player.has_animation(clip):
		return
	# Give the exhibit a private looping copy, including for one-shot attacks.
	var loop := player.get_animation(clip).duplicate() as Animation
	loop.loop_mode = Animation.LOOP_LINEAR
	var library := AnimationLibrary.new()
	library.add_animation("loop",loop)
	player.add_animation_library("exhibit",library)
	player.play("exhibit/loop")
	model.set_meta("display_clip",clip)

func _gallery_label(gallery: Node3D, title: String, point: Vector3) -> void:
	var label := Label3D.new()
	label.text = title
	label.position = point
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 42
	label.pixel_size = 0.006
	label.outline_size = 8
	gallery.add_child(label)

func _build_monster(kind: String) -> Node3D:
	return CreatureArt.compose(kind)

func _retire_activity_model(id: String) -> void:
	var model := _activity_objects[id] as Node3D
	_hit_feel.forget_target(model)
	_drop_contact(model)
	model.queue_free()

func _dismantle_model(id: String, impact := false) -> void:
	if not _activity_objects.has(id):
		return
	var model := _activity_objects[id] as Node3D
	_activity_objects.erase(id)
	if model == null or not is_instance_valid(model):
		return
	_hit_feel.forget_target(model)
	_drop_contact(model)
	if impact:
		# Killing blow: white hit flash, hurt pose and a short knockback away
		# from the shooter with sparks, then the body breaks into its blocks.
		var knock := Vector3(model.global_position.x - marker.global_position.x, 0.0, model.global_position.z - marker.global_position.z)
		knock = knock.normalized() if knock.length_squared() > 0.0001 else -model.global_basis.z
		var flash := StandardMaterial3D.new()
		flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash.albedo_color = Color(1, 1, 1, 0.8)
		for part in model.find_children("*", "MeshInstance3D", true, false):
			(part as MeshInstance3D).material_overlay = flash
		var animator := _monster_animator(model)
		if animator != null and animator.has_animation(&"death"):
			# Full death: the flash fades while the death clip plays out (stagger,
			# collapse / fall), then the posed body breaks into its own blocks.
			var kind := str(model.get_meta("monster_kind", ""))
			var shatter_at := CreatureArt.FLYER_SHATTER_AT if kind == "flying" else CreatureArt.event_time(kind, "death", "shatter", 1.0)
			_play_monster_animation(model, "death")
			model.set_meta("monster_action_until", Time.get_ticks_msec() + 60_000)
			var fade := create_tween()
			fade.tween_property(flash, "albedo_color:a", 0.0, 0.28).set_delay(0.06)
			var death_center := model.global_position + Vector3.UP * (1.2 if kind == "flying" else 0.6)
			if _fireballs != null:
				_fireballs.impact_burst(death_center, knock)
			var fall := create_tween()
			fall.tween_property(model, "position", model.position + knock * DEATH_KNOCKBACK * 0.6, DEATH_HIT_STOP * 2.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fall.tween_interval(maxf(0.0, shatter_at - DEATH_HIT_STOP * 2.0))
			fall.tween_callback(_shatter_model.bind(model, knock * 0.5))
			if kind == "flying" and model.position.y > FLYER_CLIP_HOVER:
				# Drop the extra cruise height while the clip spins it down, so it
				# still strikes the ground at 0.86 s.
				var dive := create_tween()
				dive.tween_interval(DEATH_HIT_STOP * 2.0)
				dive.tween_property(model, "position:y", FLYER_CLIP_HOVER, 0.86 - DEATH_HIT_STOP * 2.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			return
		_play_monster_animation(model, "hurt")
		var center := model.global_position + Vector3.UP * (1.2 if str(model.get_meta("monster_kind", "")) == "flying" else 0.6)
		if _fireballs != null:
			_fireballs.impact_burst(center, knock)
		var knockback := create_tween()
		knockback.tween_property(model, "position", model.position + knock * DEATH_KNOCKBACK + Vector3.UP * 0.14, DEATH_HIT_STOP).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		knockback.tween_callback(_shatter_model.bind(model, knock))
		return
	_shatter_model(model, Vector3.ZERO)

func _shatter_model(model: Node3D, knock: Vector3) -> void:
	if not is_instance_valid(model):
		return
	if model.has_meta("voxel_kind") or model.has_meta("voxel_parts"):
		_shatter_blocks(model, knock)
		return
	var now := Time.get_ticks_msec()
	var index := 0
	for source in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_source := source as MeshInstance3D
		if mesh_source.mesh == null:
			continue
		var piece := MeshInstance3D.new()
		piece.mesh = mesh_source.mesh
		add_child(piece)
		piece.global_transform = mesh_source.global_transform
		var source_material := mesh_source.get_active_material(0) as StandardMaterial3D
		var material := source_material.duplicate() as StandardMaterial3D if source_material != null else StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var base: Color = mesh_source.get_meta("base_color", material.albedo_color)
		material.albedo_color = base
		piece.material_override = material
		var angle := float((index * 71 + 23) % 360) * PI / 180.0
		var spread := 0.45 + float(index % 4) * 0.12
		_debris.append({
			"node": piece,
			# A killing blow flings the blocks along the shot, higher and spinning faster.
			"velocity": Vector3(cos(angle) * spread, 1.55 + float(index % 5) * 0.19, sin(angle) * spread) + knock * (2.0 + float(index % 3) * 0.6) + Vector3.UP * (0.9 if knock != Vector3.ZERO else 0.0),
			"spin": Vector3(3.5 + float(index % 3), -4.0 + float(index % 5), 2.0 + float(index % 4)) * (1.7 if knock != Vector3.ZERO else 1.0),
			"born": now,
			"base": base,
		})
		index += 1
	model.queue_free()

## Breaks a block-built monster into its real blocks, each where the posed body
## holds it, flung out from the body's centre (and along the killing shot).
func _shatter_blocks(model: Node3D, knock: Vector3) -> void:
	var blocks: Array = CreatureArt.posed_blocks(model, 0.045)
	# Biggest first, so the cap (fewer when many bodies break at once) keeps the shape.
	blocks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.size as Vector3).length_squared() > (b.size as Vector3).length_squared())
	var cap := 150 if _debris.size() < 500 else 50
	var center := Vector3.ZERO
	for block: Dictionary in blocks:
		center += (block.xform as Transform3D).origin
	center /= maxf(1.0, blocks.size())
	var now := Time.get_ticks_msec()
	for index in mini(cap, blocks.size()):
		var block: Dictionary = blocks[index]
		var xform: Transform3D = block.xform
		var piece := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = block.size
		piece.mesh = box
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var base: Color = block.color
		material.albedo_color = base
		material.roughness = 0.85
		if float(block.glow) > 0.0:
			material.emission_enabled = true
			material.emission = base
			material.emission_energy_multiplier = 1.2 * float(block.glow)
		piece.material_override = material
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
		piece.global_transform = xform
		var out := xform.origin - center
		out.y = 0.0
		var spread := out.normalized() if out.length_squared() > 0.0001 else Vector3(cos(index * 2.4), 0, sin(index * 2.4))
		var lift := 1.3 + float((index * 37) % 9) * 0.12 + maxf(0.0, xform.origin.y - center.y) * 1.2
		_debris.append({
			"node": piece,
			"velocity": spread * (0.9 + float(index % 5) * 0.22) + Vector3.UP * lift + knock * (1.6 + float(index % 3) * 0.5),
			"spin": Vector3(3.0 + float(index % 4), -3.5 + float(index % 7), 2.0 + float(index % 5)) * 1.4,
			"born": now,
			"base": base,
		})
	model.queue_free()

func _advance_debris(delta: float) -> void:
	if _debris.is_empty():
		return
	var now := Time.get_ticks_msec()
	var live: Array[Dictionary] = []
	for fragment in _debris:
		var piece := fragment.get("node") as MeshInstance3D
		if piece == null or not is_instance_valid(piece):
			continue
		var age := now - int(fragment.get("born", now))
		if age >= 2_000:
			piece.queue_free()
			continue
		var velocity: Vector3 = fragment.get("velocity", Vector3.ZERO)
		velocity.y -= 8.8 * delta
		piece.position += velocity * delta
		var rest := ClientConfig.ground_at(piece.position.x, piece.position.z) + 0.035
		if piece.position.y < rest:
			piece.position.y = rest
			if velocity.y < 0.0:
				velocity.y *= -0.24
				velocity.x *= 0.72
				velocity.z *= 0.72
		piece.rotation += (fragment.get("spin", Vector3.ZERO) as Vector3) * delta
		fragment["velocity"] = velocity
		var fade := clampf(float(age - 1_250) / 750.0, 0.0, 1.0)
		var material := piece.material_override as StandardMaterial3D
		if material != null:
			var base: Color = fragment.get("base", Color.WHITE)
			material.albedo_color = Color(base.r, base.g, base.b, 1.0 - fade)
		live.append(fragment)
	_debris = live

## New fire patches are the flying monster's breath. Find the flyer that
## breathed them, make sure its attack clip is playing, and launch one voxel
## fireball per patch from its mouth at the jaw-open beat. Each patch's flame
## voxels wait for their fireball; the hazard outline shows at once.
func _launch_breath(rows: Array) -> void:
	var fresh: Array[Vector2] = []
	var live := {}
	for row in rows:
		if not row is Dictionary or not row.has("id"):
			continue
		var fire_id := int(row.id)
		live[fire_id] = true
		if not _seen_fire_ids.has(fire_id):
			fresh.append(Vector2(float(row.get("xMilli", 0)), float(row.get("yMilli", 0))) / 1000.0)
	_seen_fire_ids = live
	if not _fire_ids_primed:
		# Patches already burning when this client first sees the event were
		# breathed earlier; do not replay their fireballs.
		_fire_ids_primed = true
		return
	if fresh.is_empty() or _fireballs == null:
		return
	var centroid := Vector2.ZERO
	for point in fresh:
		centroid += point
	centroid /= fresh.size()
	var flyer: Node3D
	var best := INF
	for key in _activity_objects:
		var body := _activity_objects[key] as Node3D
		if not is_instance_valid(body) or str(body.get_meta("monster_kind", "")) != "flying":
			continue
		var distance := Vector2(body.global_position.x, body.global_position.z).distance_to(centroid)
		if distance < best:
			best = distance
			flyer = body
	var now := Time.get_ticks_msec()
	var delay := 0.0
	var mouth := Vector3(centroid.x, 2.0, centroid.y)
	var mouth_node: Node3D = null
	if flyer != null and best < 24.0:
		var started := int(flyer.get_meta("attack_started_ms", -100000))
		if now - started > int(CreatureArt.FLYER_BREATH_AT * 1000.0):
			var facing := centroid - Vector2(flyer.global_position.x, flyer.global_position.z)
			if facing.length_squared() > 0.01:
				flyer.rotation.y = atan2(facing.x, facing.y)
			_play_monster_animation(flyer, "attack")
			started = now
		delay = maxf(0.0, CreatureArt.FLYER_BREATH_AT - float(now - started) / 1000.0)
		mouth_node = flyer.find_child("Mouth", true, false) as Node3D
		if mouth_node != null:
			mouth = mouth_node.global_position
	for index in fresh.size():
		var target := Vector3(fresh[index].x, 0.15, fresh[index].y)
		var stagger := delay + index * 0.07
		_fireballs.launch(mouth, target, stagger, Callable(), mouth_node)
		var land_ms := now + int((stagger + FireballsScript.FLIGHT) * 1000.0)
		_activity_ground.hold_flames(Vector2i((fresh[index] * 1000.0).round()), land_ms)

func _play_monster_animation(monster: Node3D, action: String) -> void:
	var animator := _find_animation_player(monster)
	if animator == null or not animator.has_animation(StringName(action)):
		return
	var clip := animator.get_animation(StringName(action))
	if clip == null:
		return
	animator.speed_scale = 1.0
	if animator.current_animation == action:
		animator.seek(0.0, true)  # A fresh hit restarts the swing.
	animator.play(StringName(action), 0.035 if action != "death" else 0.06)
	if action == "attack":
		monster.set_meta("attack_started_ms", Time.get_ticks_msec())
		if str(monster.get_meta("monster_kind", "")) == "heavy" and _fireballs != null:
			var slam := create_tween()
			slam.tween_interval(CreatureArt.HEAVY_SLAM_AT)
			slam.tween_callback(func() -> void:
				if is_instance_valid(monster):
					_fireballs.stomp_ring(monster.global_position + monster.global_basis.z * 0.5))
	monster.set_meta("monster_action_until", Time.get_ticks_msec() + int(clip.length * 1000.0))

## Which monsters just struck, from the server's per-monster hit clocks:
## {id: clip}. The special attack (stomp, pounce bite) plays "attack"; ordinary
## structure / ship / area hits play the kind's hit clip. A clock that moved on
## many monsters to the same value at once is a pause/resume or reset, not a hit.
const MONSTER_HIT_CLOCKS := ["lastAreaAttackMs", "lastShipAttackMs", "biteStartedAtMs", "lastSkillMs"]
var _monster_clocks := {}

func _monster_swings(rows: Array) -> Dictionary:
	var changed := {}
	var same := {}
	var seen := {}
	for row in rows:
		if not row is Dictionary or int(row.get("hp", 0)) <= 0:
			continue
		var id := int(row.get("id", -1))
		seen[id] = true
		var clocks: Dictionary = _monster_clocks.get(id, {})
		var fresh := {}
		for field: String in MONSTER_HIT_CLOCKS:
			var value := int(row.get(field, 0))
			fresh[field] = value
			if clocks.has(field) and value > int(clocks[field]):
				changed[id] = changed.get(id, []) + [field]
				var key := "%s:%d" % [field, value]
				same[key] = int(same.get(key, 0)) + 1
		_monster_clocks[id] = fresh
	for id in _monster_clocks.keys():
		if not seen.has(id):
			_monster_clocks.erase(id)
	var swings := {}
	for id in changed:
		var row: Dictionary = {}
		for candidate in rows:
			if candidate is Dictionary and int(candidate.get("id", -1)) == id:
				row = candidate
				break
		var kind := str(row.get("kind", "dog"))
		var special := false
		var any := false
		for field: String in changed[id]:
			if int(same.get("%s:%d" % [field, int(row.get(field, 0))], 0)) > 3:
				continue
			any = true
			special = special or field == "biteStartedAtMs" or (field == "lastSkillMs" and kind == "heavy")
		if not any or (kind == "flying" and not special):
			continue  # The flyer's breath is played by _launch_breath with its fireballs.
		swings[id] = "attack" if special else str(CreatureArt.HIT_CLIPS.get(kind, "attack"))
	return swings

## Turn to face what the monster is hitting (its server target tile).
func _face_monster_target(monster: Node3D, row: Dictionary) -> void:
	var target := Vector2(float(row.get("targetX", row.get("x", 0))) + 0.5, float(row.get("targetY", row.get("y", 0))) + 0.5)
	var facing := target - Vector2(monster.global_position.x, monster.global_position.z)
	if facing.length_squared() > 0.04:
		monster.rotation.y = atan2(facing.x, facing.y)

func _monster_animator(monster: Node3D) -> AnimationPlayer:
	# get_meta(key, null) counts as "no default": a missing key logs an error and a
	# backtrace (~34 ms per new monster), so check for the key first.
	if monster.has_meta("animator"):
		var cached: Variant = monster.get_meta("animator")
		if is_instance_valid(cached) and cached is AnimationPlayer:
			return cached
	var animator := _find_animation_player(monster)
	monster.set_meta("animator", animator)
	return animator

var _select_overlay: StandardMaterial3D

func _monster_select_overlay() -> StandardMaterial3D:
	if _select_overlay == null:
		_select_overlay = StandardMaterial3D.new()
		_select_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_select_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_select_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_select_overlay.albedo_color = Color(0.55, 0.55, 0.5, 0.5)
	return _select_overlay

func _assemble_dog(root: Node3D) -> void:
	var body := Color("d7dde6")
	var dark := Color("8e98a8")
	_block(root, Vector3(0, 0.38, 0.02), Vector3(0.38, 0.28, 0.62), body)
	_block(root, Vector3(0, 0.48, 0.38), Vector3(0.28, 0.24, 0.24), body)
	_block(root, Vector3(0, 0.42, 0.52), Vector3(0.16, 0.12, 0.16), dark)
	_block(root, Vector3(0, 0.5, -0.34), Vector3(0.08, 0.08, 0.2), dark)
	for side in [-1.0, 1.0]:
		_block(root, Vector3(side * 0.1, 0.58, 0.42), Vector3(0.08, 0.1, 0.06), dark)
		_block(root, Vector3(side * 0.14, 0.16, 0.2), Vector3(0.12, 0.32, 0.12), dark)
		_block(root, Vector3(side * 0.14, 0.16, -0.18), Vector3(0.12, 0.32, 0.12), dark)

func _assemble_heavy(root: Node3D) -> void:
	var body := Color("58ad65")
	var dark := Color("2f6a3c")
	var metal := Color("c5d0c8")
	_block(root, Vector3(0, 0.78, 0), Vector3(0.78, 0.62, 0.56), body)
	_block(root, Vector3(0, 1.16, 0.08), Vector3(0.36, 0.28, 0.32), body)
	_block(root, Vector3(0.52, 0.78, 0.16), Vector3(0.28, 0.12, 0.12), metal)
	for side in [-1.0, 1.0]:
		_block(root, Vector3(side * 0.28, 0.22, 0.08), Vector3(0.22, 0.44, 0.24), dark)
		_block(root, Vector3(side * 0.46, 0.92, 0), Vector3(0.24, 0.24, 0.32), dark)

func _assemble_flying(root: Node3D) -> void:
	var body := Color("9a63ff")
	var dark := Color("5b2ea8")
	var wing := Color("c9a6ff")
	_block(root, Vector3(0, 0.28, 0), Vector3(0.32, 0.2, 0.52), body)
	_block(root, Vector3(0, 0.32, 0.34), Vector3(0.22, 0.16, 0.18), body)
	_block(root, Vector3(0, 0.3, -0.38), Vector3(0.1, 0.06, 0.28), dark)
	_block(root, Vector3(-0.46, 0.34, 0.02), Vector3(0.62, 0.06, 0.28), wing)
	_block(root, Vector3(0.46, 0.34, 0.02), Vector3(0.62, 0.06, 0.28), wing)
	_block(root, Vector3(0, 0.16, 0.02), Vector3(0.12, 0.16, 0.12), dark)

func _block(parent: Node3D, offset: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = offset
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	mesh.set_meta("base_color", color)
	parent.add_child(mesh)

func _show_activity_model(id: String, keys: Array[String], position: Vector3, footprint: float) -> void:
	var object := _activity_objects.get(id) as Node3D
	if object == null:
		# Activity props are statically preloaded.  This deliberately avoids a
		# dynamic GLB lookup falling back to the placeholder in an exported PCK.
		var scene: PackedScene = HumanLanderScene if keys.has("activity_human_lander") else GuardianPortalScene
		var instance := scene.instantiate()
		object = instance as Node3D
		if object == null:
			instance.queue_free()
		if object == null:
			# This cannot normally be reached because the scenes above are embedded
			# at export time; keep the placeholder only as a safety net.
			_show_activity_box(id, position + Vector3(0.0, 1.0, 0.0), Vector3(footprint, 2.0, footprint), Color("5db8ff"))
			return
		var bounds := _models.model_bounds(object)
		_models.apply_dimensions(object, keys[0], footprint)
		object.name = "Activity_" + id
		bounds = _models.model_bounds(object)
		object.set_meta("ground_offset", -bounds.position.y)
		object.set_meta("bar_cover", bounds)
		add_child(object)
		_activity_objects[id] = object
	object.position = position + Vector3(0.0, float(object.get_meta("ground_offset", 0.0)), 0.0)
	if id == "ship" and (_lander_camera_parts.is_empty() or object.get_meta("camera_cover_position", Vector3.INF) != object.global_position):
		_lander_camera_parts.clear()
		for item in object.find_children("*", "MeshInstance3D", true, false):
			var mesh := item as MeshInstance3D
			var box := (mesh.global_transform * mesh.get_aabb()).grow(FOLLOW_CAMERA_MARGIN)
			_lander_camera_box = box if _lander_camera_parts.is_empty() else _lander_camera_box.merge(box)
			_lander_camera_parts.append(box)
		object.set_meta("camera_cover_position", object.global_position)

func _structure_heading(row: Dictionary) -> float:
	if row.has("placement"):
		return deg_to_rad(float(row.placement.get("heading", 0))/100.0)
	if row.get("ownerId", "") != "developer-structure-showcase":
		return 0.0
	if row.kind == "closeDefenseGun":
		return PI / 2
	return PI if row.kind in ["machineGun", "armorPiercingCannon", "antiAirGun"] else 0.0

func _show_activity_catalog_model(id: String, key: String, position: Vector3, footprint: float, heading := 0.0) -> void:
	var object := _activity_objects.get(id) as Node3D
	if object != null and str(object.get_meta("model_key", "")) != key:
		_drop_contact(object)
		object.queue_free()
		_activity_objects.erase(id)
		object = null
	if object == null:
		var asset_key := key.replace("blueprint_", "structure_") if key.begins_with("blueprint_") else key
		object = _models.instantiate_any([asset_key], footprint)
		if object == null:
			_show_activity_box(id, position + Vector3(0.0, 0.4, 0.0), Vector3(footprint, 0.8, footprint), Color("ff4f76"))
			return
		if key.begins_with("blueprint_"):
			_apply_hologram(object)
		object.name = "Activity_" + id
		object.rotation.y = heading
		if key == "structure_closeDefenseGun":
			_bind_ciws_sight(object)
		object.set_meta("model_key", key)
		var bounds := _models.model_bounds(object)
		object.set_meta("ground_offset", -bounds.position.y)
		object.set_meta("activity_height", bounds.size.y)
		object.set_meta("interaction_bounds", bounds)
		add_child(object)
		_activity_objects[id] = object
		# The user's close-defence gun GLB contains only the intended turret-yaw
		# animation.  Starting imported animations here also keeps it active after
		# a snapshot refresh instead of requiring a per-frame scripted rotation.
		if key != "structure_closeDefenseGun" and not key.begins_with("blueprint_"):
			_start_model_animation(object)
	object.position = position + Vector3(0.0, float(object.get_meta("ground_offset", 0.0)), 0.0)

# The imported gun assembly and cradle share their original trunnion.
func _bind_ciws_sight(model: Node3D) -> void:
	var gun := model.find_child("CIWS_GunAssembly*", true, false) as Node3D
	var yaw := gun.get_parent() as Node3D
	var hinge := Node3D.new()
	yaw.add_child(hinge)
	hinge.position = Vector3(0.055, 1.325, 0)
	# The authored bore rises slightly along +X. Store the sight in bore space.
	hinge.rotation.z = atan2(1.453 - 1.3975, 0.660 - 0.323)
	for side in [-1, 1]:
		var muzzle := Marker3D.new()
		muzzle.name = "Left" if side < 0 else "Right"
		var tip := gun.position + Vector3(0.660, 1.453, side * 0.1055)
		muzzle.position = hinge.transform.affine_inverse() * tip
		muzzle.rotation.y = -PI / 2
		hinge.add_child(muzzle)
	var gun_rest := hinge.transform.affine_inverse() * gun.transform
	gun.owner = null
	gun.reparent(hinge, false)
	gun.transform = gun_rest
	model.set_meta("barrel_hinge", hinge)
	hinge.rotation.z = 0

func _pose_turret(model: Node3D, kind: String, angles: Vector2) -> void:
	var pivot: Node3D
	if model.has_meta("manual_pivot"):
		pivot = model.get_meta("manual_pivot") as Node3D
	elif kind == "closeDefenseGun":
		pivot = model.find_child("CIWS_TurretYaw*", true, false) as Node3D
		if pivot == null:
			return
		var animator := _find_animation_player(model)
		if animator:
			animator.stop()
		model.set_meta("manual_pivot", pivot)
	else:
		var hinge := float({"machineGun":0.82, "armorPiercingCannon":0.67, "antiAirGun":0.69}.get(kind, 0))
		if hinge <= 0:
			return
		var parts := model.find_children("*", "MeshInstance3D", true, false)
		pivot = Node3D.new()
		model.add_child(pivot)
		pivot.position.y = hinge
		for part in parts:
			if model.to_local(part.global_position).y >= hinge - 0.045:
				part.reparent(pivot, true)
		model.set_meta("manual_pivot", pivot)
	pivot.basis = Basis(Vector3.UP, angles.x)
	if kind == "closeDefenseGun":
		var hinge: Node3D = model.get_meta("barrel_hinge")
		hinge.rotation.z = angles.y
	else:
		pivot.basis *= Basis(Vector3.LEFT, angles.y)

func _update_ciws(model: Node3D, row: Dictionary, state: Dictionary) -> void:
	if model == null:
		return
	var animator := _find_animation_player(model)
	if animator != null:
		animator.stop()
	var pivot := model.find_child("CIWS_TurretYaw*", true, false) as Node3D
	if pivot == null:
		return
	if str(state.get("phase", "")) not in ["buildUp", "extraction"] or int(row.get("hp", 0)) <= 0:
		return
	var targets: Dictionary = state.get("turretTargets", {})
	var target_id := int(targets.get(str(row.get("id", 0)), -1))
	for enemy in state.get("monsters", []):
		if int(enemy.get("id", -2)) != target_id:
			continue
		var enemy_body := _activity_objects.get("monster-%d" % target_id) as Node3D
		if not is_instance_valid(enemy_body):
			continue
		var bounds: AABB = enemy_body.get_meta("hit_bounds")
		var target := enemy_body.to_global(bounds.get_center())
		var direction := target - pivot.global_position
		# The user's barrel points along local +X. Rotate only the upper assembly.
		var yaw := atan2(-direction.z, direction.x) - model.rotation.y
		var pitch := atan2(direction.y, Vector2(direction.x, direction.z).length())
		_pose_turret(model, "closeDefenseGun", Vector2(yaw, pitch))
		break

func _ciws_world_flash(model: Node3D, row: Dictionary) -> void:
	var shot := int(row.get("lastAutoFireMs", 0))
	var previous := int(model.get_meta("last_shot", shot))
	model.set_meta("last_shot", shot)
	if shot <= previous or int(row.id) == mounted_id:
		return
	var hinge := (model.get_meta("barrel_hinge") if model.has_meta("barrel_hinge") else null) as Node3D
	if hinge == null:
		return
	var muzzle := hinge.get_node("Left" if int(row.ammo) % 2 == 1 else "Right")
	var flash := _make_muzzle_flash()
	muzzle.add_child(flash)
	flash.rotation.x = -PI / 2
	WeaponArt.dress_flash(flash)
	flash.show()
	var fade := flash.create_tween()
	fade.tween_interval(0.06)
	fade.tween_callback(flash.queue_free)

func _register_activity_structure_obstacle(row: Dictionary, id: String) -> void:
	# Wires deliberately remain walkable: the gameplay layer slows the player
	# instead of treating them as a solid, climbable building.
	if str(row.get("kind", "")) == "wire":
		return
	var span := 2 if str(row.get("kind", "")) in ["closeDefenseGun", "armorPiercingCannon"] else 1
	var height := activity_structure_height(id)
	if height <= 0.0:
		height = 1.0
	var rect := Rect2(Vector2(row.x,row.y),Vector2.ONE*span)
	var top := float(row.z)+height
	for y in range(floori(rect.position.y),ceili(rect.end.y)):
		for x in range(floori(rect.position.x),ceili(rect.end.x)):
			var tile := Vector2i(x,y)
			if top >= float(_activity_obstacle_heights.get(tile,0)):
				_activity_obstacle_heights[tile] = top
				_activity_obstacle_footprints[tile] = rect

func _start_model_animation(model: Node3D) -> void:
	var animation_player := _find_animation_player(model)
	if animation_player == null:
		return
	for animation_name in animation_player.get_animation_list():
		var animation := animation_player.get_animation(animation_name)
		if animation != null:
			animation.loop_mode = Animation.LOOP_LINEAR
			animation_player.play(animation_name)
			return

func _show_activity_box(id: String, position: Vector3, size: Vector3, color: Color) -> void:
	var object: MeshInstance3D
	if _activity_objects.has(id):
		object = _activity_objects[id] as MeshInstance3D
	else:
		object = MeshInstance3D.new()
		object.name = "Activity_" + id
		var mesh := BoxMesh.new()
		object.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		if color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		object.material_override = material
		add_child(object)
		_activity_objects[id] = object
	(object.mesh as BoxMesh).size = size
	object.position = position
	if object.material_override is StandardMaterial3D:
		(object.material_override as StandardMaterial3D).albedo_color = color

func _cell_color(kind: String) -> Color:
	if kind == "crate":
		return Color(0.62, 0.42, 0.22)
	if kind == "brick":
		return Color(0.58, 0.28, 0.24)
	if kind == "grass":
		return Color(0.35, 0.7, 0.32)
	if kind == "iron":
		return Color(0.55, 0.58, 0.62)
	if kind == "water":
		return Color(0.25, 0.45, 0.72)
	return Color(0.2, 0.45, 0.22)

func loot_cover() -> Array[AABB]:
	var boxes: Array[AABB] = []
	for id in _drops:
		if str(id).begins_with("box-"):
			var body: Node3D = _drops[id]
			boxes.append(body.global_transform * (body.get_meta("hit_bounds") as AABB))
	return boxes

func aimed_loot(nearby: Dictionary) -> String:
	if nearby.is_empty() or not is_instance_valid(_render_camera):
		return ""
	var sight := _interaction_ray(true)
	var origin: Vector3 = sight[0]
	var ray: Vector3 = sight[1]
	var closest := INF
	var target := ""
	for id in nearby:
		if not _drops.has(id):
			continue
		var center: Vector3 = _drops[id].global_position
		var bounds := AABB(center-Vector3(.45,.26,.32),Vector3(.90,.60,.64))
		var hit = bounds.intersects_ray(origin,ray)
		if hit != null and origin.distance_squared_to(hit) < closest:
			closest = origin.distance_squared_to(hit)
			target = id
	return target

func show_drops(points: Dictionary) -> void:
	_bar_layout_frame = -1
	_combat_cover_frame = -1
	var keep := {}
	for id in points.keys():
		keep[str(id)] = true
		if not _drops.has(str(id)):
			var mesh := WeaponArt.death_box() if str(id).begins_with("box-") else WeaponArt.pickup_gem(str(id))
			add_child(mesh)
			if str(id).begins_with("box-"):
				mesh.set_meta("hit_bounds",_models.model_bounds(mesh))
			_drops[str(id)] = mesh
		var point: Vector3 = points[id]
		(_drops[str(id)] as Node3D).position = point + Vector3(0, 0.25, 0)
	for id in _drops.keys():
		if not keep.has(str(id)):
			(_drops[id] as Node).queue_free()
			_drops.erase(id)

func show_actors(points: Dictionary, focus: Vector3, now_ms: int, climbing := {}, aiming := {}, fallen := {}, running_by_actor := {}, skins := {}) -> void:
	_bar_layout_frame = -1
	var keep := {}
	for id in points.keys():
		keep[str(id)] = true
		if not _tracks.has(str(id)):
			_tracks[str(id)] = Blender.new()
		var point: Vector3 = points[id]
		(_tracks[str(id)] as Blender).push(now_ms, point)
		# A player who picked a different character at respawn gets rebuilt.
		var chosen := int(skins.get(str(id), -1))
		if chosen >= 0 and _others.has(str(id)) and int((_others[str(id)] as Node3D).get_meta("role_index", -2)) != chosen:
			var stale := _others[str(id)] as Node3D
			_hit_feel.forget_target(stale)
			stale.queue_free()
			_others.erase(str(id))
		if not _others.has(str(id)):
			# The server assigns AI IDs with the bot- prefix.  They deliberately use
			# the neutral default skin; the local player's selected block-style skin
			# is still created through use_local_role.
			var role := chosen if chosen >= 0 else (-1 if str(id).begins_with("bot-") else _role_index_for(str(id)))
			var mesh := _player_model(role)
			mesh.set_meta("role_index", role)
			mesh.name = "TEMPORARY_ACTOR"
			mesh.set_meta("ground_offset", -_models.model_bounds(mesh).position.y)
			mesh.set_meta("appear_ms", now_ms)
			mesh.set_meta("rest_scale", mesh.scale)
			add_child(mesh)
			_others[str(id)] = mesh
		var previous: Vector3 = _actor_points.get(str(id), point)
		var motion := Vector2(point.x - previous.x, point.z - previous.z)
		var actor := _others[str(id)] as Node3D
		# Server snapshots often repeat one position between movement updates.  Do
		# not return to idle on each repeated packet: retain the latest travel
		# vector for a short, bounded window so a remote walk loop can actually
		# complete and reads as continuous to the local player.
		if motion.length_squared() > 0.000001:
			var previous_ms := int(actor.get_meta("last_motion_ms", -1))
			var elapsed := 0.05 if previous_ms < 0 else maxf(float(now_ms - previous_ms) / 1000.0, 0.001)
			var nominal := GAIT_RUN_SPEED if bool(running_by_actor.get(id, true)) else walk_clip_speed(int(actor.get_meta("role_index", -1)))
			actor.set_meta("gait_pace", gait_playback_rate(motion.length() / elapsed / nominal))
			actor.set_meta("last_motion", motion)
			actor.set_meta("last_motion_ms", now_ms)
		var recent_motion: Vector2 = actor.get_meta("last_motion", Vector2.ZERO)
		var moving_recently := now_ms - int(actor.get_meta("last_motion_ms", -10000)) <= 260
		if aiming.has(id):
			actor.set_meta("observed_facing", Vector2.from_angle(float(aiming[id])))
		var rest_scale: Vector3 = actor.get_meta("rest_scale", actor.scale)
		actor.scale = rest_scale * appear_scale(now_ms - int(actor.get_meta("appear_ms", now_ms - ACTOR_APPEAR_MS)))
		var climb_state := int(climbing.get(str(id), 0))
		if int(actor.get_meta("climb_state", 0)) < 0 and climb_state == 0:
			_play_player_action_animation(actor, "land")
		actor.set_meta("climb_state", climb_state)
		_set_player_motion(actor, recent_motion if moving_recently else Vector2.ZERO, climb_state, bool(running_by_actor.get(id, true)))
		_actor_points[str(id)] = point
		actor.position = (_tracks[str(id)] as Blender).at(now_ms, 80) + Vector3.UP * float(actor.get_meta("ground_offset"))
	for id in _others.keys():
		if not keep.has(str(id)):
			var actor := _others[id] as Node3D
			_hit_feel.forget_target(actor)
			if fallen.has(id):
				_play_fall(actor)
			else:
				actor.queue_free()
			_others.erase(id)
			_tracks.erase(id)
			_actor_points.erase(id)
	place(focus)

func show_actor_hit(id: String) -> void:
	var actor := _others.get(id) as Node3D
	if actor and actor.has_meta("soldier_actions"):
		_play_player_action_animation(actor, "hurt")

func show_local_fall() -> void:
	if is_instance_valid(_legacy_leg_pose):
		_legacy_leg_pose.cancel()
	if not marker.has_meta("soldier_actions"):
		return
	var body := _player_model(_local_role)
	add_child(body)
	body.global_transform = marker.global_transform
	_play_fall(body)

func _play_fall(body: Node3D) -> void:
	var animator := _find_animation_player(body)
	var fall := body.create_tween()
	if animator and animator.has_animation(&"combat/death"):
		animator.play(&"combat/death", .06)
		fall.tween_interval(animator.get_animation(&"combat/death").length)
	else:
		_play_player_action_animation(body, "hurt")
		fall.tween_property(body, "rotation:x", PI * .47, .32)
	fall.tween_interval(.35)
	fall.tween_callback(body.queue_free)

func _set_player_motion(model: Node3D, motion: Vector2, climb := 0, running := false) -> void:
	var moving := motion.length_squared() > 0.000001
	var backward := false
	var strafe := 0
	var observed: Vector2 = model.get_meta("observed_facing", Vector2.ZERO)
	if observed != Vector2.ZERO and climb == 0:
		model.set_meta("player_target_yaw", atan2(observed.x, observed.y))
		if moving:
			var forward := motion.normalized().dot(observed)
			backward = forward < -0.25
			if absf(motion.normalized().cross(observed)) > 0.40:
				strafe = 1 if observed.cross(motion) > 0.0 else -1
				if absf(forward) > 0.40:
					strafe *= 2 if backward else 3
		_set_player_animation(model, moving, climb, backward, strafe, running)
		return
	if moving:
		if first_person and model == marker and climb == 0:
			# First-person S is a backstep: retain the look/body heading instead of
			# turning the character 180 degrees to face travel direction.
			model.set_meta("player_target_yaw", first_person_yaw)
			# Do not interpolate through a stale opposite heading. The camera is the
			# local look authority, so the body is synchronized to it immediately.
			model.rotation.y = first_person_yaw
			var look_forward := Vector2(0.0, 1.0).rotated(-first_person_yaw)
			var direction := motion.normalized()
			var forward := direction.dot(look_forward)
			backward = forward < -0.40
			if CharacterArt.has_directional_gaits(CharacterArt.SKINS[_local_role]) and absf(direction.cross(look_forward)) > 0.40:
				strafe = 1 if look_forward.cross(direction) > 0 else -1
				if absf(forward) > 0.40:
					strafe *= 2 if backward else 3
			if not backward and absf(forward) < 0.4:
				strafe = 1 if look_forward.cross(motion) > 0.0 else -1
		else:
			var facing := -motion if climb < 0 else motion
			model.set_meta("player_target_yaw", atan2(facing.x, facing.y))
	model.set_meta("player_backward", backward)
	_set_player_animation(model, moving, climb, backward, strafe, running)

func _smooth_player_turn(model: Node3D, delta: float) -> void:
	if model == null or not model.has_meta("player_target_yaw"):
		return
	var target_yaw := float(model.get_meta("player_target_yaw"))
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, minf(1.0, PLAYER_TURN_SPEED * delta))

func _set_player_animation(model: Node3D, moving: bool, climb := 0, backward := false, strafe := 0, running := false) -> void:
	var legs := _legacy_leg_pose if model == marker else null
	var action_active := int(model.get_meta("player_action_until", 0)) > Time.get_ticks_msec()
	if is_instance_valid(legs) and climb != 0:
		legs.cancel()
	if action_active and (not is_instance_valid(legs) or not legs.is_covering()):
		return
	var animation_player := _find_animation_player(model)
	if animation_player == null:
		return
	var locomotion := "back_run" if backward else "run"
	if strafe != 0:
		var prefix := "back_" if absi(strafe) == 2 else ("forward_" if absi(strafe) == 3 else "strafe_")
		locomotion = prefix + ("right" if strafe > 0 else "left")
	var idle := "idle"
	var armed := model == marker and not _local_weapon_id in ["", "hammer", "activity_technician_grenade"]
	if armed:
		idle = "rifle_ready"
	var walk := CharacterArt.walk_name(locomotion)
	if moving and not running and animation_player.has_animation("combat/" + str(walk)):
		locomotion = str(walk)
	var motion_clip := "armed_" + locomotion if moving and armed else locomotion
	var wanted := _find_animation_name(animation_player, "climb" if climb > 0 else ("fall" if climb < 0 else (motion_clip if moving else idle)))
	if wanted == &"" and climb < 0:
		wanted = _find_animation_name(animation_player, "jump")
	if wanted == &"" and moving and climb == 0:
		wanted = _find_animation_name(animation_player, locomotion)
		if wanted == &"":
			wanted = _find_animation_name(animation_player, "run")
	if wanted == &"":
		wanted = _find_animation_name(animation_player, "idle")
	if wanted == &"":
		return
	var resume_phase := -1.0
	if is_instance_valid(legs) and legs.is_covering():
		legs.retarget(animation_player.get_animation(wanted) if moving and climb == 0 else null)
		if action_active:
			return
		# Pick the stride back up where the covered legs are, not from frame 0.
		resume_phase = legs.phase() if moving and climb == 0 else -1.0
		legs.finish()
	var playback_key := "%s:%d:%s" % [wanted, climb, str(backward)]
	if str(model.get_meta("player_animation", "")) == playback_key and animation_player.assigned_animation == wanted:
		_apply_gait_rate(animation_player, model, moving and climb == 0)
		return
	var animation := animation_player.get_animation(wanted)
	if not moving and climb == 0:
		# Loop the living idle (breathing, glance, weight shift) with a soft
		# blend out of locomotion, instead of freezing its first frame.
		animation.loop_mode = Animation.LOOP_LINEAR
		animation_player.speed_scale = 1.0
		animation_player.play(wanted, 0.25)
	elif climb == 0:
		animation.loop_mode = Animation.LOOP_LINEAR
		var phase := -1.0
		var blend_in := 0.12
		if resume_phase >= 0.0:
			# Coming out of an attack on the move: ease the arms and torso back.
			phase = resume_phase
			blend_in = ACTION_BLEND_OUT
		elif moving and model.get_meta("walking_loop", false) and animation_player.is_playing():
			phase = fposmod(animation_player.current_animation_position / maxf(animation_player.current_animation_length,0.001),1.0)
		animation_player.play(wanted, blend_in)
		if phase >= 0:
			animation_player.seek(phase * animation.length)
	elif climb > 0:
		# The in-place mantle is authored for a wall-height ledge; scale it to
		# the actual climb time when the mover reports one.
		animation.loop_mode = Animation.LOOP_NONE
		var duration := float(model.get_meta("climb_duration", CharacterArt.climb_up_duration(CharacterArt.CLIMB_NOMINAL_HEIGHT)))
		animation_player.speed_scale = 1.0
		animation_player.play(wanted, 0.08, animation.length / maxf(duration, 0.1))
	else:
		# Drops use a looping airborne pose; the landing plays when they end.
		animation.loop_mode = Animation.LOOP_LINEAR
		animation_player.play(wanted, 0.1)
		animation_player.speed_scale = 1.0
	model.set_meta("walking_loop", moving and climb == 0)
	model.set_meta("player_animation", playback_key)
	_apply_gait_rate(animation_player, model, moving and climb == 0)

func _apply_gait_rate(animation_player: AnimationPlayer, model: Node3D, locomotion: bool) -> void:
	if not locomotion or animation_player.speed_scale <= 0.0:
		return
	animation_player.speed_scale = float(model.get_meta("gait_pace", 1.0))

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _play_player_action_animation(model: Node3D, purpose: String) -> void:
	if purpose == "hurt" and model.has_meta("soldier_actions"):
		var skeleton := _find_skeleton(model)
		var hit := skeleton.get_node_or_null("HitReaction")
		if hit == null:
			hit = preload("res://presentation/soldier_hit_pose.gd").new()
			hit.name = "HitReaction"
			skeleton.add_child(hit)
		hit.start(model.get_meta("soldier_actions").get_animation(&"hurt"))
		return
	if model == marker and purpose == "reload":
		_release_support_hand(1.6)
	if model == marker and is_instance_valid(_soldier_pose) and _soldier_pose.active and purpose in ["rifle_fire","reload","melee_swing"]:
		_soldier_pose.start("hammer" if purpose == "melee_swing" and _local_weapon_id == "hammer" else purpose)
		return
	var animation_player := _find_animation_player(model)
	if animation_player == null:
		return
	var clip := &""
	if purpose == "melee_swing" and model == marker and _local_weapon_id == "hammer" and animation_player.has_animation(&"combat/hammer_swing"):
		# A two-handed overhead smash.
		clip = &"combat/hammer_swing"
	else:
		clip = _find_animation_name(animation_player, purpose)
	if clip == &"":
		return
	var animation := animation_player.get_animation(clip)
	if model == marker:
		var layer_legs := model.has_meta("voxel_rig") and not model.has_meta("soldier_actions") and purpose in ["rifle_fire", "reload", "hurt", "melee_swing"]
		if layer_legs:
			_cover_legacy_legs(model, animation_player)
		elif is_instance_valid(_legacy_leg_pose):
			_legacy_leg_pose.cancel()
	model.set_meta("walking_loop", false)
	# Blend into the action from whatever the body is doing (a hard stop made
	# attacks on the move pop); a repeated swing restarts the same clip.
	animation_player.speed_scale = 1.0
	if animation_player.current_animation == clip:
		animation_player.seek(0.0, true)
	else:
		animation_player.play(clip, ACTION_BLEND_IN)
	model.set_meta("player_action_until", Time.get_ticks_msec() + int(animation.length * 1000.0))

func _cover_legacy_legs(model: Node3D, animator: AnimationPlayer) -> void:
	if not is_instance_valid(_legacy_leg_pose):
		var skeleton := _find_skeleton(model)
		if skeleton == null:
			return
		_legacy_leg_pose = LegacyLegPose.new()
		_legacy_leg_pose.name = "LegacyLegPose"
		skeleton.add_child(_legacy_leg_pose)
	if _legacy_leg_pose.is_covering():
		return
	var walking := bool(model.get_meta("walking_loop", false)) and animator.is_playing()
	var gait := animator.get_animation(animator.assigned_animation) if walking else null
	var phase := animator.current_animation_position / maxf(animator.current_animation_length, 0.001) if walking else 0.0
	_legacy_leg_pose.rate = animator.speed_scale if walking else 1.0
	_legacy_leg_pose.cover(gait, phase)

func _find_animation_name(animation_player: AnimationPlayer, purpose: String) -> StringName:
	for candidate in [purpose, "combat/" + purpose, purpose + "_001"]:
		if animation_player.has_animation(StringName(candidate)):
			return StringName(candidate)
	for name in animation_player.get_animation_list():
		var normalized := str(name).to_lower()
		if normalized.contains(purpose):
			return name
	return &""

func _model_or_box(keys: Array[String], footprint: float, size: Vector3, color: Color) -> Node3D:
	if _models != null:
		var model := _models.instantiate_any(keys, footprint)
		if model != null:
			return model
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	return mesh

func _place_model_or_box(keys: Array[String], footprint: float, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := _model_or_box(keys, footprint, size, color)
	mesh.position = pos
	add_child(mesh)
