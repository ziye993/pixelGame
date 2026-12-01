extends Node3D
class_name TemporaryView

signal monster_impact(point: Vector3, damage: int)

const ModelCatalogScript = preload("res://presentation/model_catalog.gd")
const MinecraftStyleModelsScript = preload("res://presentation/minecraft_style_models.gd")
const CharacterArt = preload("res://presentation/voxel_character_art.gd")
const WeaponArt = preload("res://presentation/voxel_weapon_art.gd")
const WeaponMountTransition = preload("res://presentation/weapon_mount_transition.gd")
const CreatureArt = preload("res://presentation/voxel_creature_art.gd")
const GuardianPortalScene = preload("res://mold/activity/guardian_portal.glb")
const HumanLanderScene = preload("res://mold/activity/human_defender_lander.glb")

const MarketPlazaScript = preload("res://presentation/market_plaza.gd")
const ArenaTerrainScript = preload("res://presentation/arena_terrain.gd")
const HitFeelScript = preload("res://presentation/hit_feel.gd")
const LocalCombatScript = preload("res://prediction/local_combat.gd")
const HealthBarsScript = preload("res://ui/health_bars.gd")
const ActivityGroundMarks = preload("res://presentation/activity_ground_marks.gd")
const SpawnPreview = preload("res://presentation/spawn_preview.gd")

const PROJECTILE_VISUAL_LIMIT := 96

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
const GAIT_RUN_SPEED := 2.5
const GAIT_WALK_SPEED := 1.5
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
# The shoulder view must show the avatar's silhouette without letting its
# backpack fill the lower half of a 16:9 frame.
const FOLLOW_CAMERA_OFFSET := Vector3(0.79, 0.31, 3.15)
const FOLLOW_CAMERA_MARGIN := 0.14
const FOLLOW_AVATAR_MIN_DISTANCE := 0.72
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
		if not mesh_node.has_meta("full_body_mesh"):
			mesh_node.set_meta("full_body_mesh", mesh_node.mesh)
			mesh_node.set_meta("headless_mesh", _headless_mesh(mesh_node, skeleton, head))
		mesh_node.mesh = mesh_node.get_meta("headless_mesh" if hide_head else "full_body_mesh")

func _headless_mesh(node: MeshInstance3D, skeleton: Skeleton3D, head: int) -> Mesh:
	var source := node.mesh
	if source == null or node.skin == null:
		return source
	var head_binds := {}
	for bind in node.skin.get_bind_count():
		var bone := node.skin.get_bind_bone(bind)
		var bone_name := node.skin.get_bind_name(bind)
		if not bone_name.is_empty():
			bone = skeleton.find_bone(bone_name)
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
			for slot in int(influences):
				var index := vertex * int(influences) + slot
				if head_binds.has(bones[index]):
					weight += weights[index]
			if weight > 0.05:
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

func set_first_person(enabled: bool, shoulder := false) -> void:
	if first_person == enabled:
		return
	set_free_look(false)
	first_person = enabled
	third_person_view = enabled and shoulder
	_camera_focus_enabled = false
	_first_person_anchor = marker.position
	marker.visible = not enabled or third_person_view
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
	third_person_view = not third_person_view
	marker.visible = third_person_view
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
			_ciws_hinge = _ciws_body.get_meta("barrel_hinge", null)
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
	marker.visible = third_person_view or not first_person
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
			var box := AABB(Vector3(rect.position.x,0,rect.position.y), Vector3(rect.size.x,height,rect.size.y))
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
	var enabled := held and first_person and third_person_view and mounted_id < 0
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
	var sky_gradient := ProceduralSkyMaterial.new()
	# Keep the arena deliberately darker than its emissive paint.  The previous
	# mid-blue horizon and high ambient value flattened the voxel silhouettes
	# into the terrain, especially in GL Compatibility builds.
	sky_gradient.sky_top_color = Color("#020617")
	sky_gradient.sky_horizon_color = Color("#172d5c")
	sky_gradient.ground_horizon_color = sky_gradient.sky_horizon_color
	sky_gradient.ground_bottom_color = Color("#040817")
	sky_gradient.sun_angle_max = 6.0
	var sky := Sky.new()
	sky.sky_material = sky_gradient
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8ba9ee")
	env.ambient_light_energy = 0.38
	env.fog_enabled = true
	env.fog_light_color = Color("#16294f")
	env.fog_density = 0.021
	env.fog_sky_affect = 0.38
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
var _terrain_tiles := ""
var _bombs := {}
var _shots := {}
var _shot_tracks := {}
var _shot_pool: Array[Node3D] = []
var _tracks := {}
var _actor_points := {}
var _terrain: ArenaTerrainScript
var _models: ModelCatalog
var _shops_shown := {}
var _merchants := {}
var _map_width := 16
var _map_height := 16
var _activity_objects := {}
var _activity_ground: ActivityGroundMarks
var _spawn_preview: SpawnPreview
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
var _local_weapon_id := "knife"
var _first_person_arm: Node3D
var _viewmodel_moving := false
var _viewmodel_stride := 0.0
var _viewmodel_phase := 0.0
var _hammer_idle_weight := 1.0

