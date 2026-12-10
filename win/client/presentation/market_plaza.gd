extends Node3D

const NAME_KEYS := [
	"shop.weapons.and.ammunition.4e4bb5",
	"shop.armor.b958ca",
	"shop.medical.7e5c5a",
	"shop.food.and.synthesis.00251e",
]
const NPCS := ["market_mercenary", "market_engineer", "market_nurse", "market_chef"]
const STALLS := ["", "armor", "medical", "food"]
const COLORS := [Color("#ffbc54"), Color("#a4ce57"), Color("#51caff"), Color("#ff6356")]
const STONE := [Color("#5b5978"), Color("#666580"), Color("#77728e"), Color("#625e77")]

func build(shop: Dictionary) -> void:
	var size := Vector2(int(shop.w), int(shop.h))
	for z in range(1, int(size.y) - 1):
		for x in range(1, int(size.x) - 1):
			var shade := (x * 17 + z * 13 + x * z) % STONE.size()
			_box(self, Vector3(x + 0.5, 0.025, z + 0.5), Vector3(0.975, 0.08, 0.975), STONE[shade])
	var center := Vector3(size.x * 0.5, 0, size.y * 0.5 + 2.2)
	var seal := ["0111110", "1111111", "1101011", "1111111", "0111110", "0010100"]
	for row in seal.size():
		for column in seal[row].length():
			if seal[row][column] == "1":
				var mark := Vector3(size.x * 0.5 + (column - 3) * 0.21, 0.071, size.y * 0.5 - 0.9 + row * 0.21)
				_box(self, mark, Vector3(0.21, 0.012, 0.21), Color("#a7c5e6"), true)
	_box(self, center + Vector3.UP * 0.10, Vector3(2.8, 0.12, 2.8), Color("#343451"))
	for offset in [-1.42, 1.42]:
		_box(self, center + Vector3(offset, 0.09, 0), Vector3(0.05, 0.07, 2.9), COLORS[2], true)
		_box(self, center + Vector3(0, 0.09, offset), Vector3(2.9, 0.07, 0.05), COLORS[2], true)
	_box(self, center + Vector3.UP * 0.23, Vector3(1.42, 0.23, 1.42), Color("#676383"))
	_box(self, center + Vector3.UP * 0.41, Vector3(1.02, 0.16, 1.02), Color("#343451"))
	for offset in [-0.48, 0.48]:
		_box(self, center + Vector3(offset, 0.33, -0.73), Vector3(0.22, 0.12, 0.06), Color("#ffd16b"), true)
	var gem := _box(self, center + Vector3.UP * 0.68, Vector3(0.65, 0.65, 0.65), Color("#22aee9"), true)
	gem.rotation_degrees.y = 45
	var entrance := Vector3(size.x * 0.5, 0, size.y - 0.80)
	for step in 3:
		var level := 0.10 + step * 0.10
		_box(self, entrance + Vector3(0, level * 0.5, -1.65 + step * 0.58), Vector3(2.55, level, 0.57), STONE[1])
		_box(self, entrance + Vector3(0, level, -1.94 + step * 0.58), Vector3(2.35, 0.045, 0.045), COLORS[2], true)
	for side in [-1, 1]:
		var pillar := entrance + Vector3(side * 1.52, 0, 0)
		_box(self, pillar + Vector3.UP * 0.85, Vector3(0.58, 1.70, 0.60), Color("#343d62"))
		_box(self, pillar + Vector3.UP * 1.73, Vector3(0.75, 0.12, 0.75), STONE[2])
		_box(self, pillar + Vector3(0, 1.37, -0.31), Vector3(0.23, 0.18, 0.045), Color("#ffd16b"), true)
		for z in [size.y * 0.5 - 1.4, size.y * 0.5 + 1.4]:
			var edge_x := 1.55 if side < 0 else size.x - 1.55
			_planter(self, Vector3(edge_x, 0, z))
			_box(self, Vector3(edge_x, 0.13, z + 0.42), Vector3(0.38, 0.16, 0.07), COLORS[2], true)
	for direction in [-1, 1]:
		for x in [3.0, size.x - 3.0]:
			var z := 1.2 if direction < 0 else size.y - 1.2
			_lamp(self, Vector3(x, 0.4, z))
			_planter(self, Vector3(x, 0.0, z + (-1.0 if direction > 0 else 1.0)))

static func build_merchant(id: int, models: ModelCatalog) -> Node3D:
	var group := Node3D.new()
	var color: Color = COLORS[id]
	var side := 1.0 if id in [0, 2] else -1.0
	var stall_at := Vector3(side * 1.05, 0.22, 1.55)
	_box(group, stall_at - Vector3.UP * 0.14, Vector3(4.75, 0.28, 2.7), Color("#706781"))
	_box(group, stall_at + Vector3(0, -0.07, -1.37), Vector3(4.5, 0.16, 0.07), color, true)
	if id == 0:
		var stall := _add_model(group, models, "market_weapon_shop", 4.45, stall_at)
		if stall != null:
			stall.rotate_y(PI)
	else:
		var themed_stall := _add_model(group, models, "market_" + STALLS[id] + "_stall", 4.45, stall_at)
		if themed_stall == null:
			_build_stall(group, STALLS[id], stall_at, color)
	var npc := _add_model(group, models, NPCS[id], 0.92, Vector3(0, 0.05, 0))
	if npc != null:
		npc.rotate_y(PI)
		for child in npc.find_children("*", "AnimationPlayer", true, false):
			var animation := child as AnimationPlayer
			if animation.has_animation("idle"):
				animation.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
				animation.play("idle")
	_banner(group, Vector3(-side * 1.65, 0, 0.50), color)
	_planter(group, Vector3(side * 2.15, 0, -0.55))
	var label := Label3D.new()
	label.text = Locale.tr_key(NAME_KEYS[id])
	label.modulate = color.lightened(0.33)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 42
	label.outline_size = 9
	label.pixel_size = 0.006
	label.position.y = 1.65
	group.add_child(label)
	for x in [-2.0, 2.0]:
		_lamp(group, stall_at + Vector3(x, 0.9, -0.98))
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ffbd78")
	glow.light_energy = 0.32
	glow.omni_range = 3.6
	glow.position = stall_at + Vector3(0, 1.9, -1.4)
	group.add_child(glow)
	return group

