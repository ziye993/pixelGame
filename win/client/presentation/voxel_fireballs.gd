extends Node3D
## Voxel fireballs for the flying monster's breath.
##
## Each fireball is a cluster of glowing cubes (a white-hot core, an orange
## shell, dark-red embers) that tumbles along an arc from the monster's mouth
## to its fire patch, sheds shrinking ember cubes as a trail and bursts into
## bouncing cubes on landing. Everything is presentation: the fire patches and
## their damage come from the server unchanged.

const FLIGHT := 0.5
const ARC := 1.2
const TRAIL_EVERY := 0.028
const TRAIL_LIFE := 0.38
const BURST_LIFE := 0.7
const CORE := Color("#fff1a8")
const SHELL := Color("#ff8a2a")
const EMBER := Color("#d2362a")
const SMOKE := Color("#3b2c40")
const DUST := Color("#8c8a6e")

var _balls: Array[Dictionary] = []
var _bits: Array[Dictionary] = []
var _materials := {}
var _cube := BoxMesh.new()

func _ready() -> void:
	name = "VoxelFireballs"
	_cube.size = Vector3.ONE
	set_process(false)

func active_count() -> int:
	return _balls.size()

## Launches one fireball after `delay` seconds; `landed` is called on impact.
func launch(from: Vector3, to: Vector3, delay := 0.0, landed := Callable(), source: Node3D = null) -> void:
	var ball := Node3D.new()
	ball.visible = false
	add_child(ball)
	_cube_at(ball, Vector3.ZERO, 0.17, CORE, 3.2)
	for index in 6:
		var dir := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK][index] as Vector3
		_cube_at(ball, dir * 0.1, 0.12, SHELL, 1.8).rotation = Vector3(index * 0.7, index * 1.1, 0)
	for index in 4:
		var corner := Vector3(1 if index % 2 else -1, 1 if index < 2 else -1, 1 if index in [0, 3] else -1) * 0.1
		_cube_at(ball, corner, 0.08, EMBER, 1.1)
	ball.global_position = from
	_balls.append({"node": ball, "from": from, "to": to, "age": -delay, "trail": 0.0, "landed": landed, "source": source})
	set_process(true)

func _process(delta: float) -> void:
	var live: Array[Dictionary] = []
	for ball in _balls:
		var node := ball.node as Node3D
		ball.age = float(ball.age) + delta
		if float(ball.age) < 0.0:
			live.append(ball)
			continue
		if not node.visible:
			# Fire from wherever the mouth is at the moment of release.
			var source = ball.get("source")
			if is_instance_valid(source) and source is Node3D:
				ball.from = (source as Node3D).global_position
		node.visible = true
		var t := minf(float(ball.age) / FLIGHT, 1.0)
		var point := (ball.from as Vector3).lerp(ball.to, t) + Vector3.UP * ARC * 4.0 * t * (1.0 - t)
		node.global_position = point
		node.rotation += Vector3(9.0, 6.5, 4.0) * delta
		var grow := 0.55 + 0.45 * smoothstep(0.0, 0.25, t)
		node.scale = Vector3.ONE * grow
		ball.trail = float(ball.trail) + delta
		while float(ball.trail) >= TRAIL_EVERY:
			ball.trail = float(ball.trail) - TRAIL_EVERY
			_spawn_bit(point + Vector3(randf_range(-.05, .05), randf_range(-.05, .05), randf_range(-.05, .05)), Vector3(0, 0.45, 0), 0.13, TRAIL_LIFE, false)
		if t >= 1.0:
			_burst(ball.to)
			if (ball.landed as Callable).is_valid():
				(ball.landed as Callable).call()
			node.queue_free()
		else:
			live.append(ball)
	_balls = live
	var bits: Array[Dictionary] = []
	for bit in _bits:
		var cube := bit.node as MeshInstance3D
		bit.age = float(bit.age) + delta
		var life := float(bit.life)
		if float(bit.age) >= life:
			cube.queue_free()
			continue
		var velocity: Vector3 = bit.velocity
		if bit.gravity:
			velocity.y -= 9.0 * delta
		cube.position += velocity * delta
		if bit.gravity and cube.position.y < 0.05:
			cube.position.y = 0.05
			velocity *= Vector3(0.6, -0.35, 0.6)
		bit.velocity = velocity
		var k := float(bit.age) / life
		cube.scale = Vector3.ONE * float(bit.size) * (1.0 - k * (0.4 if bit.gravity else 1.0))
		# Embers cool from orange through red into smoke, in whole colour steps.
		var stage := mini(int(k * 3.0), 2)
		if bit.get("dust", false):
			cube.material_override = _material(DUST.lerp(SMOKE, k), 0.0)
		else:
			cube.material_override = _material([SHELL, EMBER, SMOKE][stage], [1.6, 0.9, 0.0][stage])
		bits.append(bit)
	_bits = bits
	if _balls.is_empty() and _bits.is_empty():
		set_process(false)

func _burst(at: Vector3) -> void:
	for index in 12:
		var angle := TAU * index / 12.0 + randf_range(-0.2, 0.2)
		var out := Vector3(cos(angle), 0, sin(angle)) * randf_range(1.2, 2.6)
		_spawn_bit(at + Vector3.UP * 0.12, out + Vector3.UP * randf_range(2.0, 3.6), randf_range(0.09, 0.16), BURST_LIFE, true)
	for index in 4:
		_spawn_bit(at + Vector3.UP * 0.2, Vector3(randf_range(-.3, .3), randf_range(1.0, 1.8), randf_range(-.3, .3)), 0.22, BURST_LIFE * 0.8, false)

func _spawn_bit(at: Vector3, velocity: Vector3, size: float, life: float, gravity: bool) -> void:
	var cube := MeshInstance3D.new()
	cube.mesh = _cube
	cube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cube.material_override = _material(SHELL, 1.6)
	cube.scale = Vector3.ONE * size
	cube.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	add_child(cube)
	cube.global_position = at
	_bits.append({"node": cube, "velocity": velocity, "age": 0.0, "life": life, "size": size, "gravity": gravity})
	set_process(true)

func _cube_at(parent: Node3D, at: Vector3, size: float, color: Color, glow: float) -> MeshInstance3D:
	var cube := MeshInstance3D.new()
	cube.mesh = _cube
	cube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cube.material_override = _material(color, glow)
	cube.scale = Vector3.ONE * size
	cube.position = at
	parent.add_child(cube)
	return cube

func _material(color: Color, glow: float) -> StandardMaterial3D:
	var key := "%s:%.2f" % [color.to_html(), glow]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.9
		if glow > 0.0:
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = glow
		_materials[key] = material
	return _materials[key]

## Killing-blow sparks: a white-hot pop with cubes thrown along the hit.
func impact_burst(at: Vector3, knock: Vector3) -> void:
	for index in 10:
		var spread := Vector3(randf_range(-1.0, 1.0), randf_range(0.6, 1.8), randf_range(-1.0, 1.0))
		_spawn_bit(at, knock * randf_range(2.5, 4.5) + spread * 1.6, randf_range(0.06, 0.12), 0.45, true)
	_spawn_bit(at, Vector3.ZERO, 0.45, 0.12, false)

## Heavy beast's stomp: a ring of dust and stone cubes skidding outward.
func stomp_ring(at: Vector3) -> void:
	for index in 16:
		var angle := TAU * index / 16.0
		var out := Vector3(cos(angle), 0, sin(angle))
		var bit_index := _bits.size()
		_spawn_bit(at + out * 0.6 + Vector3.UP * 0.08, out * randf_range(3.0, 4.2) + Vector3.UP * randf_range(0.8, 1.6), randf_range(0.10, 0.17), 0.55, true)
		(_bits[bit_index].node as MeshInstance3D).set_meta("dust", true)
		_bits[bit_index]["dust"] = true
