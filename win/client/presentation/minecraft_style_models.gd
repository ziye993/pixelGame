extends RefCounted
class_name MinecraftStyleModels

## Original block-style character and creature meshes.  They intentionally use
## simple primitive geometry rather than Mojang game assets, so they can ship
## with this project without importing Minecraft textures or models.

static func player(role: int) -> Node3D:
	var root := Node3D.new()
	root.name = "MinecraftStylePlayer"
	var shirts := [Color("3f72c7"), Color("c34a42"), Color("d5a526")]
	# Negative is the neutral, default skin used by simple AI players.
	var shirt: Color = Color("607d8b") if role < 0 else shirts[posmod(role, shirts.size())]
	var skin := Color("d9a67d")
	_block(root, "LegLeft", Vector3(-0.14, 0.32, 0.0), Vector3(0.22, 0.64, 0.22), Color("31496d"))
	_block(root, "LegRight", Vector3(0.14, 0.32, 0.0), Vector3(0.22, 0.64, 0.22), Color("31496d"))
	_block(root, "Body", Vector3(0.0, 0.91, 0.0), Vector3(0.52, 0.54, 0.26), shirt)
	_block(root, "ArmLeft", Vector3(-0.39, 0.91, 0.0), Vector3(0.20, 0.58, 0.22), shirt)
	var right_arm := _block(root, "ArmRight", Vector3(0.39, 0.91, 0.0), Vector3(0.20, 0.58, 0.22), shirt)
	# This is intentionally a child of the animated arm, rather than the player
	# root.  Gameplay still owns weapon selection/firing; this only gives the
	# block character a visual hand mount that follows its arm motion.
	var hand_socket := Node3D.new()
	hand_socket.name = "RightHandWeaponSocket"
	_block(right_arm, "RightHand", Vector3(0, -0.29, 0), Vector3(0.19, 0.17, 0.20), skin)
	hand_socket.position = Vector3(0.0, -0.31, 0.08)
	hand_socket.rotation.x = PI / 2.0
	right_arm.add_child(hand_socket)
	_block(root, "VoxelHead", Vector3(0.0, 1.40, 0.0), Vector3(0.46, 0.46, 0.42), skin)
	_block(root, "Hair", Vector3(0.0, 1.62, -0.02), Vector3(0.48, 0.10, 0.44), Color("4b2b1b"))
	_block(root, "EyeLeft", Vector3(-0.12, 1.43, 0.216), Vector3(0.075, 0.075, 0.012), Color("3e93ce"))
	_block(root, "EyeRight", Vector3(0.12, 1.43, 0.216), Vector3(0.075, 0.075, 0.012), Color("3e93ce"))
	_add_player_animations(root)
	return root

