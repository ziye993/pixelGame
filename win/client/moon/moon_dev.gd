extends Node3D

## P1 moon dev scene (res://moon/moon_dev.tscn). It does not touch the live game.
## WASD move, Shift run, Q/E turn, Tab switch top-down / third-person,
## 1-5 jump to site alpha / site beta / face seam / cube corner / pole.

const MoonWorld := preload("res://moon/moon_world.gd")
const Walker := preload("res://moon/moon_walker.gd")
const Rig := preload("res://moon/moon_camera_rig.gd")
const Geo := preload("res://moon/moon_geometry.gd")

## Review spots: site centres come from the baked manifest.
const SPOTS := {
	"seam": Vector3(1.0, 0.12, 1.0),
	"corner": Vector3(1.0, 1.0, 1.0),
	"pole": Vector3(0.0, 1.0, 0.0),
}
const PROPS := [
	# model, offset in the site plane (east, north) metres, footprint metres, yaw degrees
	["res://mold/activity/human_defender_lander.glb", Vector2(0, 0), 3.6, 0.0],
	["res://mold/activity/structure_machine_gun.glb", Vector2(9, 4), 1.6, 30.0],
	["res://mold/activity/structure_anti_air_gun.glb", Vector2(-8, 6), 2.0, -20.0],
	["res://mold/activity/construction_terminal.glb", Vector2(5, -8), 1.4, 0.0],
	["res://mold/activity/monster_heavy.glb", Vector2(-14, -12), 2.4, 140.0],
	["res://mold/activity/monster_dog.glb", Vector2(-18, -6), 1.3, 120.0],
]

var world: Node3D
var walker: CharacterBody3D
var rig: Node3D
var hud := Label.new()
var sun := DirectionalLight3D.new()
var world_environment := WorldEnvironment.new()
var manual := true

func _ready() -> void:
	if world == null:
		setup()

func setup(start := "site_alpha") -> bool:
	_environment()
	world = MoonWorld.new()
	world.name = "Moon"
	add_child(world)
	if not world.setup():
		return false
	for site in world.data.sites:
		_place_props(site)
	walker = Walker.new()
	walker.world = world
	add_child(walker)
	rig = Rig.new()
	rig.target = walker
	rig.world = world
	add_child(rig)
	go_to(start)
	hud.position = Vector2(12, 10)
	var layer := CanvasLayer.new()
	layer.add_child(hud)
	add_child(layer)
	return true

func spot_dir(spot: String) -> Vector3:
	var site: Dictionary = world.data.site(spot)
	if not site.is_empty():
		return Vector3(site.dir[0], site.dir[1], site.dir[2]).normalized()
	return SPOTS.get(spot, SPOTS.pole).normalized()

func go_to(spot: String) -> void:
	var dir := spot_dir(spot)
	var hint := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	if not world.data.site(spot).is_empty():
		# Stand 9 m south of the lander, facing it.
		dir = (dir * world.data.radius + Geo.frame(dir, hint).z * 9.0).normalized()
	walker.spawn(dir, hint)
	rig.reset_frame(hint)
	world.ensure_collision_around(walker.global_position)
	rig.refresh()

func _process(_delta: float) -> void:
	if world == null or rig == null:
		return
	if manual:
		walker.input_vector = Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
		walker.turn_input = float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
		walker.running = Input.is_physical_key_pressed(KEY_SHIFT)
	world.update(rig.camera.global_position)
	orient_sky()
	var address := Geo.dir_to_face(walker.global_position.normalized(), world.data.cells)
	hud.text = "%d fps | face %d (%.0f, %.0f) | chunks visible %d (L0 %d, L1 %d, L2 %d) veg %d col %d queued %d | %s | world %s" % [
		Engine.get_frames_per_second(), address.face, address.i, address.j, world.stats.visible, world.stats.lod0,
		world.stats.lod1, world.stats.lod2, world.stats.vegetation, world.stats.collision, world.stats.queued,
		"top-down" if rig.top_down else "third-person", world.data.world_hash.substr(0, 12)]

## The procedural sky is world-fixed (zenith = +Y); turn it so its zenith is the
## local up at the camera.
func orient_sky() -> void:
	var up: Vector3 = rig.camera.global_position.normalized()
	world_environment.environment.sky_rotation = Geo.transport(Basis.IDENTITY, up).get_euler()

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_TAB:
			rig.top_down = not rig.top_down
		KEY_1:
			go_to("site_alpha")
		KEY_2:
			go_to("site_beta")
		KEY_3:
			go_to("seam")
		KEY_4:
			go_to("corner")
		KEY_5:
			go_to("pole")

func _environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#3d7fd6")
	sky_material.sky_horizon_color = Color("#bfe3f5")
	# Below the local horizon a small planet shows sky, not ground.
	sky_material.ground_horizon_color = Color("#bfe3f5")
	sky_material.ground_bottom_color = Color("#bfe3f5")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("#cfe6f2")
	environment.fog_density = 0.0004
	environment.fog_sky_affect = 0.0
	world_environment.environment = environment
	add_child(world_environment)
	# The sun is fixed in world space, so the far side of the moon is night.
	sun.light_color = Color("#fff1d6")
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.look_at_from_position(Vector3(2.0, 3.0, 4.0), Vector3.ZERO, Vector3.UP)
	add_child(sun)

## Block-style PixDog models on the site's plane: every prop shares the site
## normal as up, as structures will inside a site chart (design doc §4.6).
func _place_props(site: Dictionary) -> void:
	var dir := Vector3(site.dir[0], site.dir[1], site.dir[2]).normalized()
	var basis := Geo.frame(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD)
	var origin: Vector3 = dir * (world.data.radius + float(site.height_m))
	for prop in PROPS:
		var scene := load(prop[0]) as PackedScene
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		var holder := Node3D.new()
		holder.add_child(model)
		var box := _bounds(model, Transform3D.IDENTITY)
		var footprint := maxf(box.size.x, box.size.z)
		var scale_factor := float(prop[2]) / maxf(footprint, 0.01)
		model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * scale_factor
		model.scale = Vector3.ONE * scale_factor
		var offset: Vector2 = prop[1]
		var spot_basis := Basis(basis.y, deg_to_rad(float(prop[3]))) * basis
		holder.transform = Transform3D(spot_basis, origin + basis.x * offset.x - basis.z * offset.y)
		add_child(holder)

func _bounds(node: Node, parent: Transform3D) -> AABB:
	var result := AABB()
	var first := true
	var xform := parent
	if node is Node3D:
		xform = parent * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		result = xform * (node as MeshInstance3D).mesh.get_aabb()
		first = false
	for child in node.get_children():
		var inner := _bounds(child, xform)
		if inner.size == Vector3.ZERO:
			continue
		result = inner if first else result.merge(inner)
		first = false
	return result
