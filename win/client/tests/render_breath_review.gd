extends SceneTree
## Flying monster breathing three voxel fireballs at fire patches.
## Args after --: output png, seconds after the attack starts.

const CreatureArt = preload("res://presentation/voxel_creature_art.gd")
const Fireballs = preload("res://presentation/voxel_fireballs.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#101830")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8ba9ee")
	env.environment.ambient_light_energy = 0.5
	env.environment.glow_enabled = true
	env.environment.glow_intensity = 0.8
	root.add_child(env)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	floor.mesh = plane
	root.add_child(floor)
	var dragon := CreatureArt.compose("flying")
	root.add_child(dragon)
	dragon.position = Vector3(0, 0.9, 0)
	var fire: Node3D = Fireballs.new()
	root.add_child(fire)
	var player := dragon.find_child("AnimationPlayer", true, false) as AnimationPlayer
	player.play(&"attack")
	await process_frame
	var targets := [Vector3(0, .15, 4.6), Vector3(-1, .15, 6.3), Vector3(1, .15, 6.3)]
	var mouth_at := func() -> Vector3: return (dragon.find_child("Mouth", true, false) as Node3D).global_position
	for index in 3:
		fire.launch(Vector3.ZERO, targets[index], CreatureArt.FLYER_BREATH_AT + index * 0.07)
	# Re-aim launches at the real mouth once the clip has posed the head.
	await create_timer(CreatureArt.FLYER_BREATH_AT - 0.02).timeout
	for ball in fire._balls:
		ball.from = mouth_at.call()
	await create_timer(float(args[1]) - CreatureArt.FLYER_BREATH_AT + 0.02).timeout
	var camera := Camera3D.new()
	camera.fov = 50
	root.add_child(camera)
	camera.look_at_from_position(Vector3(-6.5, 2.6, 3.2), Vector3(0, 1.0, 3.4))
	camera.current = true
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(args[0])
	quit(0)
