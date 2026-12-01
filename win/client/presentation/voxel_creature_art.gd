extends RefCounted

const Voxel = preload("res://presentation/minecraft_style_models.gd")

static func compose(kind: String) -> Node3D:
	match kind:
		"flying":
			return _flyer()
		"heavy":
			return _bulwark()
		_:
			return _hound()

static func _flyer() -> Node3D:
	var root := Node3D.new()
	root.name = "AmethystDragon"
	var scale_dark := Color("#302039")
	var scale_light := Color("#754d87")
	var horn := Color("#b459df")
	var gem := Color("#ff46ee")
	var chest := _pivot(root, "Chest", Vector3(0, .77, 0))
	_b(chest, "Ribcage", Vector3.ZERO, Vector3(.68,.53,1.06), scale_dark)
	for i in 5:
		var z := -.51 + .22*i
		var width := .54 + .16*sin(i*PI/4)
		_b(chest,"Carapace",Vector3(0,.16,z),Vector3(width,.27,.25),scale_light.darkened(.11*(i%3))).rotation.x = -.13
		_b(chest,"Spine",Vector3(0,.35,z),Vector3(.10,.18,.14),horn.darkened(.25)).rotation.x = -.43
	var head := _pivot(chest,"Head",Vector3(0,.17,.79))
	_b(chest,"Neck",Vector3(0,.08,.52),Vector3(.45,.39,.52),scale_dark)
	_b(head,"Skull",Vector3.ZERO,Vector3(.63,.46,.55),scale_light)
	_b(head,"Muzzle",Vector3(0,-.09,.35),Vector3(.46,.19,.43),scale_dark)
	_b(head,"Mandible",Vector3(0,-.29,.32),Vector3(.39,.10,.43),scale_light).rotation.x = .13
	_b(head,"ForeheadCrystal",Vector3(0,.22,.19),Vector3(.14,.24,.14),gem,true).rotation.z = PI/4
	for side: int in [-1,1]:
		_b(head,"CheekArmor",Vector3(side*.31,-.10,.045),Vector3(.12,.18,.39),scale_light.lightened(.13)).rotation.x = .27
		_b(head,"Nostril",Vector3(side*.142,.015,.473),Vector3(.074,.035,.088),Color("#221527"))
		_b(head,"Eye",Vector3(side*.27,.016,.245),Vector3(.14,.077,.12),gem,true).rotation.z = side*.24
		_b(head,"Brow",Vector3(side*.24,.10,.24),Vector3(.24,.08,.15),Color("#b991bb")).rotation.z = side*.28
		for i in 5:
			var thick := .185-i*.027
			_b(head,"Horn",Vector3(side*(.225+.026*i),.24+.093*i,-.11-.018*i*i),Vector3(thick,.15,thick+.035),horn.lightened(.08*i)).rotation.x = -.22*i
		for i in 3:
			_b(head,"Fang",Vector3(side*.18,-.207,.21+i*.13),Vector3(.048,.085,.052),Color("#f5d8ed"))
		for z: float in [-.40,.37]:
			var limb := _pivot(chest,"Leg",Vector3(side*.28,-.12,z))
			_b(limb,"Haunch",Vector3(side*.07,-.10,-.07),Vector3(.24,.33,.30),scale_light).rotation.x = .42
			_b(limb,"Shin",Vector3(side*.13,-.28,.01),Vector3(.16,.18,.29),scale_dark)
			for toe in 3:
				_b(limb,"Talon",Vector3(side*(.045+.077*toe),-.37,.19),Vector3(.055,.10,.17),horn).rotation.x = .48
		var wing := _pivot(root,"LWing" if side < 0 else "RWing",Vector3(side*.26,.96,-.13))
		# The wrist projects forward. Three scallops trail behind its bony spars.
		for i in 18:
			var t := i/17.0
			var wrist := sin(t*PI)
			var front := .50*wrist - .49*t*t
			var arch := .44*wrist - .12*t
			var chord := (.36 + .67*wrist + .26*absf(cos(t*PI*3))) * (1.0-.94*pow(t,3))
			var x := side*(.045+i*.101)
			_b(wing,"LeadingEdge",Vector3(x,arch,front),Vector3(.117,.115,.15),scale_dark.lightened(.12*wrist))
			for band in 3:
				var depth := chord*(band+.5)/3
				var tint := Color("#6d278c").lerp(Color("#dc43ee"),band*.46)
				if i in [4,10,16]:
					tint = scale_light
				_b(wing,"Web",Vector3(x,arch-depth*.85,front-depth),Vector3(.112,.077,chord*.44+.025),tint,band==2).rotation.x = -.705
		_b(wing,"WristGem",Vector3(side*.85,.46,.30),Vector3(.16,.14,.16),gem,true).rotation.z = PI/4
	var tail := _pivot(root,"Tail",Vector3(0,.77,-.54))
	for i in 10:
		var thick := .34-.024*i
		_b(tail,"TailScale",Vector3(.005*i*i,-.035*sin(i*.5),-.135*i),Vector3(thick,thick,.19),scale_dark.lerp(scale_light,(i%3)*.24)).rotation.y = -.065*i
	_b(tail,"TailCrystal",Vector3(.49,.03,-1.32),Vector3(.17,.17,.31),gem,true).rotation = Vector3(0,-.5,PI/4)
	_animate(root, [], true)
	return root

