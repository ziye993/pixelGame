extends SceneTree

const View = preload("res://presentation/temporary_view.gd")
const MAP_SIZE := 32
const CAMERA_POSITION := Vector3(17.6, 2.6, 22.3)
const CAMERA_TARGET := Vector3(17.1, 0.95, 15.9)


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		push_error("Pass an output directory with the normal renderer.")
		quit(1)
		return
	var output: String = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		push_error("Could not create the night exposure evidence directory.")
		quit(1)
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(2560, 1440)
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var view := View.new()
	viewport.add_child(view)
	view.build()
	view.set_process(false)
	view.show_map(MAP_SIZE, MAP_SIZE, _tiles())
	view.use_local_role(3)
	view.place(Vector3(16.5, 0.0, 17.2))
	view.marker.rotation.y = 0.15
	view.marker.show()
	view.set_local_weapon("activity_engineer_laser")
	view.set_local_player_motion(Vector2.ZERO)
	view.show_activity({
		"phase": "extraction", "shipX": 13, "shipY": 10, "shipHp": 10000,
		"buildHalfExtent": 8,
		"fireZones": [{"id": 1, "xMilli": 18050, "yMilli": 17950}],
		"monsters": [{"id": 1, "kind": "heavy", "x": 19, "y": 16, "hp": 90}],
		"supplyPackages": [{"id": 1, "x": 19, "y": 19, "hp": 1000}],
	})
	view.get_node("ActivityGroundMarks").update_focus(Vector2(17.6, 18.8), true, true)
	var animation := view.marker.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation != null and animation.is_playing():
		animation.seek(0.33, true)
		animation.pause()
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.fov = 65.0
	camera.position = CAMERA_POSITION
	camera.look_at(CAMERA_TARGET)
	camera.make_current()
	var light := view.get_node("TEMPORARY_LIGHT") as DirectionalLight3D
	var environment := (view.find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment).environment
	var default_exposure := environment.tonemap_exposure
	var default_ambient := environment.ambient_light_energy
	var variants := [
		["default", default_exposure, default_ambient],
		["exposure-083", 0.83, default_ambient],
		["exposure-093", 0.93, default_ambient],
		["ambient-032", default_exposure, 0.32],
		["ambient-040", default_exposure, 0.40],
	]
	for row: Array in variants:
		environment.tonemap_exposure = row[1]
		environment.ambient_light_energy = row[2]
		if not await _capture(viewport, output.path_join("1440-" + row[0] + ".png")):
			quit(1)
			return
	environment.tonemap_exposure = default_exposure
	environment.ambient_light_energy = default_ambient
	viewport.size = Vector2i(960, 540)
	light.shadow_enabled = false
	if not await _capture(viewport, output.path_join("960-low.png")):
		quit(1)
		return
	print("NIGHT_EXPOSURE_RENDER_OK exposure=", default_exposure, " ambient=", default_ambient)
	quit()


func _tiles() -> String:
	var tiles := ""
	for z in MAP_SIZE:
		for x in MAP_SIZE:
			var water := x in [20, 21] and z not in [16, 17]
			var wall := z in [12, 16] and x in [13, 14, 15, 24, 25, 26]
			tiles += "2" if water else ("1" if wall else "0")
	return tiles


func _capture(viewport: SubViewport, path: String) -> bool:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var frame := viewport.get_texture().get_image()
	if frame == null or frame.save_png(path) != OK:
		push_error("Could not render " + path)
		return false
	return true