func _process(delta: float) -> void:
	if is_instance_valid(_weapon_swap) and not _weapon_swap.advance(delta):
		_finish_weapon_swap()
	if is_instance_valid(_soldier_pose):
		_soldier_pose.pitch = first_person_pitch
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
		_first_person_arm.visible = first_person and not third_person_view and mounted_id < 0 and not is_instance_valid(_weapon_swap)
		_viewmodel_stride = move_toward(_viewmodel_stride, 1.0 if _viewmodel_moving else 0.0, delta * 6.0)
		_viewmodel_phase = fposmod(_viewmodel_phase + delta * 11.0, TAU)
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
	if first_person:
		_aim(_first_person_anchor)
		if _weapon_flash_time > 0 and is_instance_valid(_weapon_flash):
			_align_local_flash()
	else:
		_sync_render_camera()
	if _hit_feel != null:
		_hit_feel.advance_projected_numbers(delta)
	var focus := marker.position
	if _camera_focus_enabled and not first_person and is_instance_valid(_render_camera):
		focus = _render_camera.global_position - _render_camera.global_basis.z * _focus_distance
	var local_actor: Dictionary = _bar_actors.get(_bar_viewer_id, {})
	var in_field := first_person and _bar_viewer_hp > 0 and not _bar_viewer_id.is_empty() and str(local_actor.get("shopId", "")) == ""
	_activity_ground.update_focus(Vector2(focus.x, focus.z), in_field, in_field and not _bar_is_guardian(_bar_viewer_id))

func show_map(width: int, height: int, tiles: String) -> void:
	_bar_layout_frame = -1
	hide_spawn_preview()
	_map_width = width
	_map_height = height
	_terrain_tiles = tiles
	if _terrain != null:
		remove_child(_terrain)
		_terrain.queue_free()
	_terrain = ArenaTerrainScript.new()
	_terrain.name = "ArenaTerrain"
	_terrain.build(width, height, tiles)
	add_child(_terrain)


func ground_point(screen: Vector2) -> Vector3:
	var camera := get_node("TEMPORARY_CAMERA") as Camera3D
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
			if point.y <= obstacle_top(tile):
				return point
		return origin + direction * 8.0
	if absf(direction.y) < 0.0001:
		return origin
	var travel := -origin.y / direction.y
	return origin + direction * travel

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
		return ArenaTerrainScript.WALL_HEIGHT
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
			var code := _terrain_tiles.unicode_at(index) if index < _terrain_tiles.length() else 50
			var rect := Rect2(Vector2(tile),Vector2.ONE)
			if code != 50:
				var ground := ArenaTerrainScript.WALL_HEIGHT if code == 49 else 0.0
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

func shot_solution() -> Dictionary:
	var origin := _weapon_muzzle.global_position if is_instance_valid(_weapon_muzzle) else _sight_camera().global_position
	var direction := origin.direction_to(_sight_target())
	var offset := origin - _first_person_anchor
	return {"aim": atan2(direction.z, direction.x), "sight": [offset.x, origin.y, offset.z, asin(clampf(direction.y, -1, 1))]}

func _sight_target() -> Vector3:
	var camera := _sight_camera()
	var origin := camera.global_position
	var ray := -camera.global_basis.z.normalized()
	var distance := 128.0
	if ray.y < -0.0001 and origin.y > 0:
		distance = minf(distance, -origin.y / ray.y)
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
			var box := AABB(Vector3(rect.position.x,0,rect.position.y),Vector3(rect.size.x,height,rect.size.y))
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
		_aim(Vector3(world_point.x, 0, world_point.z))

func focus_camera(tile: Vector2) -> void:
	_camera_focus_enabled = true
	_aim(Vector3(tile.x, 0, tile.y))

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
	if hidden:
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
	_aim(Vector3(marker.position.x, 0, marker.position.z))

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
	return _first_person_arm

func _melee_arm_offset() -> Vector3:
	if _local_weapon_id == "activity_engineer_hammer":
		return Vector3(0.07,-0.24,-0.36) + HAMMER_IDLE_OFFSET * _hammer_idle_weight
	return Vector3(-0.018, -0.055, -0.16) if _local_weapon_id == "knife" else Vector3.ZERO

func _position_viewmodel() -> void:
	_first_person_arm.position = _melee_arm_offset() + Vector3(sin(_viewmodel_phase) * 0.018, cos(_viewmodel_phase * 2.0) * 0.012, 0.0) * _viewmodel_stride

func set_local_weapon(weapon_id: String, animate_swap := false) -> void:
	var next := weapon_id if not weapon_id.is_empty() else "knife"
	if marker == null:
		return
	if _weapon_pivot == null or not is_instance_valid(_weapon_pivot):
		if first_person and not third_person_view:
			_weapon_pivot = _ensure_first_person_arm().get_node("FirstPersonRightShoulder/FirstPersonWeaponSocket") as Node3D
			_first_person_arm.visible = true
		else:
			var skeleton := _find_skeleton(marker)
			if skeleton != null and CharacterArt.SOLDIER_MOTION.has(CharacterArt.SKINS[_local_role]) and third_person_view:
				_weapon_pivot = marker.get_node_or_null("SoldierGrip")
				if _weapon_pivot == null:
					_weapon_pivot = Node3D.new()
					_weapon_pivot.name = "SoldierGrip"
					_weapon_pivot.top_level = true
					marker.add_child(_weapon_pivot)
					_soldier_pose = SoldierPose.new()
					skeleton.add_child(_soldier_pose)
					_soldier_pose.bind(marker, _weapon_pivot)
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
	var previous_weapon := _local_weapon_id
	var retargeting := is_instance_valid(_weapon_swap)
	_finish_weapon_swap()
	var reference: Node3D
	var outgoing: Node3D
	if animate_swap and first_person and mounted_id < 0 and is_instance_valid(_held_weapon):
		reference = marker if third_person_view else _render_camera
		if not retargeting:
			var source := _held_weapon if third_person_view else _first_person_arm
			outgoing = WeaponMountTransition.capture(source, reference, _weapon_flash)
	_reset_weapon_action()
	_hammer_support = null
	_local_weapon_id = next
	_hammer_idle_weight = 1.0
	if is_instance_valid(_soldier_pose):
		_soldier_pose.active = third_person_view
		_soldier_pose.weapon = next
		_soldier_pose.action = ""
	_melee_probes.clear()
	if is_instance_valid(_first_person_arm):
		_first_person_arm.scale = Vector3.ONE * (0.72 if next in ["knife", "activity_engineer_hammer"] else 1.0)
		_first_person_arm.position = _melee_arm_offset()
	if _held_weapon != null and is_instance_valid(_held_weapon):
		_held_weapon.hide()
		_held_weapon.queue_free()
		_held_weapon = null
	if _weapon_flash != null and is_instance_valid(_weapon_flash):
		_weapon_flash.queue_free()
		_weapon_flash = null
	# Held props are normalized against their own footprint.  The previous values
	# made every firearm and the engineer hammer read as a two-handed world prop
	# instead of a hand-held item beside the character.
	var size := 0.34
	if next in ["rifle", "sniper", "slug_shotgun", "shotgun", "activity_engineer_laser"]:
		size = 0.44
	elif next == "activity_heavy_gatling":
		size = 0.56
	elif next == "knife":
		size = 0.32
	elif next == "activity_engineer_hammer":
		size = 0.36
	_held_weapon = _models.instantiate_any(["weapon_" + next], size)
	if _held_weapon == null:
		_held_weapon = WeaponArt.compose(next)
	_held_weapon.name = "HeldWeapon_" + next
	_held_weapon.position = Vector3.ZERO
	_held_weapon.rotation_degrees = Vector3.ZERO
	_weapon_pivot.add_child(_held_weapon)
	_mark_follow_avatar_geometry()
	# Limit the longest axis, including vertical hammer handles, in world units.
	# Imported character skeletons can carry scale, so compensate the socket too.
	var weapon_bounds := _models.model_bounds(_held_weapon)
	var longest := maxf(weapon_bounds.size.x, maxf(weapon_bounds.size.y, weapon_bounds.size.z))
	var socket_scale := _weapon_pivot.global_basis.get_scale().abs()
	var inherited_scale := maxf(socket_scale.x, maxf(socket_scale.y, socket_scale.z))
	var desired_length := float(ModelCatalogScript.Dimensions.LENGTHS.get("weapon_" + next, size))
	if first_person and not third_person_view:
		desired_length = float({"knife":0.40,"activity_engineer_hammer":0.54}.get(next,desired_length*0.77))
	if longest > 0.0001 and inherited_scale > 0.0001:
		_held_weapon.scale *= desired_length / (longest * inherited_scale)
	if next == "knife" and first_person and not third_person_view:
		_held_weapon.position = Vector3(-0.025, 0.065, 0.025)
		_held_weapon.rotation_degrees = Vector3(72, -10, 22)
	if is_instance_valid(_soldier_pose) and _soldier_pose.active:
		_soldier_pose.bind_magazine(_held_weapon)
		if next == "activity_engineer_hammer":
			_held_weapon.scale *= 1.45
			_held_weapon.position.y = 0.17
		elif next != "knife":
			_held_weapon.position = Vector3(0,0.05,-0.045)
	if next == "activity_engineer_hammer":
		if first_person and not third_person_view:
			_fit_two_handed_hammer()
		# The working face is the outer plane of the imported +X end cap.
		for offset in [Vector2.ZERO,Vector2(-0.14,-0.14),Vector2(-0.14,0.14),Vector2(0.14,-0.14),Vector2(0.14,0.14)]:
			_melee_probes.append(Vector3(0.37,0.34+offset.x,offset.y))
	elif next == "knife":
		for height in [0.30,0.54,0.77]:
			_melee_probes.append(Vector3(-0.04,height,0))
	_weapon_muzzle = null
	_weapon_recoil_detail = null
	_weapon_recoil_time = 0.0
	if next in ["knife", "activity_engineer_hammer"]:
		_begin_weapon_swap(reference, outgoing, previous_weapon)
		return
	_weapon_muzzle = Marker3D.new()
	_weapon_muzzle.name = "Muzzle"
	_held_weapon.add_child(_weapon_muzzle)
	var barrel_tip := (_models.model_bounds(_held_weapon).end.y - _held_weapon.position.y) / _held_weapon.scale.y
	_weapon_muzzle.position = Vector3(.09, barrel_tip, -.035) if next == "shotgun" else Vector3.UP * barrel_tip
	_weapon_recoil_detail = WeaponArt.add_recoil_detail(_held_weapon, next)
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
	var source := _held_weapon if third_person_view else _first_person_arm
	var incoming := WeaponMountTransition.capture(source, reference, _weapon_flash)
	if incoming == null:
		if outgoing != null:
			outgoing.free()
		return
	_weapon_swap = WeaponMountTransition.new()
	reference.add_child(_weapon_swap)
	_weapon_swap.begin(outgoing, incoming, previous_weapon, _local_weapon_id, not third_person_view)
	_held_weapon.hide()
	if not third_person_view:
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
		_first_person_arm.visible = first_person and not third_person_view and mounted_id < 0