static func _bulwark() -> Node3D:
	var root := Node3D.new()
	root.name = "CitadelBeast"
	var moss := Color("#62602b")
	var shell := Color("#463b56")
	var trim := Color("#bf9256")
	var gem := Color("#d1fd43")
	_b(root, "Hull", Vector3(0, .65, -.09), Vector3(1.07, .62, 1.10), moss)
	for i in 4:
		_b(root, "ArmoredTier", Vector3(0, .78 + i * .14, -.05 - i * .015), Vector3(1.27 - i * .22, .14, 1.17 - i * .16), shell.lightened(i * .05))
		_b(root, "GoldEdge", Vector3(0, .76 + i * .14, .53 - i * .095), Vector3(1.17 - i * .21, .041, .061), trim)
	_b(root, "CrownCrystal", Vector3(0, 1.37, -.08), Vector3(.18, .38, .19), gem, true).rotation.y = PI / 4
	_b(root, "Muzzle", Vector3(0, .54, .57), Vector3(.56, .36, .39), moss.lightened(.08))
	for side in [-1, 1]:
		_b(root, "Eye", Vector3(.17 * side, .59, .777), Vector3(.11, .065, .032), gem, true)
		_b(root, "Tusk", Vector3(.23 * side, .49, .78), Vector3(.096, .25, .095), trim.lightened(.38)).rotation.z = -.32 * side
		_b(root, "Beacon", Vector3(.39 * side, 1.10, -.22), Vector3(.14, .27, .14), gem, true)
	var legs := _quadruped_legs(root, .43, .43, .48, moss, shell, trim)
	_animate(root, legs, false)
	return root

static func _hound() -> Node3D:
	var root := Node3D.new()
	root.name = "CyanBoneHound"
	var joint := Color("#322b43")
	var ivory := Color("#ded0ba")
	var energy := Color("#29f1ed")
	_b(root, "Spine", Vector3(0, .57, -.09), Vector3(.46, .31, .81), joint)
	for i in 5:
		_b(root, "Rib", Vector3(0, .60, -.35 + .148 * i), Vector3(.54, .27, .082), ivory)
		_b(root, "SpineCap", Vector3(0, .756, -.35 + .148 * i), Vector3(.105, .08, .085), energy, true)
	_b(root, "Skull", Vector3(0, .61, .44), Vector3(.42, .33, .42), ivory)
	_b(root, "Jaw", Vector3(0, .43, .59), Vector3(.31, .12, .27), joint)
	for side in [-1, 1]:
		_b(root, "Eye", Vector3(side * .106, .62, .655), Vector3(.12, .074, .027), energy, true)
		_b(root, "Ear", Vector3(side * .16, .82, .32), Vector3(.095, .31, .13), joint).rotation.x = -.28
		_b(root, "Fang", Vector3(side * .105, .47, .695), Vector3(.075, .103, .065), ivory)
	var tail := _pivot(root, "Tail", Vector3(0, .61, -.46))
	for i in 5:
		_b(tail, "TailSegment", Vector3(0, .05 * i, -.084 * i), Vector3(.11, .10, .11), ivory if i % 2 else joint)
	_b(tail, "TailFin", Vector3(0, .25, -.41), Vector3(.065, .13, .18), energy, true)
	var legs := _quadruped_legs(root, .23, .29, .43, joint, ivory, energy)
	_animate(root, legs, false)
	return root

static func _quadruped_legs(root: Node3D, width: float, length: float, height: float, joint: Color, armor: Color, tip: Color) -> Array[String]:
	var names: Array[String] = []
	for end in [-1, 1]:
		for side in [-1, 1]:
			var leg := _pivot(root, "Leg_%d_%d" % [end, side], Vector3(width * side, height, length * end))
			names.append(str(leg.name))
			var thickness := width * .68
			_b(leg, "Joint", Vector3(0, -height * .40, 0), Vector3(thickness, height * .83, thickness), joint)
			_b(leg, "Armor", Vector3(0, -height * .46, .035), Vector3(thickness * 1.15, height * .48, thickness), armor)
			_b(leg, "Paw", Vector3(0, -height + .08, .04), Vector3(thickness * 1.2, .14, thickness * 1.28), armor)
			for toe in [-1, 0, 1]:
				_b(leg, "Toe", Vector3(toe * thickness * .34, -height + .054, thickness * .72), Vector3(thickness * .27, .075, .075), tip)
	return names

