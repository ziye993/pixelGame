extends MeshInstance3D

const BLOCKING_RESOURCES := ["crate", "iron", "brick", "grass", "tree"]
const LocalCollisionScript = preload("res://prediction/local_collision.gd")
const GROUND_LIFT := 0.036
const RIM_COLOR := Color("#172b42")
const STATE_COLORS := {
	"valid": Color("#71dcea"),
	"blocked": Color("#f28b81"),
	"pending": Color("#f5c973"),
	"confirmed": Color("#b2ecc8"),
}

var _state := ""
var _elapsed := 0.0
var _shapes := {}
var _material := StandardMaterial3D.new()


func _ready() -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()
	set_process(false)


static func candidate_status(tile: Vector2i, size: Vector2i, terrain, cells: Array, actors: Dictionary, self_id: String, shops: Array) -> String:
	if tile.x < 0 or tile.y < 0 or tile.x >= size.x or tile.y >= size.y:
		return ""
	var index := tile.y * size.x + tile.x
	if index >= terrain.length():
		return ""
	if terrain.unicode_at(index) != 48:
		return "blocked"
	for shop: Dictionary in shops:
		var origin := Vector2i(int(shop.get("x", 0)), int(shop.get("y", 0)))
		var span := Vector2i(int(shop.get("w", 0)), int(shop.get("h", 0)))
		if Rect2i(origin, span).has_point(tile):
			return "blocked"
	for cell: Dictionary in cells:
		if int(cell.get("x", -1)) != tile.x or int(cell.get("y", -1)) != tile.y:
			continue
		var kind := str(cell.get("kind", ""))
		if kind == "water" or (int(cell.get("hp", 0)) > 0 and kind in BLOCKING_RESOURCES):
			return "blocked"
	var center := Vector2(tile) + Vector2.ONE * 0.5
	var body_diameter := LocalCollisionScript.COLLISION_RADIUS * 2.0
	for id in actors:
		if str(id) == self_id:
			continue
		var actor: Dictionary = actors[id]
		if int(actor.get("hp", 0)) <= 0 or not str(actor.get("shopId", "")).is_empty() or not actor.has("x") or not actor.has("y"):
			continue
		if center.distance_squared_to(Vector2(float(actor.x), float(actor.y))) < body_diameter * body_diameter:
			return "blocked"
	# A locally clear tile is a candidate. Only the server can confirm it.
	return "valid"


func present(tile: Vector2i, state: String, surface_height: float) -> void:
	if not STATE_COLORS.has(state):
		clear()
		return
	position = Vector3(tile.x + 0.5, surface_height + GROUND_LIFT, tile.y + 0.5)
	if state == _state:
		return
	_state = state
	_elapsed = 0.0
	if not _shapes.has(state):
		_shapes[state] = _build_shape(state, STATE_COLORS[state])
	mesh = _shapes[state]
	_material.albedo_color = Color.WHITE
	show()
	set_process(state == "pending")


func clear() -> void:
	_state = ""
	hide()
	set_process(false)


func _process(delta: float) -> void:
	_elapsed += delta
	var light := 0.90 + sin(_elapsed * TAU * 1.65) * 0.09
	_material.albedo_color = Color(light, light, light)


func _build_shape(state: String, color: Color) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var corner := Vector2(x, z) * 0.435
			var length := 0.14 if state == "blocked" else 0.22
			_stroke(vertices, colors, corner, corner - Vector2(x * length, 0), color)
			_stroke(vertices, colors, corner, corner - Vector2(0, z * length), color)
	match state:
		"valid":
			_stroke(vertices, colors, Vector2(-0.105, 0), Vector2(0.105, 0), color)
			_stroke(vertices, colors, Vector2(0, -0.105), Vector2(0, 0.105), color)
		"blocked":
			_stroke(vertices, colors, Vector2(-0.18, -0.18), Vector2(0.18, 0.18), color)
			_stroke(vertices, colors, Vector2(-0.18, 0.18), Vector2(0.18, -0.18), color)
		"pending":
			for x in [-0.17, 0.0, 0.17]:
				_stroke(vertices, colors, Vector2(x - 0.021, 0), Vector2(x + 0.021, 0), color)
		"confirmed":
			_stroke(vertices, colors, Vector2(0.20, 0.0), Vector2(0.058, -0.14), color)
			_stroke(vertices, colors, Vector2(0.058, -0.14), Vector2(-0.21, 0.155), color)
			for side in [-0.435, 0.435]:
				_stroke(vertices, colors, Vector2(side, -0.083), Vector2(side, 0.083), color)
				_stroke(vertices, colors, Vector2(-0.083, side), Vector2(0.083, side), color)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


func _stroke(vertices: PackedVector3Array, colors: PackedColorArray, start: Vector2, end: Vector2, color: Color) -> void:
	var heading := start.direction_to(end)
	_quad(vertices, colors, start - heading * 0.015, end + heading * 0.015, heading.orthogonal() * 0.039, 0.0, RIM_COLOR)
	_quad(vertices, colors, start, end, heading.orthogonal() * 0.025, 0.003, color)


func _quad(vertices: PackedVector3Array, colors: PackedColorArray, start: Vector2, end: Vector2, side: Vector2, y: float, color: Color) -> void:
	for point in [start + side, start - side, end + side, end + side, start - side, end - side]:
		vertices.append(Vector3(point.x, y, point.y))
		colors.append(color)