func _fit_two_handed_hammer() -> void:
	# Extend only the shaft toward the pommel, keeping its head joint in place.
	for part in _held_weapon.find_children("*","MeshInstance3D",true,false):
		if part.get_aabb().size.y > 0.60:
			part.scale.y *= 1.94
			part.position.y -= 0.30
	var size := _held_weapon.scale * 0.82
	var rest := Basis(Vector3.UP,deg_to_rad(22)) * Basis(Vector3.BACK,deg_to_rad(16)) * Basis(Vector3.RIGHT,deg_to_rad(5)) * Basis(Vector3.UP,PI/2)
	_held_weapon.basis = _weapon_pivot.global_basis.orthonormalized().inverse() * _render_camera.global_basis.orthonormalized() * rest * Basis.from_scale(size)
	# Keep the rear grip in the existing right palm throughout the swing.
	_held_weapon.position = _weapon_pivot.to_local(_weapon_pivot.get_parent().get_node("FirstPersonHand").global_position) + _held_weapon.basis.y * 0.72
	_hammer_support = Node3D.new()
	_hammer_support.name = "HammerForwardGrip"
	_held_weapon.add_child(_hammer_support)
	_hammer_support.position = Vector3(0,-0.23,0)
	var art := MinecraftStyleModelsScript
	art._block(_hammer_support,"LeftPalm",Vector3(0,0,-0.078),Vector3(0.21,0.19,0.12),Color("#354052"))
	art._block(_hammer_support,"LeftFingers",Vector3(0.064,0,0.018),Vector3(0.095,0.17,0.14),Color("#cea07d"))
	art._block(_hammer_support,"LeftThumb",Vector3(-0.072,0.055,0.006),Vector3(0.095,0.085,0.14),Color("#dfa985"))
	_hammer_sleeve = art._block(_hammer_support,"LeftSleeve",Vector3.ZERO,Vector3(0.14,0.14,1),Color("#30394b"))
	_update_hammer_support()

func _update_hammer_support() -> void:
	var wrist := _hammer_support.to_global(Vector3(0,0,-0.15))
	var elbow := _render_camera.to_global(Vector3(-0.33,-0.47,-0.24))
	var direction := wrist - elbow
	if direction.length_squared() < 0.0001:
		return
	_hammer_sleeve.global_transform = Transform3D(Basis.looking_at(direction, _render_camera.global_basis.y) * Basis.from_scale(Vector3(0.75,0.75,direction.length())), (wrist+elbow)*0.5)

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
	var melee := weapon_id in ["knife", "activity_engineer_hammer"]
	var heavy := weapon_id in ["shotgun", "slug_shotgun", "sniper", "activity_heavy_gatling", "activity_technician_grenade", "activity_engineer_hammer"]
	_play_player_action_animation(marker, "melee_swing" if melee else "rifle_fire")
	var in_viewmodel := first_person and not third_person_view
	if in_viewmodel and weapon_id == "activity_engineer_hammer":
		# The lowered carry pose ends before the existing contact sweep samples the tool.
		_hammer_idle_weight = 0.0
		_position_viewmodel()
	_weapon_action_joint = _weapon_pivot.get_parent() as Node3D if in_viewmodel else _weapon_pivot
	_weapon_rest_position = _weapon_action_joint.position
	_weapon_rest_rotation = _weapon_action_joint.rotation_degrees
	_weapon_action = create_tween()
	if is_instance_valid(_soldier_pose) and _soldier_pose.active:
		_weapon_action.tween_interval(0.75 if heavy and melee else (0.42 if melee else 0.18))
	elif melee:
		var windup := Vector3(42,0,0) if heavy else Vector3(0,40,6)
		var strike := Vector3(-29,-20,0) if heavy else Vector3(2,-60,-12)
		var start_offset := Vector3(0.045,0.09,-0.02) if heavy else Vector3(-0.40,0.025,0)
		var end_offset := Vector3(-0.36,-0.28,-0.31) if heavy else Vector3(0.16,-0.015,-0.09)
		var lift := 0.24 if heavy else 0.065
		var sweep := 0.15 if heavy else 0.11
		_weapon_action.tween_property(_weapon_action_joint,"rotation_degrees",_weapon_rest_rotation+windup,lift).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_weapon_action.parallel().tween_property(_weapon_action_joint,"position",_weapon_rest_position+start_offset,lift).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_weapon_action.tween_property(_weapon_action_joint,"rotation_degrees",_weapon_rest_rotation+strike,sweep).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_weapon_action.parallel().tween_property(_weapon_action_joint,"position",_weapon_rest_position+end_offset,sweep).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if heavy and is_instance_valid(_hammer_support):
			_weapon_action.parallel().tween_property(_hammer_support,"position:y",-0.42,sweep).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_append_melee_recovery(heavy)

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
	var travel := 0.082 if _local_weapon_id == "rifle" else 0.035
	_weapon_recoil_detail.position.y = -travel * pow(_weapon_recoil_time / RECOIL_DETAIL_LIFE, 2.0)

func _append_melee_recovery(heavy: bool) -> void:
	_weapon_action.tween_interval(0.065 if heavy else 0.025)
	var recovery := 0.30 if heavy else 0.19
	_weapon_action.tween_property(_weapon_action_joint,"rotation_degrees",_weapon_rest_rotation,recovery).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_weapon_action.parallel().tween_property(_weapon_action_joint,"position",_weapon_rest_position,recovery).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if heavy and is_instance_valid(_hammer_support):
		_weapon_action.parallel().tween_property(_hammer_support,"position:y",-0.23,recovery)

func melee_points() -> PackedVector3Array:
	var probe_transform := _held_weapon.global_transform
	if _local_weapon_id == "activity_engineer_hammer" and first_person and not third_person_view:
		# Keep the original rest-to-contact geometry even while the displayed tool sits lower.
		probe_transform.origin -= _render_camera.global_basis * HAMMER_IDLE_OFFSET * _hammer_idle_weight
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

func melee_body_contact(body: Node3D, previous: PackedVector3Array, current: PackedVector3Array, radius: float) -> Dictionary:
	if not is_instance_valid(body):
		return {}
	var parts := body.find_children("*","MeshInstance3D",true,false)
	if body is MeshInstance3D:
		parts.append(body)
	for part in parts:
		var local: Transform3D = part.global_transform.affine_inverse()
		var margin := local.basis.get_scale().abs() * radius
		var box: AABB = part.get_aabb()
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
		_hammer_support.position.y = -0.23
	if _weapon_action != null and _weapon_action.is_valid():
		_weapon_action.kill()
	if is_instance_valid(_weapon_action_joint):
		_weapon_action_joint.rotation_degrees = _weapon_rest_rotation
		_weapon_action_joint.position = _weapon_rest_position
	_weapon_action_joint = null

func set_local_climb(direction: int, facing: Vector2) -> void:
	_viewmodel_moving = false
	if facing != Vector2.ZERO:
		marker.set_meta("player_target_yaw", atan2(facing.x, facing.y))
	_set_player_animation(marker, false, direction)

func obstacle_top(tile: Vector2i) -> float:
	if tile.x < 0 or tile.x >= _map_width or tile.y < 0 or tile.y >= _map_height:
		return 0.0
	var index := tile.y * _map_width + tile.x
	if index < _terrain_tiles.length() and _terrain_tiles.unicode_at(index) == 49:
		return ArenaTerrainScript.WALL_HEIGHT
	return float(_shop_wall_heights.get(tile, _activity_obstacle_heights.get(tile, _obstacle_heights.get(tile, 0.0))))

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
	return _hit_feel.present(reports, self, first_person and not third_person_view, impact_details)

func present_local_damage(damage: int, direction := Vector2.ZERO) -> void:
	_hit_feel.hurt(damage, direction)
	play_local_pose("hurt")

func play_local_pose(clip: String) -> void:
	if clip == "reload":
		_finish_weapon_swap()
	_play_player_action_animation(marker, clip)
	if clip == "reload" and first_person and not third_person_view and is_instance_valid(_weapon_pivot):
		_reset_weapon_action()
		_weapon_action_joint = _weapon_pivot.get_parent() as Node3D
		_weapon_rest_position = _weapon_action_joint.position
		_weapon_rest_rotation = _weapon_action_joint.rotation_degrees
		_weapon_action = create_tween()
		_weapon_action.tween_property(_weapon_action_joint, "rotation_degrees", _weapon_rest_rotation + Vector3(22, -21, 35), 0.22)
		_weapon_action.tween_interval(0.18)
		_weapon_action.tween_property(_weapon_action_joint, "rotation_degrees", _weapon_rest_rotation, 0.26)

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
	if first_person and third_person_view and mounted_id < 0:
		var orbit := Basis.IDENTITY
		if free_look:
			# Express the orbit in the aim camera's local space, with world-up yaw.
			var facing := Basis(Vector3.UP, PI + first_person_yaw + _orbit_angles.x) * Basis(Vector3.RIGHT, first_person_pitch + _orbit_angles.y)
			orbit = camera.global_basis.inverse() * facing
		var requested := orbit * FOLLOW_CAMERA_OFFSET + _render_camera.position
		var offset := requested * _follow_camera_fraction(camera.global_transform, requested)
		_render_camera.position = offset
		_render_camera.basis = orbit * Basis.looking_at(Vector3(0, 0, -8) - orbit.inverse() * offset)
		_render_camera.set_cull_mask_value(FOLLOW_AVATAR_LAYER, offset.length() >= FOLLOW_AVATAR_MIN_DISTANCE)

func _mark_follow_avatar_geometry() -> void:
	for item in marker.find_children("*", "GeometryInstance3D", true, false):
		var geometry := item as GeometryInstance3D
		geometry.layers = 1 << (FOLLOW_AVATAR_LAYER - 1)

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
				var box := AABB(Vector3(x, 0.0, z), Vector3(1.0, height, 1.0))
				fraction = minf(fraction, _camera_box_fraction(box.grow(FOLLOW_CAMERA_MARGIN), eye, goal))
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