## Camera-space block arm for first person. It is visual-only; weapon gameplay
## and aiming remain in the existing presenter.
static func first_person_arm(role := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "FirstPersonBlockArm"
	var shoulder := Node3D.new()
	shoulder.name = "FirstPersonRightShoulder"
	shoulder.position = Vector3(0.34, -0.33, -0.33)
	shoulder.rotation_degrees = Vector3(110.0, 0.0, -12.0)
	root.add_child(shoulder)
	var accent: Color = [Color("#29b6ff"), Color("#fa5150"), Color("#ffc653"), Color("#fc35a4"), Color("#b7bb47"), Color("#e6e0ed")][posmod(role, 6)]
	_block(shoulder, "FirstPersonArm", Vector3(0.012, -0.15, 0.012), Vector3(0.115, 0.30, 0.125), Color("#25253d"))
	_block(shoulder, "ForearmPlate", Vector3(0.02, -0.177, -0.058), Vector3(0.095, 0.19, 0.04), Color("#4f506b"))
	_block(shoulder, "WristBand", Vector3(0.008, -0.254, 0.008), Vector3(0.13, 0.04, 0.14), accent)
	_block(shoulder, "FirstPersonHand", Vector3(0.0, -0.335, 0.0), Vector3(0.12, 0.12, 0.13), Color("d9a67d"))
	_block(shoulder, "Glove", Vector3(0.0, -0.328, -0.06), Vector3(0.13, 0.09, 0.036), Color("#2c3045"))
	var hand_socket := Node3D.new()
	hand_socket.name = "FirstPersonWeaponSocket"
	hand_socket.position = Vector3(0.0, -0.37, 0.04)
	hand_socket.basis = shoulder.basis.inverse() * Basis(Vector3.RIGHT, -PI / 2.0)
	shoulder.add_child(hand_socket)
	return root

static func monster(kind: String) -> Node3D:
	var result: Node3D
	match kind:
		"flying":
			result = _dragon()
			result.scale = Vector3.ONE * 0.40
		"heavy":
			result = _spider()
			result.scale = Vector3.ONE * 0.62
		_:
			result = _sheep()
			result.scale = Vector3.ONE * 0.97
	return result

static func set_local_head_visible(root: Node3D, visible: bool) -> void:
	var head := root.find_child("VoxelHead", true, false) as Node3D
	if head != null:
		head.visible = visible
	for name in ["Hair", "EyeLeft", "EyeRight"]:
		var part := root.find_child(name, true, false) as Node3D
		if part != null:
			part.visible = visible

static func _dragon() -> Node3D:
	var root := Node3D.new()
	root.name = "EnderStyleDragon"
	var dark := Color("171328")
	var purple := Color("6c3cc2")
	_block(root, "Body", Vector3(0, 0.62, 0), Vector3(0.56, 0.40, 1.08), dark)
	_block(root, "Head", Vector3(0, 0.70, 0.72), Vector3(0.46, 0.36, 0.45), dark)
	_block(root, "Snout", Vector3(0, 0.61, 1.00), Vector3(0.30, 0.18, 0.22), dark)
	_block(root, "EyeLeft", Vector3(-0.15, 0.76, 0.96), Vector3(0.07, 0.07, 0.018), purple)
	_block(root, "EyeRight", Vector3(0.15, 0.76, 0.96), Vector3(0.07, 0.07, 0.018), purple)
	_block(root, "TailA", Vector3(0, 0.60, -0.82), Vector3(0.30, 0.26, 0.64), dark)
	_block(root, "TailB", Vector3(0, 0.55, -1.24), Vector3(0.18, 0.18, 0.36), dark)
	_block(root, "WingLeft", Vector3(-0.82, 0.72, -0.02), Vector3(1.18, 0.09, 0.58), dark)
	_block(root, "WingRight", Vector3(0.82, 0.72, -0.02), Vector3(1.18, 0.09, 0.58), dark)
	_add_creature_idle(root, ["WingLeft", "WingRight"], 18.0)
	return root

static func _spider() -> Node3D:
	var root := Node3D.new()
	root.name = "BlockSpider"
	var black := Color("1b1a1e")
	var red := Color("e64045")
	_block(root, "Body", Vector3(0, 0.38, -0.10), Vector3(0.76, 0.42, 0.72), black)
	_block(root, "Head", Vector3(0, 0.34, 0.43), Vector3(0.68, 0.38, 0.46), black)
	for side in [-1.0, 1.0]:
		for row in 4:
			var z := -0.38 + float(row) * 0.25
			_block(root, "Leg_%d_%d" % [int(side), row], Vector3(side * 0.63, 0.23, z), Vector3(0.76, 0.13, 0.13), black)
		for eye in [-0.19, -0.06, 0.06, 0.19]:
			_block(root, "Eye_%s_%s" % [str(side), str(eye)], Vector3(eye, 0.39, 0.666), Vector3(0.08, 0.08, 0.014), red)
	_add_creature_idle(root, ["Body", "Head"], 4.0)
	return root

static func _sheep() -> Node3D:
	var root := Node3D.new()
	root.name = "BlockSheep"
	var wool := Color("eee9dd")
	var face := Color("b8a28c")
	_block(root, "Body", Vector3(0, 0.55, -0.06), Vector3(0.78, 0.56, 0.98), wool)
	_block(root, "Head", Vector3(0, 0.53, 0.62), Vector3(0.48, 0.43, 0.42), face)
	for side in [-1.0, 1.0]:
		for z in [-0.32, 0.28]:
			_block(root, "Leg_%d_%d" % [int(side), int(z * 10)], Vector3(side * 0.26, 0.20, z), Vector3(0.18, 0.40, 0.18), face)
		_block(root, "Eye_%d" % int(side), Vector3(side * 0.13, 0.60, 0.833), Vector3(0.06, 0.06, 0.012), Color("272129"))
	_add_creature_idle(root, ["Head"], 3.0)
	return root

static func _block(parent: Node3D, part_name: String, position: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = part_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = position
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material_override = material
	parent.add_child(mesh)
	return mesh

static func _add_player_animations(root: Node3D) -> void:
	var library := AnimationLibrary.new()
	var idle := Animation.new()
	idle.length = 1.0
	idle.loop_mode = Animation.LOOP_LINEAR
	_value_track(idle, "Body:position", [0.0, 0.5, 1.0], [Vector3(0, 0.91, 0), Vector3(0, 0.94, 0), Vector3(0, 0.91, 0)])
	for part in ["ArmLeft", "ArmRight", "LegLeft", "LegRight"]:
		_rotation_track(idle, part + ":rotation_degrees", 0.0)
	library.add_animation(&"idle", idle)
	var run := Animation.new()
	run.length = 0.45
	run.loop_mode = Animation.LOOP_LINEAR
	for part in ["ArmLeft", "LegRight"]:
		_rotation_track(run, part + ":rotation_degrees", 34.0)
	for part in ["ArmRight", "LegLeft"]:
		_rotation_track(run, part + ":rotation_degrees", -34.0)
	library.add_animation(&"run", run)
	var back_run := Animation.new()
	back_run.length = 0.58
	back_run.loop_mode = Animation.LOOP_LINEAR
	for part in ["ArmLeft", "LegRight"]:
		_rotation_track(back_run, part + ":rotation_degrees", -22.0)
	for part in ["ArmRight", "LegLeft"]:
		_rotation_track(back_run, part + ":rotation_degrees", 22.0)
	library.add_animation(&"back_run", back_run)
	var climb := Animation.new()
	climb.length = 0.55
	climb.loop_mode = Animation.LOOP_LINEAR
	_rotation_track(climb, "ArmLeft:rotation_degrees", -58.0)
	_rotation_track(climb, "ArmRight:rotation_degrees", 58.0)
	_rotation_track(climb, "LegLeft:rotation_degrees", 24.0)
	_rotation_track(climb, "LegRight:rotation_degrees", -24.0)
	library.add_animation(&"climb", climb)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	player.add_animation_library(&"", library)
	root.add_child(player)

static func _add_creature_idle(root: Node3D, parts: Array[String], angle: float) -> void:
	var animation := Animation.new()
	animation.length = 1.1
	animation.loop_mode = Animation.LOOP_LINEAR
	for index in parts.size():
		_rotation_track(animation, parts[index] + ":rotation_degrees", angle if index % 2 == 0 else -angle)
	var library := AnimationLibrary.new()
	library.add_animation(&"idle", animation)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	player.add_animation_library(&"", library)
	root.add_child(player)

static func _rotation_track(animation: Animation, path: String, angle: float) -> void:
	_value_track(animation, path, [0.0, animation.length * 0.5, animation.length], [Vector3(angle, 0, 0), Vector3(-angle, 0, 0), Vector3(angle, 0, 0)])

static func _value_track(animation: Animation, path: String, times: Array, values: Array) -> void:
	var track := animation.add_track(Animation.TYPE_VALUE)
	animation.track_set_path(track, NodePath(path))
	for index in times.size():
		animation.track_insert_key(track, float(times[index]), values[index])
