extends RefCounted

const Voxel = preload("res://presentation/minecraft_style_models.gd")

## Seconds into the flyer's "attack" clip when its jaw is open and the
## fireballs leave the mouth. The view launches the fire at this beat.
const FLYER_BREATH_AT := 0.44
## Seconds into the heavy beast's "attack" clip when its forefeet hit the ground.
const HEAVY_SLAM_AT := 0.58
## Seconds into the hound's "attack" clip when its jaws snap shut.
const HOUND_BITE_AT := 0.46
## Seconds into the flyer's "death" clip when the view breaks it into blocks.
const FLYER_SHATTER_AT := 0.92

## Block-built, skinned monsters made in Blender (tools/monsters, records/monsters).
## Each glb is one rigidly skinned mesh (every block follows exactly one bone) with
## idle / run / attack / <second attack> / hurt / death; the json beside it lists every
## block so the view can break the posed body into those blocks on death.
const BLOCK_MODELS := {
	"heavy": "res://mold/activity/monster_heavy_v2",
	"dog": "res://mold/activity/monster_dog_v2",
}
## Clip the view plays for an ordinary structure / ship / area hit (the special
## attack — stomp, pounce bite — stays "attack").
const HIT_CLIPS := {"heavy": &"attack_gore", "dog": &"attack_claw", "flying": &"attack"}
const LOOPING := [&"idle", &"run"]
## Ground speed the "run" clips are authored for (server: one tile per second).
## Ground speed (m/s) each kind's "run" clip is authored for; matches the server.
const AUTHORED_SPEED := {"dog": 2.0, "heavy": 1.0, "flying": 1.0}
static var _block_cache := {}
static var _unit_box: Array = []
static var _part_materials := {}

static func compose(kind: String) -> Node3D:
	match kind:
		"flying":
			return _flyer()
		"heavy":
			return _block_model("heavy", "CitadelBeast")
		_:
			return _block_model("dog", "CyanBoneHound")

## Falls back to the older node-built creature if the asset is missing.
static func _block_model(kind: String, label: String) -> Node3D:
	var base: String = BLOCK_MODELS[kind]
	var scene := load(base + ".glb") as PackedScene
	if scene == null:
		return _bulwark() if kind == "heavy" else _hound()
	var info := block_info(kind)
	var root := Node3D.new()
	root.name = label
	var model := scene.instantiate() as Node3D
	model.name = "Model"
	root.add_child(model)
	var animator := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	# The glb's player sits inside the model; the view looks for "AnimationPlayer" by name.
	animator.name = "AnimationPlayer"
	for clip in LOOPING:
		if animator.has_animation(clip):
			animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var material := mesh.get_active_material(0) as StandardMaterial3D
		if material != null:
			# Pixel tiles: keep every texel crisp, like the rest of the voxel world.
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			material.emission_energy_multiplier = 1.6
		mesh.set_meta("voxel_monster_mesh", true)
	for marker_name: String in info.get("markers", {}):
		var marker: Dictionary = info.markers[marker_name]
		var attach := BoneAttachment3D.new()
		attach.bone_name = str(marker.bone)
		skeleton.add_child(attach)
		var point := Marker3D.new()
		point.name = marker_name
		var rest := skeleton.get_bone_global_rest(skeleton.find_bone(str(marker.bone)))
		var p: Array = marker.pos
		point.position = rest.affine_inverse() * Vector3(p[0], p[1], p[2])
		attach.add_child(point)
	root.set_meta("voxel_kind", kind)
	root.set_meta("voxel_skeleton", skeleton)
	return root

## Parsed sidecar (blocks, clip events) for a block-built monster; cached per kind.
static func block_info(kind: String) -> Dictionary:
	if _block_cache.has(kind):
		return _block_cache[kind]
	var info := {}
	if BLOCK_MODELS.has(kind):
		var text := FileAccess.get_file_as_string(str(BLOCK_MODELS[kind]) + ".json")
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			info = parsed
	_block_cache[kind] = info
	return info

## Seconds into `clip` of the named event ("impact", "shatter"), or `fallback`.
static func event_time(kind: String, clip: String, event: String, fallback: float) -> float:
	var events: Dictionary = block_info(kind).get("events", {}).get(clip, {})
	return float(events.get(event, fallback))

## The posed blocks of a block-built monster, in world space: [{xform, size, color, glow}].
## The body is the real one: each block's rest transform carried by its bone's pose.
static func posed_blocks(model: Node3D, minimum := 0.0) -> Array:
	if model.has_meta("voxel_parts"):
		var posed: Array = []
		for part: Dictionary in model.get_meta("voxel_parts"):
			var node := part.node as Node3D
			if not is_instance_valid(node):
				continue
			for block: Dictionary in part.blocks:
				var size: Vector3 = block.size
				if maxf(size.x, maxf(size.y, size.z)) >= minimum:
					posed.append({"xform": node.global_transform * (block.xform as Transform3D), "size": size, "color": block.color, "glow": block.glow})
		return posed
	var skeleton := (model.get_meta("voxel_skeleton") if model.has_meta("voxel_skeleton") else null) as Skeleton3D
	if skeleton == null or not is_instance_valid(skeleton):
		return []
	var info := block_info(str(model.get_meta("voxel_kind", "")))
	var out: Array = []
	var bone_cache := {}
	for block: Dictionary in info.get("blocks", []):
		var size_a: Array = block.s
		var size := Vector3(size_a[0], size_a[1], size_a[2])
		if maxf(size.x, maxf(size.y, size.z)) < minimum:
			continue
		var bone := str(block.bone)
		if not bone_cache.has(bone):
			var index := skeleton.find_bone(bone)
			bone_cache[bone] = skeleton.global_transform * skeleton.get_bone_global_pose(index) * skeleton.get_bone_global_rest(index).affine_inverse()
		var c: Array = block.c
		var r: Array = block.r
		var rest := Transform3D(Basis.from_euler(Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2]))), Vector3(c[0], c[1], c[2]))
		out.append({"xform": (bone_cache[bone] as Transform3D) * rest, "size": size, "color": Color(str(block.color)), "glow": float(block.get("glow", 0.0))})
	return out

static func _flyer() -> Node3D:
	var root := Node3D.new()
	root.name = "AmethystDragon"
	var scale_dark := Color("#302039")
	var scale_light := Color("#754d87")
	var horn := Color("#b459df")
	var gem := Color("#ff46ee")
	# Everything hangs off one rig so the whole dragon can tumble out of the sky.
	var rig := _pivot(root, "Rig", Vector3.ZERO)
	var chest := _pivot(rig, "Chest", Vector3(0, .77, 0))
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
	# Hinged lower jaw. Opening it reveals the glowing throat the fire leaves from.
	var jaw := _pivot(head,"Jaw",Vector3(0,-.20,.12))
	_b(jaw,"Mandible",Vector3(0,-.09,.20),Vector3(.39,.10,.43),scale_light).rotation.x = .13
	_b(jaw,"Throat",Vector3(0,-.035,.17),Vector3(.30,.04,.34),Color("#ff7a1a"),true)
	for side: int in [-1,1]:
		_b(jaw,"LowerFang",Vector3(side*.15,-.01,.34),Vector3(.045,.07,.05),Color("#f5d8ed"))
	_b(head,"Palate",Vector3(0,-.185,.30),Vector3(.32,.03,.30),Color("#ff9a3c"),true)
	var mouth := Marker3D.new()
	mouth.name = "Mouth"
	mouth.position = Vector3(0,-.21,.60)
	head.add_child(mouth)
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
		var wing := _pivot(rig,"LWing" if side < 0 else "RWing",Vector3(side*.26,.96,-.13))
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
	var tail := _pivot(rig,"Tail",Vector3(0,.77,-.54))
	for i in 10:
		var thick := .34-.024*i
		_b(tail,"TailScale",Vector3(.005*i*i,-.035*sin(i*.5),-.135*i),Vector3(thick,thick,.19),scale_dark.lerp(scale_light,(i%3)*.24)).rotation.y = -.065*i
	_b(tail,"TailCrystal",Vector3(.49,.03,-1.32),Vector3(.17,.17,.31),gem,true).rotation = Vector3(0,-.5,PI/4)
	_merge_parts(root)
	_animate_flyer(root)
	return root

## Bakes every animated part's blocks into one mesh (one surface for the plain
## blocks, one per glow colour). The dragon drops from ~440 draw calls (221 blocks
## and their shadows) to about 20. Each part keeps its block list in the root's
## "voxel_parts" meta for aiming and for the death shatter (posed_blocks).
static func _merge_parts(root: Node3D) -> void:
	if _unit_box.is_empty():
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		_unit_box = box.get_mesh_arrays()
	var unit_v: PackedVector3Array = _unit_box[Mesh.ARRAY_VERTEX]
	var unit_n: PackedVector3Array = _unit_box[Mesh.ARRAY_NORMAL]
	var unit_i: PackedInt32Array = _unit_box[Mesh.ARRAY_INDEX]
	var pivots: Array[Node3D] = [root]
	for node in root.find_children("*", "Node3D", true, false):
		if not (node is MeshInstance3D):
			pivots.append(node)
	var parts: Array = []
	for pivot in pivots:
		var blocks: Array = []
		var groups := {}
		for child in pivot.get_children():
			if not (child is MeshInstance3D) or not child.has_meta("base_color"):
				continue
			var block := child as MeshInstance3D
			var size := (block.mesh as BoxMesh).size
			var tint: Color = block.get_meta("base_color")
			var glow := (block.material_override as StandardMaterial3D).emission_enabled
			var xform := block.transform
			blocks.append({"xform": xform, "size": size, "color": tint, "glow": 0.64 if glow else 0.0})
			var key := tint.to_html() if glow else ""
			if not groups.has(key):
				groups[key] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
			var group: Array = groups[key]
			var base := (group[0] as PackedVector3Array).size()
			for k in unit_v.size():
				group[0].append(xform * (unit_v[k] * size))
				group[1].append((xform.basis * unit_n[k]).normalized())
				group[2].append(tint)
			for index in unit_i:
				group[3].append(base + index)
			pivot.remove_child(block)
			block.free()
		if blocks.is_empty():
			continue
		var mesh := ArrayMesh.new()
		for key: String in groups:
			var group: Array = groups[key]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = group[0]
			arrays[Mesh.ARRAY_NORMAL] = group[1]
			arrays[Mesh.ARRAY_COLOR] = group[2]
			arrays[Mesh.ARRAY_INDEX] = group[3]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, _part_material(key))
		var merged := MeshInstance3D.new()
		merged.name = "Blocks"
		merged.mesh = mesh
		pivot.add_child(merged)
		parts.append({"node": pivot, "mesh": merged, "blocks": blocks})
	root.set_meta("voxel_parts", parts)

static func _part_material(glow_key: String) -> StandardMaterial3D:
	if not _part_materials.has(glow_key):
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 1.0
		if glow_key != "":
			material.emission_enabled = true
			material.emission = Color(glow_key)
			material.emission_energy_multiplier = 0.64
		_part_materials[glow_key] = material
	return _part_materials[glow_key]

static func _bulwark() -> Node3D:
	var root := Node3D.new()
	root.name = "CitadelBeast"
	var moss := Color("#62602b")
	var shell := Color("#463b56")
	var trim := Color("#bf9256")
	var gem := Color("#d1fd43")
	# Hinged at the hips so the beast can rear up on its hind legs and slam.
	var body := _pivot(root, "Body", Vector3(0, .48, -.43))
	var at := func(point: Vector3) -> Vector3: return point - body.position
	_b(body, "Hull", at.call(Vector3(0, .65, -.09)), Vector3(1.07, .62, 1.10), moss)
	for i in 4:
		_b(body, "ArmoredTier", at.call(Vector3(0, .78 + i * .14, -.05 - i * .015)), Vector3(1.27 - i * .22, .14, 1.17 - i * .16), shell.lightened(i * .05))
		_b(body, "GoldEdge", at.call(Vector3(0, .76 + i * .14, .53 - i * .095)), Vector3(1.17 - i * .21, .041, .061), trim)
	var crown := _b(body, "CrownCrystal", at.call(Vector3(0, 1.37, -.08)), Vector3(.18, .38, .19), gem, true)
	crown.rotation.y = PI / 4
	var muzzle := _pivot(body, "Muzzle", at.call(Vector3(0, .54, .57)))
	_b(muzzle, "Snout", Vector3.ZERO, Vector3(.56, .36, .39), moss.lightened(.08))
	for side in [-1, 1]:
		_b(muzzle, "Eye", Vector3(.17 * side, .05, .207), Vector3(.11, .065, .032), gem, true)
		_b(muzzle, "Tusk", Vector3(.23 * side, -.05, .21), Vector3(.096, .25, .095), trim.lightened(.38)).rotation.z = -.32 * side
		_b(body, "Beacon", at.call(Vector3(.39 * side, 1.10, -.22)), Vector3(.14, .27, .14), gem, true)
	var legs := _quadruped_legs(root, .43, .43, .48, moss, shell, trim, body)
	_animate_ground(root, legs, "heavy")
	return root

static func _hound() -> Node3D:
	var root := Node3D.new()
	root.name = "CyanBoneHound"
	var joint := Color("#322b43")
	var ivory := Color("#ded0ba")
	var energy := Color("#29f1ed")
	# Everything moves together for the crouch, leap and bite.
	var rig := _pivot(root, "Rig", Vector3.ZERO)
	_b(rig, "Spine", Vector3(0, .57, -.09), Vector3(.46, .31, .81), joint)
	for i in 5:
		_b(rig, "Rib", Vector3(0, .60, -.35 + .148 * i), Vector3(.54, .27, .082), ivory)
		_b(rig, "SpineCap", Vector3(0, .756, -.35 + .148 * i), Vector3(.105, .08, .085), energy, true)
	var head := _pivot(rig, "Head", Vector3(0, .61, .30))
	_b(head, "Skull", Vector3(0, 0, .14), Vector3(.42, .33, .42), ivory)
	var jaw := _pivot(head, "Jaw", Vector3(0, -.12, .16))
	_b(jaw, "LowerJaw", Vector3(0, -.06, .13), Vector3(.31, .12, .27), joint)
	_b(jaw, "JawGlow", Vector3(0, -.005, .13), Vector3(.22, .03, .2), energy, true)
	for side in [-1, 1]:
		_b(head, "Eye", Vector3(side * .106, .01, .355), Vector3(.12, .074, .027), energy, true)
		_b(head, "Ear", Vector3(side * .16, .21, .02), Vector3(.095, .31, .13), joint).rotation.x = -.28
		_b(head, "Fang", Vector3(side * .105, -.14, .395), Vector3(.075, .103, .065), ivory)
	var tail := _pivot(rig, "Tail", Vector3(0, .61, -.46))
	for i in 5:
		_b(tail, "TailSegment", Vector3(0, .05 * i, -.084 * i), Vector3(.11, .10, .11), ivory if i % 2 else joint)
	_b(tail, "TailFin", Vector3(0, .25, -.41), Vector3(.065, .13, .18), energy, true)
	var legs := _quadruped_legs(rig, .23, .29, .43, joint, ivory, energy)
	for index in legs.size():
		legs[index] = "Rig/" + legs[index]
	_animate_ground(root, legs, "dog")
	return root

## Four legs. Front legs (end = 1) can be parented to `front_parent` so they
## lift with a rearing body; the returned paths are relative to `root`.
static func _quadruped_legs(root: Node3D, width: float, length: float, height: float, joint: Color, armor: Color, tip: Color, front_parent: Node3D = null) -> Array[String]:
	var names: Array[String] = []
	for end in [-1, 1]:
		for side in [-1, 1]:
			var parent := front_parent if end == 1 and front_parent != null else root
			var offset := parent.position if parent != root else Vector3.ZERO
			var leg := _pivot(parent, "Leg_%d_%d" % [end, side], Vector3(width * side, height, length * end) - offset)
			names.append(str(root.get_path_to(leg)) if leg.is_inside_tree() else (("%s/" % parent.name) if parent != root else "") + str(leg.name))
			var thickness := width * .68
			_b(leg, "Joint", Vector3(0, -height * .40, 0), Vector3(thickness, height * .83, thickness), joint)
			_b(leg, "Armor", Vector3(0, -height * .46, .035), Vector3(thickness * 1.15, height * .48, thickness), armor)
			_b(leg, "Paw", Vector3(0, -height + .08, .04), Vector3(thickness * 1.2, .14, thickness * 1.28), armor)
			for toe in [-1, 0, 1]:
				_b(leg, "Toe", Vector3(toe * thickness * .34, -height + .054, thickness * .72), Vector3(thickness * .27, .075, .075), tip)
	return names

## Keyframes: times in seconds, values per key.
static func _keys(animation: Animation, path: String, times: Array, values: Array) -> void:
	Voxel._value_track(animation, path, times, values)

static func _animate_flyer(root: Node3D) -> void:
	var library := AnimationLibrary.new()
	var idle := Animation.new()
	idle.length = 1.05
	idle.loop_mode = Animation.LOOP_LINEAR
	for side in [-1, 1]:
		var path := "Rig/" + ("LWing" if side < 0 else "RWing") + ":rotation_degrees"
		_keys(idle, path, [0.0, .52, 1.05], [Vector3(0, 0, -18 * side), Vector3(0, 0, 36 * side), Vector3(0, 0, -18 * side)])
	Voxel._rotation_track(idle, "Rig/Tail:rotation_degrees", 12)
	_keys(idle, "Rig/Chest/Head/Jaw:rotation_degrees", [0.0, .5, 1.05], [Vector3.ZERO, Vector3(5, 0, 0), Vector3.ZERO])
	library.add_animation(&"idle", idle)
	# Breath attack: rear back with wings swept, then thrust the head forward,
	# jaw wide open while the fire leaves the mouth, and recover.
	var attack := Animation.new()
	attack.length = 1.05
	attack.loop_mode = Animation.LOOP_NONE
	var t := [0.0, .30, FLYER_BREATH_AT, .78, 1.05]
	_keys(attack, "Rig/Chest:position", t, [Vector3(0, .77, 0), Vector3(0, .88, -.16), Vector3(0, .74, .18), Vector3(0, .76, .08), Vector3(0, .77, 0)])
	_keys(attack, "Rig/Chest:rotation_degrees", t, [Vector3.ZERO, Vector3(-10, 0, 0), Vector3(8, 0, 0), Vector3(5, 0, 0), Vector3.ZERO])
	_keys(attack, "Rig/Chest/Head:rotation_degrees", t, [Vector3.ZERO, Vector3(-30, 0, 0), Vector3(16, 0, 0), Vector3(12, 0, 0), Vector3.ZERO])
	_keys(attack, "Rig/Chest/Head/Jaw:rotation_degrees", [0.0, .30, .38, FLYER_BREATH_AT, .80, 1.0], [Vector3.ZERO, Vector3(6, 0, 0), Vector3(30, 0, 0), Vector3(42, 0, 0), Vector3(38, 0, 0), Vector3.ZERO])
	_keys(attack, "Rig/LWing:rotation_degrees", t, [Vector3(0, 0, -18), Vector3(-20, 0, 62), Vector3(14, 0, -34), Vector3(6, 0, 10), Vector3(0, 0, -18)])
	_keys(attack, "Rig/RWing:rotation_degrees", t, [Vector3(0, 0, 18), Vector3(-20, 0, -62), Vector3(14, 0, 34), Vector3(6, 0, -10), Vector3(0, 0, 18)])
	_keys(attack, "Rig/Tail:rotation_degrees", t, [Vector3.ZERO, Vector3(-18, 0, 0), Vector3(24, 14, 0), Vector3(10, -8, 0), Vector3.ZERO])
	library.add_animation(&"attack", attack)
	var hurt := Animation.new()
	hurt.length = .34
	hurt.loop_mode = Animation.LOOP_NONE
	var h := [0.0, .08, .34]
	_keys(hurt, "Rig/Chest:position", h, [Vector3(0, .77, 0), Vector3(0, .82, -.2), Vector3(0, .77, 0)])
	_keys(hurt, "Rig/Chest:rotation_degrees", h, [Vector3.ZERO, Vector3(-14, 0, 9), Vector3.ZERO])
	_keys(hurt, "Rig/Chest/Head/Jaw:rotation_degrees", h, [Vector3.ZERO, Vector3(24, 0, 0), Vector3.ZERO])
	library.add_animation(&"hurt", hurt)
	# Forward flight ("run"): two quick wing beats per loop, nose down, tail streaming.
	var fly := Animation.new()
	fly.length = .70
	fly.loop_mode = Animation.LOOP_LINEAR
	var f := [0.0, .175, .35, .525, .70]
	for side in [-1, 1]:
		var wing_path := "Rig/" + ("LWing" if side < 0 else "RWing") + ":rotation_degrees"
		_keys(fly, wing_path, f, [Vector3(8, 0, -30 * side), Vector3(-6, 0, 44 * side), Vector3(8, 0, -30 * side), Vector3(-6, 0, 44 * side), Vector3(8, 0, -30 * side)])
	_keys(fly, "Rig:rotation_degrees", f, [Vector3(10, 0, 0), Vector3(12, 0, 0), Vector3(10, 0, 0), Vector3(12, 0, 0), Vector3(10, 0, 0)])
	_keys(fly, "Rig:position", f, [Vector3(0, .03, 0), Vector3(0, -.03, 0), Vector3(0, .03, 0), Vector3(0, -.03, 0), Vector3(0, .03, 0)])
	_keys(fly, "Rig/Tail:rotation_degrees", f, [Vector3(-8, 8, 0), Vector3(-4, 0, 0), Vector3(-8, -8, 0), Vector3(-4, 0, 0), Vector3(-8, 8, 0)])
	_keys(fly, "Rig/Chest/Head:rotation_degrees", f, [Vector3(-12, 0, 0), Vector3(-9, 0, 0), Vector3(-12, 0, 0), Vector3(-9, 0, 0), Vector3(-12, 0, 0)])
	library.add_animation(&"run", fly)
	# Death: the hit snaps the head back, the wings crumple and the dragon spins down
	# nose first; it strikes the ground at 0.86 s and the view breaks it apart at FLYER_SHATTER_AT.
	var death := Animation.new()
	death.length = 1.2
	death.loop_mode = Animation.LOOP_NONE
	var d := [0.0, .10, .35, .62, .86, .96, 1.2]
	# Key the body's centre and turn it about that centre (the rig pivots at the feet).
	var centre := Vector3(0, .77, 0)
	var centres := [centre, Vector3(0, .95, -.12), Vector3(0, .75, -.08), Vector3(0, .10, .08), Vector3(0, -.56, .15), Vector3(0, -.48, .16), Vector3(0, -.56, .16)]
	var turns := [Vector3.ZERO, Vector3(-18, 0, 6), Vector3(8, 40, 25), Vector3(30, 120, 55), Vector3(12, 190, 82), Vector3(8, 194, 76), Vector3(10, 194, 82)]
	var spots := []
	for i in turns.size():
		var turn: Vector3 = turns[i]
		var basis := Basis.from_euler(Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), deg_to_rad(turn.z)))
		spots.append((centres[i] as Vector3) - basis * centre)
	_keys(death, "Rig:position", d, spots)
	_keys(death, "Rig:rotation_degrees", d, turns)
	_keys(death, "Rig/LWing:rotation_degrees", d, [Vector3(0, 0, -18), Vector3(-20, 0, 70), Vector3(20, 0, -60), Vector3(-10, 0, 50), Vector3(10, 0, 8), Vector3(8, 0, 14), Vector3(10, 0, 8)])
	_keys(death, "Rig/RWing:rotation_degrees", d, [Vector3(0, 0, 18), Vector3(-20, 0, -70), Vector3(20, 0, 60), Vector3(-10, 0, -50), Vector3(24, 0, -62), Vector3(20, 0, -50), Vector3(24, 0, -60)])
	_keys(death, "Rig/Chest/Head:rotation_degrees", d, [Vector3.ZERO, Vector3(-40, 0, 0), Vector3(-20, 10, 0), Vector3(10, -10, 0), Vector3(30, 0, 10), Vector3(24, 0, 8), Vector3(30, 0, 10)])
	_keys(death, "Rig/Chest/Head/Jaw:rotation_degrees", d, [Vector3.ZERO, Vector3(40, 0, 0), Vector3(30, 0, 0), Vector3(20, 0, 0), Vector3(12, 0, 0), Vector3(14, 0, 0), Vector3(12, 0, 0)])
	_keys(death, "Rig/Tail:rotation_degrees", d, [Vector3.ZERO, Vector3(-30, 0, 0), Vector3(20, 30, 0), Vector3(-10, -30, 0), Vector3(20, 10, 0), Vector3(16, 8, 0), Vector3(20, 10, 0)])
	library.add_animation(&"death", death)
	_attach(root, library)

static func _animate_ground(root: Node3D, legs: Array[String], kind: String) -> void:
	var library := AnimationLibrary.new()
	var idle := Animation.new()
	idle.length = 1.6
	idle.loop_mode = Animation.LOOP_LINEAR
	var run := Animation.new()
	run.length = .50
	run.loop_mode = Animation.LOOP_LINEAR
	for index in legs.size():
		var angle := 25 if index in [0, 3] else -25
		Voxel._rotation_track(run, legs[index] + ":rotation_degrees", angle)
		_keys(idle, legs[index] + ":rotation_degrees", [0.0], [Vector3.ZERO])
	var attack := Animation.new()
	attack.loop_mode = Animation.LOOP_NONE
	var hurt := Animation.new()
	hurt.loop_mode = Animation.LOOP_NONE
	hurt.length = .32
	if kind == "heavy":
		var rest := Vector3(0, .48, -.43)
		# Breathing: the armoured body slowly heaves.
		_keys(idle, "Body:position", [0.0, .8, 1.6], [rest, rest + Vector3(0, .025, 0), rest])
		_keys(idle, "Body/Muzzle:rotation_degrees", [0.0, .8, 1.6], [Vector3.ZERO, Vector3(-4, 0, 0), Vector3.ZERO])
		# Stomp: rear onto the hind legs with forefeet raised, then slam down.
		attack.length = 1.15
		var t := [0.0, .40, .52, HEAVY_SLAM_AT, .70, .86, 1.15]
		_keys(attack, "Body:rotation_degrees", t, [Vector3.ZERO, Vector3(-27, 0, 0), Vector3(-24, 0, 0), Vector3(7, 0, 0), Vector3(-3, 0, 0), Vector3(1, 0, 0), Vector3.ZERO])
		_keys(attack, "Body:position", t, [rest, rest + Vector3(0, .05, -.04), rest + Vector3(0, .06, -.02), rest + Vector3(0, -.07, .06), rest + Vector3(0, -.02, .03), rest, rest])
		_keys(attack, "Body/Muzzle:rotation_degrees", t, [Vector3.ZERO, Vector3(-22, 0, 0), Vector3(-26, 0, 0), Vector3(14, 0, 0), Vector3(4, 0, 0), Vector3.ZERO, Vector3.ZERO])
		_keys(attack, "Body/CrownCrystal:rotation_degrees", [0.0, HEAVY_SLAM_AT, 1.15], [Vector3(0, 45, 0), Vector3(0, 225, 0), Vector3(0, 405, 0)])
		for index in legs.size():
			if legs[index].begins_with("Body/"):
				_keys(attack, legs[index] + ":rotation_degrees", t, [Vector3.ZERO, Vector3(-38, 0, 0), Vector3(-44, 0, 0), Vector3(12, 0, 0), Vector3(0, 0, 0), Vector3.ZERO, Vector3.ZERO])
			else:
				_keys(attack, legs[index] + ":rotation_degrees", t, [Vector3.ZERO, Vector3(14, 0, 0), Vector3(16, 0, 0), Vector3(-6, 0, 0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
		_keys(hurt, "Body:position", [0.0, .08, .32], [rest, rest + Vector3(0, .03, -.14), rest])
		_keys(hurt, "Body:rotation_degrees", [0.0, .08, .32], [Vector3.ZERO, Vector3(-8, 0, 5), Vector3.ZERO])
	else:
		# Hound: alert idle with a wagging tail and twitching head.
		_keys(idle, "Rig/Tail:rotation_degrees", [0.0, .4, .8, 1.2, 1.6], [Vector3.ZERO, Vector3(0, 22, 0), Vector3.ZERO, Vector3(0, -22, 0), Vector3.ZERO])
		_keys(idle, "Rig/Head:rotation_degrees", [0.0, .8, 1.6], [Vector3.ZERO, Vector3(4, 6, 0), Vector3.ZERO])
		# Pounce: crouch, leap forward with the jaw wide, snap it shut, land.
		attack.length = .82
		var t := [0.0, .22, .36, HOUND_BITE_AT, .60, .82]
		_keys(attack, "Rig:position", t, [Vector3.ZERO, Vector3(0, -.07, -.12), Vector3(0, .26, .42), Vector3(0, .12, .58), Vector3(0, -.03, .22), Vector3.ZERO])
		_keys(attack, "Rig:rotation_degrees", t, [Vector3.ZERO, Vector3(9, 0, 0), Vector3(-16, 0, 0), Vector3(10, 0, 0), Vector3(3, 0, 0), Vector3.ZERO])
		_keys(attack, "Rig/Head:rotation_degrees", t, [Vector3.ZERO, Vector3(10, 0, 0), Vector3(-18, 0, 0), Vector3(16, 0, 0), Vector3(4, 0, 0), Vector3.ZERO])
		_keys(attack, "Rig/Head/Jaw:rotation_degrees", t, [Vector3.ZERO, Vector3(4, 0, 0), Vector3(44, 0, 0), Vector3(-4, 0, 0), Vector3(10, 0, 0), Vector3.ZERO])
		_keys(attack, "Rig/Tail:rotation_degrees", t, [Vector3.ZERO, Vector3(20, 0, 0), Vector3(-30, 0, 0), Vector3(-10, 0, 0), Vector3(8, 0, 0), Vector3.ZERO])
		for index in legs.size():
			var front := legs[index].contains("Leg_1_")
			_keys(attack, legs[index] + ":rotation_degrees", t, [Vector3.ZERO, Vector3(18 if front else -24, 0, 0), Vector3(-52 if front else 40, 0, 0), Vector3(-30 if front else 26, 0, 0), Vector3(8 if front else -6, 0, 0), Vector3.ZERO])
		_keys(hurt, "Rig:position", [0.0, .08, .32], [Vector3.ZERO, Vector3(0, .04, -.16), Vector3.ZERO])
		_keys(hurt, "Rig:rotation_degrees", [0.0, .08, .32], [Vector3.ZERO, Vector3(-10, 0, 8), Vector3.ZERO])
		_keys(hurt, "Rig/Head/Jaw:rotation_degrees", [0.0, .08, .32], [Vector3.ZERO, Vector3(26, 0, 0), Vector3.ZERO])
	library.add_animation(&"idle", idle)
	library.add_animation(&"run", run)
	library.add_animation(&"attack", attack)
	library.add_animation(&"hurt", hurt)
	_attach(root, library)

static func _attach(root: Node3D, library: AnimationLibrary) -> void:
	_fill_missing_tracks(root, library)
	var animator := AnimationPlayer.new()
	animator.name = "AnimationPlayer"
	animator.add_animation_library(&"", library)
	root.add_child(animator)

## A property one clip animates must be keyed by every clip, or it keeps whatever
## value the previous clip left (a death tumble would leak into idle).
static func _fill_missing_tracks(root: Node3D, library: AnimationLibrary) -> void:
	var paths := {}
	for clip_name in library.get_animation_list():
		var clip := library.get_animation(clip_name)
		for track in clip.get_track_count():
			paths[clip.track_get_path(track)] = true
	for clip_name in library.get_animation_list():
		var clip := library.get_animation(clip_name)
		for path: NodePath in paths:
			if clip.find_track(path, Animation.TYPE_VALUE) >= 0:
				continue
			var node := root.get_node_or_null(NodePath(path.get_concatenated_names()))
			if node == null:
				continue
			var value: Variant = node.get_indexed(NodePath(path.get_concatenated_subnames()))
			_keys(clip, str(path), [0.0], [value])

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