static func _animate(root: Node3D, legs: Array[String], flying: bool) -> void:
	var library := AnimationLibrary.new()
	var idle := Animation.new()
	idle.length = 1.05
	idle.loop_mode = Animation.LOOP_LINEAR
	if flying:
		for side in [-1, 1]:
			var path := ("LWing" if side < 0 else "RWing") + ":rotation_degrees"
			Voxel._value_track(idle, path, [0.0, .52, 1.05], [Vector3(0, 0, -18 * side), Vector3(0, 0, 36 * side), Vector3(0, 0, -18 * side)])
		Voxel._rotation_track(idle, "Tail:rotation_degrees", 12)
	else:
		var run := Animation.new()
		run.length = .50
		run.loop_mode = Animation.LOOP_LINEAR
		for index in legs.size():
			var angle := 25 if index in [0, 3] else -25
			Voxel._rotation_track(run, legs[index] + ":rotation_degrees", angle)
			Voxel._rotation_track(idle, legs[index] + ":rotation_degrees", 0)
		library.add_animation(&"run", run)
	# Activity data exposes a target/attack area but no imported creature clips.
	# These short authored beats make the three silhouettes communicate an attack
	# without pretending to alter simulation or collision.
	var attack := Animation.new()
	attack.length = .48
	attack.loop_mode = Animation.LOOP_NONE
	if flying:
		_three_phase_rotation(attack, "LWing:rotation_degrees", Vector3(0, 0, -18), Vector3(0, 0, 58), Vector3(0, 0, -18))
		_three_phase_rotation(attack, "RWing:rotation_degrees", Vector3(0, 0, 18), Vector3(0, 0, -58), Vector3(0, 0, 18))
		_three_phase_rotation(attack, "Tail:rotation_degrees", Vector3.ZERO, Vector3(22, 0, 0), Vector3.ZERO)
		_three_phase_position(attack, "Chest:position", Vector3(0, .77, 0), Vector3(0, .77, .13), Vector3(0, .77, 0))
	elif root.find_child("Skull", false, false) != null:
		_three_phase_rotation(attack, "Skull:rotation_degrees", Vector3.ZERO, Vector3(-24, 0, 0), Vector3.ZERO)
		_three_phase_rotation(attack, "Jaw:rotation_degrees", Vector3.ZERO, Vector3(31, 0, 0), Vector3.ZERO)
		_three_phase_rotation(attack, "Tail:rotation_degrees", Vector3.ZERO, Vector3(-28, 0, 0), Vector3.ZERO)
	else:
		_three_phase_position(attack, "Muzzle:position", Vector3(0, .54, .57), Vector3(0, .54, .79), Vector3(0, .54, .57))
		_three_phase_rotation(attack, "CrownCrystal:rotation_degrees", Vector3(0, PI / 4.0, 0), Vector3(0, PI * 1.24, 0), Vector3(0, PI / 4.0, 0))
	library.add_animation(&"attack", attack)
	var hurt := Animation.new()
	hurt.length = .26
	hurt.loop_mode = Animation.LOOP_NONE
	var recoil_part := "Chest" if flying else ("Skull" if root.find_child("Skull", false, false) != null else "Hull")
	var rest := Vector3(0, .77, 0) if recoil_part == "Chest" else (Vector3(0, .61, .44) if recoil_part == "Skull" else Vector3(0, .65, -.09))
	_three_phase_position(hurt, recoil_part + ":position", rest, rest + Vector3(0, 0, -.12), rest)
	library.add_animation(&"hurt", hurt)
	library.add_animation(&"idle", idle)
	var animator := AnimationPlayer.new()
	animator.name = "AnimationPlayer"
	animator.add_animation_library(&"", library)
	root.add_child(animator)

static func _three_phase_rotation(animation: Animation, path: String, start: Vector3, hit: Vector3, finish: Vector3) -> void:
	Voxel._value_track(animation, path, [0.0, animation.length * .42, animation.length], [start, hit, finish])

static func _three_phase_position(animation: Animation, path: String, start: Vector3, hit: Vector3, finish: Vector3) -> void:
	Voxel._value_track(animation, path, [0.0, animation.length * .42, animation.length], [start, hit, finish])

static func _pivot(root: Node3D, label: String, point: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = label
	pivot.position = point
	root.add_child(pivot)
	return pivot

static func _b(root: Node3D, label: String, point: Vector3, size: Vector3, tint: Color, glowing := false) -> MeshInstance3D:
	var block := Voxel._block(root, label, point, size, tint)
	block.set_meta("base_color", tint)
	if glowing:
		var material := block.material_override as StandardMaterial3D
		material.emission_enabled = true
		material.emission = tint
		material.emission_energy_multiplier = 0.64
	return block