func reticle_position(center: Vector2) -> Vector2:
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
		camera.rotation = Vector3(first_person_pitch, PI + first_person_yaw, 0)
		_focus_distance = 8.0
		_sync_render_camera()
		return
	camera.near = 0.05
	# Positive X places the camera on the avatar's right shoulder. Positive
	# back offset sits the camera behind the avatar, toward -tile y.
	camera.position = world_point + Vector3(_camera_side, _camera_height, -_camera_back)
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
		doors["%s,%s" % [int(door.get("x", 0)), int(door.get("y", 0))]] = true
	for y in h:
		for x in w:
			var tx := origin_x + x
			var ty := origin_y + y
			var rim := x == 0 or y == 0 or x == w - 1 or y == h - 1
			if doors.has("%s,%s" % [tx, ty]):
				_place_model_or_box(["shop_door"], 0.9, Vector3(0.9, 0.16, 0.9), Vector3(tx + 0.5, 0.12, ty + 0.5), Color(0.9, 0.72, 0.28))
			elif rim:
				var wall := _model_or_box(["shop_wall"], 1.0, Vector3(1.0, 1.7, 1.0), Color(0.55, 0.36, 0.22))
				var bounds := _models.model_bounds(wall)
				wall.position = Vector3(tx + 0.5, -bounds.position.y, ty + 0.5)
				_shop_wall_heights[Vector2i(tx, ty)] = bounds.size.y
				add_child(wall)
	var plaza := MarketPlazaScript.new()
	plaza.position = Vector3(origin_x, 0, origin_y)
	add_child(plaza)
	plaza.build(shop)

func show_merchants(rows: Array) -> void:
	var keep := {}
	for row in rows:
		var id := int(row.id)
		if id < 0 or id >= MarketPlazaScript.NAMES.size():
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
			if kind == "brick" or kind == "tree":
				var prop := ArenaTerrainScript.new()
				prop.build_prop(kind)
				_models.apply_dimensions(prop, "cell_" + kind, 0.86)
				mesh = prop
			else:
				mesh = _model_or_box(["cell_" + kind], 0.86, Vector3(0.86, 0.7, 0.86), _cell_color(kind))
			add_child(mesh)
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
		cell_mesh.position = Vector3(tx, float(cell_mesh.get_meta("ground_offset", 0.4)), ty)
	for id in _cells.keys():
		if not keep.has(str(id)):
			var mesh := _cells[id] as Node3D
			var tile := Vector2i(floori(mesh.position.x), floori(mesh.position.z))
			mesh.queue_free()
			_cells.erase(id)
			_obstacle_heights.erase(tile)
			obstacle_footprints.erase(tile)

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
		(_bombs[id] as Node3D).position = Vector3(float(bomb.get("x", 0)), 0.2, float(bomb.get("y", 0)))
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
	var cover := AABB(Vector3(rect.position.x, 0.0, rect.position.y), Vector3(rect.size.x, height, rect.size.y))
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
	for row in state.get("monsters", []):
		var id := "monster-%s" % str(int(row.id))
		var hp := int(row.get("hp", 0))
		if hp <= 0:
			var dying := _activity_objects.get(id) as Node3D
			if dying != null:
				var remaining := int(dying.get_meta("visual_hp", 0))
				if remaining > 0:
					_hit_feel._spawn_number({"target": id, "damage": remaining}, self)
			_dismantle_model(id)
			_monster_slide.erase(str(int(row.id)))
			continue
		keep[id] = true
		var kind := str(row.get("kind", "dog"))
		var hover := 0.9 if kind == "flying" else 0.0
		var mark_flyer: bool = kind == "flying" and row.get("ownerId") == "developer-showcase"
		if mark_flyer:
			hover = 4.0
		var dest := Vector3(float(row.get("x", 0)) + 0.5, hover, float(row.get("y", 0)) + 0.5)
		if row.has("posXMilli"):
			dest = Vector3(float(row.get("posXMilli", 0)) / 1000.0, hover, float(row.get("posYMilli", 0)) / 1000.0)
		_show_monster(id, kind, _slide_monster(str(int(row.id)), dest), _selected_monsters.has(int(row.get("id", -1))))
		var monster := _activity_objects[id] as Node3D
		var prior_hp := int(monster.get_meta("visual_hp", hp))
		monster.set_meta("visual_hp", hp)
		if hp < prior_hp:
			observed_hits[id] = prior_hp - hp
			monster_impact.emit(monster.global_position, prior_hp - hp)
			_play_monster_animation(monster, "hurt")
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
	_activity_ground.show_fire_zones(state.get("fireZones", []))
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
	var camera := _sight_camera()
	var screen := get_viewport().get_visible_rect().size * 0.5 if first_person else get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(screen)
	var hit: Variant = bounds.intersects_ray(origin, camera.project_ray_normal(screen))
	if hit == null or player.distance_to(Vector2(hit.x, hit.z)) > 2.6:
		return -1.0
	var distance := origin.distance_to(hit)
	return -1.0 if first_person and distance > 3.2 else distance

func _sight_camera() -> Camera3D:
	return get_node("TEMPORARY_CAMERA") as Camera3D if first_person and third_person_view and mounted_id < 0 else _render_camera

func aimed_monster_distance(id: int, reach: float) -> float:
	var body := _activity_objects.get("monster-%d"%id) as Node3D
	if body == null:
		return -1
	var camera := _sight_camera()
	var origin := camera.global_position
	var end := origin - camera.global_basis.z * reach
	if body.has_meta("flying_hit_parts"):
		# The wing tips move outside the bounds of the imported rest pose.
		if Geometry3D.get_closest_point_to_segment(body.global_position + Vector3.UP, origin, end).distance_squared_to(body.global_position + Vector3.UP) > 9.0:
			return -1.0
		var nearest := INF
		for mesh: MeshInstance3D in body.get_meta("flying_hit_parts"):
			var local_hit: Variant = mesh.get_aabb().intersects_segment(mesh.to_local(origin), mesh.to_local(end))
			if local_hit != null:
				nearest = minf(nearest, origin.distance_to(mesh.to_global(local_hit)))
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
		var error := dest - pos
		if error.length() >= 2.0:
			pos = dest
		else:
			# Follow the last observed speed, and close the snapshot gap within
			# about one tenth of a second. The body therefore moves on every
			# rendered frame instead of waiting for the next network sample.
			var travel := (velocity + error / 0.08) * delta
			if error.length_squared() > 0.0 and travel.dot(error) > 0.0 and travel.length() > error.length() + velocity.length() * delta:
				pos = dest
			else:
				pos += travel
		slide["pos"] = pos
		var object := _activity_objects.get("monster-%s" % str(monster_id)) as Node3D
		if object != null:
			object.position = pos
			var flat := Vector2(velocity.x, velocity.z)
			if flat.length_squared() > 0.04:
				object.rotation.y = atan2(flat.x, flat.y)
			var animator := object.get_node_or_null("AnimationPlayer") as AnimationPlayer
			if animator != null:
				if int(object.get_meta("monster_action_until", 0)) > Time.get_ticks_msec():
					continue
				var moving := pos.distance_squared_to(dest) > 0.002 or (Time.get_ticks_msec() - int(slide["time"]) < 160 and flat.length_squared() > 0.04)
				var clip: StringName = &"run" if moving and animator.has_animation(&"run") else &"idle"
				if animator.assigned_animation != clip:
					animator.play(clip, 0.10)

func _show_monster(id: String, kind: String, position: Vector3, selected: bool) -> void:
	var body: Node3D = _activity_objects.get(id) as Node3D
	if body != null and str(body.get_meta("monster_kind", "")) != kind:
		body.queue_free()
		_activity_objects.erase(id)
		body = null
	if body == null:
		body = _build_monster(kind)
		if kind == "flying":
			body.set_meta("flying_hit_parts", body.find_children("*", "MeshInstance3D", true, false))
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
	for child in body.get_children():
		if not (child is MeshInstance3D) or not child.has_meta("base_color"):
			continue
		var material := (child as MeshInstance3D).material_override as StandardMaterial3D
		var base: Color = child.get_meta("base_color")
		material.albedo_color = base.lightened(0.45) if selected else base

const GALLERY_CLIPS := {
	"idle":"待机", "run":"前跑", "back_run":"后退", "strafe_left":"左移", "strafe_right":"右移",
	"rifle_ready":"持枪待机", "armed_run":"持枪前跑", "armed_back_run":"持枪后退", "armed_strafe_left":"持枪左移", "armed_strafe_right":"持枪右移",
	"rifle_fire":"射击", "reload":"换弹", "melee_swing":"近战挥击", "jump":"跳跃", "land":"落地",
	"hurt":"受击", "idle_001":"原始待机", "run_001":"原始跑步", "climb_001":"攀爬", "swim_001":"游泳",
}

func _build_animation_gallery(gallery: Node3D) -> void:
	var slot := 0
	for clip: String in GALLERY_CLIPS:
		var model := _player_model(slot % CharacterArt.SKINS.size())
		gallery.add_child(model)
		var x := float(slot % 5 - 2)*3.2
		var z := -floorf(slot/5.0)*3.6
		model.position = Vector3(x,-_models.model_bounds(model).position.y,z)
		if clip.begins_with("armed_") or clip in ["rifle_ready","rifle_fire","reload","melee_swing"]:
			var skeleton := _find_skeleton(model)
			if skeleton != null:
				var socket := _rig_weapon_socket(model,skeleton)
				var weapon_key := "weapon_knife" if clip == "melee_swing" else "weapon_rifle"
				var weapon := _models.instantiate_any([weapon_key],0.45)
				if weapon != null:
					socket.add_child(weapon)
					weapon.scale /= socket.global_basis.get_scale().abs()
		var name_in_rig := clip if clip.ends_with("_001") else "combat/" + clip
		_gallery_loop(model,name_in_rig)
		_gallery_label(gallery,GALLERY_CLIPS[clip],Vector3(x,2.15,z))
		slot += 1
	var row := 4
	for kind: String in ["dog","heavy","flying"]:
		var clips := ["idle","attack","hurt"] if kind == "flying" else ["idle","run","attack","hurt"]
		for i in clips.size():
			var model := _build_monster(kind)
			gallery.add_child(model)
			var x := (i-1.5)*3.2
			var z := -row*3.6
			model.position = Vector3(x,1.0 if kind=="flying" else 0.0,z)
			_gallery_loop(model,clips[i])
			var creature := str({"dog":"机械犬","heavy":"重装怪","flying":"飞龙"}[kind])
			var action := str({"idle":"振翅" if kind=="flying" else "待机","run":"奔跑","attack":"攻击","hurt":"受击"}[clips[i]])
			_gallery_label(gallery,creature+" · "+action,Vector3(x,2.6 if kind=="flying" else 2.1,z))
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
	model.queue_free()

func _dismantle_model(id: String) -> void:
	if not _activity_objects.has(id):
		return
	var model := _activity_objects[id] as Node3D
	_activity_objects.erase(id)
	if model == null or not is_instance_valid(model):
		return
	_hit_feel.forget_target(model)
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
			"velocity": Vector3(cos(angle) * spread, 1.55 + float(index % 5) * 0.19, sin(angle) * spread),
			"spin": Vector3(3.5 + float(index % 3), -4.0 + float(index % 5), 2.0 + float(index % 4)),
			"born": now,
			"base": base,
		})
		index += 1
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
		if piece.position.y < 0.035:
			piece.position.y = 0.035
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

func _play_monster_animation(monster: Node3D, action: String) -> void:
	var animator := _find_animation_player(monster)
	if animator == null or not animator.has_animation(StringName(action)):
		return
	var clip := animator.get_animation(StringName(action))
	if clip == null:
		return
	animator.play(StringName(action), 0.035)
	monster.set_meta("monster_action_until", Time.get_ticks_msec() + int(clip.length * 1000.0))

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
	var hinge := model.get_meta("barrel_hinge", null) as Node3D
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
	var camera := _sight_camera()
	var screen := get_viewport().get_visible_rect().size * .5
	var origin := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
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

func show_actors(points: Dictionary, focus: Vector3, now_ms: int, climbing := {}, aiming := {}, fallen := {}, running_by_actor := {}) -> void:
	_bar_layout_frame = -1
	var keep := {}
	for id in points.keys():
		keep[str(id)] = true
		if not _tracks.has(str(id)):
			_tracks[str(id)] = Blender.new()
		var point: Vector3 = points[id]
		(_tracks[str(id)] as Blender).push(now_ms, point)
		if not _others.has(str(id)):
			# The server assigns AI IDs with the bot- prefix.  They deliberately use
			# the neutral default skin; the local player's selected block-style skin
			# is still created through use_local_role.
			var role := -1 if str(id).begins_with("bot-") else _role_index_for(str(id))
			var mesh := _player_model(role)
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
			var nominal := GAIT_RUN_SPEED if bool(running_by_actor.get(id, true)) else GAIT_WALK_SPEED
			actor.set_meta("gait_pace", gait_playback_rate(motion.length() / elapsed / nominal))
			actor.set_meta("last_motion", motion)
			actor.set_meta("last_motion_ms", now_ms)
		var recent_motion: Vector2 = actor.get_meta("last_motion", Vector2.ZERO)
		var moving_recently := now_ms - int(actor.get_meta("last_motion_ms", -10000)) <= 260
		if aiming.has(id):
			actor.set_meta("observed_facing", Vector2.from_angle(float(aiming[id])))
		var rest_scale: Vector3 = actor.get_meta("rest_scale", actor.scale)
		actor.scale = rest_scale * appear_scale(now_ms - int(actor.get_meta("appear_ms", now_ms - ACTOR_APPEAR_MS)))
		_set_player_motion(actor, recent_motion if moving_recently else Vector2.ZERO, int(climbing.get(str(id), 0)), bool(running_by_actor.get(id, true)))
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
			if CharacterArt.SOLDIER_MOTION.has(CharacterArt.SKINS[_local_role]) and absf(direction.cross(look_forward)) > 0.40:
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
	var armed := model == marker and not _local_weapon_id in ["knife", "activity_engineer_hammer", "activity_technician_grenade"]
	if armed:
		idle = "rifle_ready"
	var walk := CharacterArt.walk_name(locomotion)
	if moving and not running and animation_player.has_animation("combat/" + str(walk)):
		locomotion = str(walk)
	var motion_clip := "armed_" + locomotion if moving and armed else locomotion
	var wanted := _find_animation_name(animation_player, "climb" if climb != 0 else (motion_clip if moving else idle))
	if wanted == &"" and moving and climb == 0:
		wanted = _find_animation_name(animation_player, locomotion)
		if wanted == &"":
			wanted = _find_animation_name(animation_player, "run")
	if wanted == &"":
		wanted = _find_animation_name(animation_player, "idle")
	if wanted == &"":
		return
	if is_instance_valid(legs) and legs.is_covering():
		legs.retarget(animation_player.get_animation(wanted) if moving and climb == 0 else null)
		if action_active:
			return
		legs.finish()
	var playback_key := "%s:%d:%s" % [wanted, climb, str(backward)]
	if str(model.get_meta("player_animation", "")) == playback_key and animation_player.assigned_animation == wanted:
		_apply_gait_rate(animation_player, model, moving and climb == 0)
		return
	var animation := animation_player.get_animation(wanted)
	if not moving and climb == 0:
		# Sample a planted standing pose once. Actions can still animate over it.
		animation_player.play(wanted, 0)
		animation_player.seek(0, true)
		if animation_player.speed_scale > 0.0:
			animation_player.speed_scale = 1.0
		animation_player.pause()
	elif climb == 0:
		animation.loop_mode = Animation.LOOP_LINEAR
		var phase := -1.0
		if moving and model.get_meta("walking_loop", false) and animation_player.is_playing():
			phase = fposmod(animation_player.current_animation_position / maxf(animation_player.current_animation_length,0.001),1.0)
		animation_player.play(wanted, 0.12)
		if phase >= 0:
			animation_player.seek(phase * animation.length)
	else:
		animation.loop_mode = Animation.LOOP_NONE
		var speed := animation.length / (0.55 if climb > 0 else 0.45)
		animation_player.play(wanted, 0.06, speed if climb > 0 else -speed, climb < 0)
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
	if model == marker and is_instance_valid(_soldier_pose) and _soldier_pose.active and purpose in ["rifle_fire","reload","melee_swing"]:
		_soldier_pose.start("hammer" if purpose == "melee_swing" and _local_weapon_id == "activity_engineer_hammer" else purpose)
		return
	var animation_player := _find_animation_player(model)
	if animation_player == null:
		return
	var clip := _find_animation_name(animation_player, purpose)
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
	animation_player.stop(true)
	animation_player.play(clip, 0.04)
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