static func _build_stall(parent: Node3D, key: String, at: Vector3, color: Color) -> void:
	var wood := Color("#80503a") if key != "medical" else Color("#a5b7d0")
	_box(parent, at + Vector3.UP * 1.08, Vector3(4.3, 2.16, 1.82), wood)
	_texture(parent, key + "_front", at + Vector3(0, 1.04, -0.917), Vector2(4.22, 2.04), Vector3(0, PI, 0))
	_box(parent, at + Vector3(0, 2.16, -0.09), Vector3(4.48, 0.25, 2.2), color.darkened(0.16))
	_texture(parent, key + "_roof", at + Vector3(0, 2.29, -0.07), Vector2(4.38, 2.1), Vector3(-PI / 2.0, 0, 0))
	for index in 8:
		var shade := color if index % 2 == 0 else Color("#fff1cf")
		_box(parent, at + Vector3(-1.93 + index * 0.55, 1.95, -1.12), Vector3(0.53, 0.19, 0.48), shade)
	for x in [-2.1, 2.1]:
		_box(parent, at + Vector3(x, 1.0, -0.94), Vector3(0.14, 2.0, 0.15), color.darkened(0.3))
	_box(parent, at + Vector3(0, 0.76, -1.02), Vector3(4.18, 0.13, 0.25), wood.lightened(0.23))
	_box(parent, at + Vector3(0, 2.42, -0.39), Vector3(0.92, 0.35, 0.45), color)
	if key == "medical":
		_box(parent, at + Vector3(0, 2.46, -0.635), Vector3(0.30, 0.08, 0.06), Color.WHITE, true)
		_box(parent, at + Vector3(0, 2.46, -0.64), Vector3(0.08, 0.28, 0.06), Color.WHITE, true)
	elif key == "food":
		_box(parent, at + Vector3(0, 2.67, -0.4), Vector3(0.72, 0.31, 0.45), Color("#fff0d9"))
		_box(parent, at + Vector3(0, 2.88, -0.4), Vector3(0.94, 0.19, 0.52), Color("#fff0d9"))
	else:
		_box(parent, at + Vector3(0, 2.63, -0.4), Vector3(0.64, 0.51, 0.35), Color("#496433"))
		for x in [-0.17, 0.17]:
			_box(parent, at + Vector3(x, 2.62, -0.59), Vector3(0.07, 0.30, 0.05), Color("#e6bd68"))

static func _add_model(parent: Node3D, models: ModelCatalog, key: String, width: float, at: Vector3) -> Node3D:
	var model := models.instantiate_any([key], width)
	if model == null:
		return null
	model.position = at - Vector3.UP * models.model_bounds(model).position.y
	parent.add_child(model)
	return model

static func _texture(parent: Node3D, name: String, at: Vector3, size: Vector2, rotation: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://mold/market/%s.jpg" % name)
	material.roughness = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := QuadMesh.new()
	mesh.size = size
	_mesh(parent, mesh, material, at).rotation = rotation

static func _banner(parent: Node3D, at: Vector3, color: Color) -> void:
	_box(parent, at + Vector3.UP * 0.78, Vector3(0.09, 1.56, 0.09), Color("#494153"))
	_box(parent, at + Vector3(0.22, 1.46, 0), Vector3(0.62, 0.07, 0.10), Color("#ffc76b"))
	_box(parent, at + Vector3(0.23, 1.08, 0), Vector3(0.39, 0.66, 0.07), color.darkened(0.26))
	_box(parent, at + Vector3(0.23, 1.08, -0.04), Vector3(0.13, 0.17, 0.03), color, true)

static func _planter(parent: Node3D, at: Vector3) -> void:
	_box(parent, at + Vector3.UP * 0.15, Vector3(0.73, 0.28, 0.64), Color("#645974"))
	for i in 3:
		var x := (i - 1) * 0.19
		var y := 0.38 + 0.09 * (i % 2)
		_box(parent, at + Vector3(x, y, 0), Vector3(0.20, 0.27, 0.33), Color("#4d833d").lightened(i * 0.07))
		_box(parent, at + Vector3(x, y + 0.16, 0), Vector3(0.09, 0.09, 0.09), Color("#ffd7e7"))

static func _lamp(parent: Node3D, at: Vector3) -> void:
	_box(parent, at, Vector3(0.25, 0.65, 0.25), Color("#393249"))
	_box(parent, at + Vector3.UP * 0.29, Vector3(0.31, 0.23, 0.31), Color("#ffd16b"), true)

static func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, bright := false) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if bright:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, material, at)

static func _mesh(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance
