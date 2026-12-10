extends SceneTree

# Studio turnaround of every player skin, for character art review.
#   PIXELGAME_CHECK=res://tests/render_character_lineup.gd godot --path client --script res://tests/run_check.gd -- [tag]
#   env: PIXELGAME_LINEUP_ANIM (default "combat/idle"), PIXELGAME_LINEUP_TIME (seconds into the clip),
#        PIXELGAME_LINEUP_YAW (degrees, default 0 = facing camera), PIXELGAME_LINEUP_SKINS (comma list of indices),
#        PIXELGAME_LINEUP_CLOSE=1 (head-and-torso framing)
# Output: win/run/perspective-review/lineup-<tag>.png

const Art = preload("res://presentation/voxel_character_art.gd")

func _initialize() -> void:
	call_deferred("_render")

func _render() -> void:
	root.size = Vector2i(1800, 900)
	var args := OS.get_cmdline_user_args()
	var tag := "default" if args.is_empty() else str(args[0])
	var anim := OS.get_environment("PIXELGAME_LINEUP_ANIM")
	if anim.is_empty():
		anim = "combat/idle"
	var at := float(OS.get_environment("PIXELGAME_LINEUP_TIME"))
	var yaw := float(OS.get_environment("PIXELGAME_LINEUP_YAW"))
	var close := OS.get_environment("PIXELGAME_LINEUP_CLOSE") == "1"
	var picks: Array = []
	var skins_env := OS.get_environment("PIXELGAME_LINEUP_SKINS")
	# PIXELGAME_LINEUP_TIMES="0,0.4,0.8": one skin (first of SKINS) at each time, as a filmstrip.
	var times: Array = []
	for part in OS.get_environment("PIXELGAME_LINEUP_TIMES").split(",", false):
		times.append(float(part))
	if skins_env.is_empty():
		for i in Art.SKINS.size():
			picks.append(i)
	else:
		for part in skins_env.split(","):
			picks.append(int(part))

	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#1c2030")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8a90b0")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = environment
	world.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 30, 0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -140, 0)
	fill.light_energy = 0.35
	fill.light_color = Color("#9fb6ff")
	world.add_child(fill)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 10)
	floor.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#2a2f42")
	floor.material_override = floor_mat
	world.add_child(floor)

	var catalog := ModelCatalog.new()
	var spacing := 1.25
	if not times.is_empty():
		var only: int = picks[0]
		picks.clear()
		for i in times.size():
			picks.append(only)
	var count := picks.size()
	for n in count:
		var model := Art.instantiate(int(picks[n]), catalog)
		if model == null:
			print("LINEUP skin %d failed to load" % picks[n])
			continue
		world.add_child(model)
		model.position = Vector3((n - (count - 1) * 0.5) * spacing, 0, 0)
		model.rotation_degrees.y = yaw
		var animator := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if animator != null and not animator.has_animation(StringName(anim)):
			print("LINEUP missing clip %s; has %s" % [anim, animator.get_animation_list()])
		if animator != null and animator.has_animation(StringName(anim)):
			animator.play(StringName(anim))
			animator.seek(float(times[n]) if not times.is_empty() else at, true)
			animator.pause()
	var camera := Camera3D.new()
	world.add_child(camera)
	var width := count * spacing
	if close:
		camera.fov = 30
		camera.position = Vector3(0, 1.3, maxf(1.6, width * 0.75))
		camera.look_at(Vector3(0, 1.2, 0))
	else:
		camera.fov = 30
		camera.position = Vector3(0, 0.95, maxf(2.6, width * 0.98))
		camera.look_at(Vector3(0, 0.82, 0))
	camera.current = true
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://../run/perspective-review")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/lineup-%s.png" % [dir, tag]
	frame.save_png(path)
	print("LINEUP saved %s" % path)
	quit(0)
