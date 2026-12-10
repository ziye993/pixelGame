extends Node3D

## The engineer build laser's beam, in the spirit of a colony-sim construction
## laser: a steady mint beam from the tool's lens to the blueprint, with energy
## packets running along it, a rotating reticle and sparks where it lands, and
## a scan plane sweeping the blueprint while it is fed. Purely visual: the tool
## deals no damage, and construction is the existing supply action.
##
## Drive it every frame with `aim(from, to, bounds)` while the beam holds; call
## `stop()` when it lets go (it fades out) and `pulse()` on each supply pulse.

const MINT := Color("#5ff0c8")
const CORE := Color("#e9fff8")
const FADE_IN := 0.08
const FADE_OUT := 0.14
const PACKETS := 3
const PACKET_SPEED := 7.0
const SCAN_PERIOD := 1.3
const PULSE_TIME := 0.22

var _core: MeshInstance3D
var _glow: MeshInstance3D
var _packets: Array[MeshInstance3D] = []
var _reticle: Node3D
var _impact: MeshInstance3D
var _scan: MeshInstance3D
var _sparks: CPUParticles3D
var _burst: CPUParticles3D
var _impact_light: OmniLight3D
var _lens_light: OmniLight3D
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _bounds := AABB()
var _holding := false
var _strength := 0.0
var _reach := 0.0
var _time := 0.0
var _pulse := 0.0

func _ready() -> void:
	top_level = true
	_core = _bar(CORE, 2.4)
	_glow = _bar(MINT, 1.0, 0.32)
	for i in PACKETS:
		_packets.append(_bar(CORE, 3.0))
	_reticle = Node3D.new()
	add_child(_reticle)
	for side in 4:
		var edge := _box(Vector3(0.26, 0.022, 0.022), MINT, 1.6)
		var angle := side * PI / 2.0
		edge.position = Vector3(cos(angle), sin(angle), 0.0) * 0.12
		edge.rotation.z = angle + PI / 2.0
		_reticle.add_child(edge)
	_impact = _box(Vector3(0.09, 0.09, 0.09), CORE, 3.0)
	add_child(_impact)
	_scan = _box(Vector3.ONE, MINT, 1.2, 0.30)
	add_child(_scan)
	_sparks = _spark_emitter(26, 0.42, 0.0)
	_burst = _spark_emitter(30, 0.5, 1.0)
	_burst.one_shot = true
	_impact_light = OmniLight3D.new()
	_impact_light.light_color = MINT
	_impact_light.omni_range = 2.4
	_impact_light.shadow_enabled = false
	add_child(_impact_light)
	_lens_light = OmniLight3D.new()
	_lens_light.light_color = MINT
	_lens_light.omni_range = 0.9
	_lens_light.shadow_enabled = false
	add_child(_lens_light)
	visible = false

## Holds the beam from `from` (the tool's lens) onto `to`, a point on the
## blueprint whose world bounds are `bounds`.
func aim(from: Vector3, to: Vector3, bounds: AABB) -> void:
	if not _holding:
		_holding = true
		if _strength <= 0.0:
			_reach = 0.0
			_time = 0.0
	_from = from
	_to = to
	_bounds = bounds
	visible = true

func stop() -> void:
	_holding = false

func holding() -> bool:
	return _holding

## One supply pulse landed: a brighter flash and a burst of sparks.
func pulse() -> void:
	_pulse = PULSE_TIME
	if is_instance_valid(_burst):
		_burst.restart()
		_burst.emitting = true

func _process(delta: float) -> void:
	_strength = move_toward(_strength, 1.0 if _holding else 0.0, delta / (FADE_IN if _holding else FADE_OUT))
	_sparks.emitting = _holding
	if _strength <= 0.0 and not _burst.emitting:
		visible = false
		return
	_time += delta
	_pulse = maxf(0.0, _pulse - delta)
	var span := _to - _from
	var length := span.length()
	if length < 0.01:
		return
	_reach = minf(length, _reach + delta * length / FADE_IN) if _holding else length
	var direction := span / length
	var up := Vector3.UP if absf(direction.y) < 0.98 else Vector3.RIGHT
	var along := Basis.looking_at(direction, up)
	var flash := 1.0 + 0.8 * (_pulse / PULSE_TIME)
	var flicker := 0.86 + 0.14 * sin(_time * 71.0) * sin(_time * 23.0 + 1.3)
	var middle := _from + direction * _reach * 0.5
	_core.global_transform = Transform3D(along * Basis.from_scale(Vector3(0.016 * flash, 0.016 * flash, _reach)), middle)
	_glow.global_transform = Transform3D(along * Basis.from_scale(Vector3(0.07, 0.07, _reach) * Vector3(flicker * flash, flicker * flash, 1.0)), middle)
	_set_alpha(_core, _strength)
	_set_alpha(_glow, 0.32 * _strength * flicker)
	for i in _packets.size():
		var travel := fposmod(_time * PACKET_SPEED + float(i) / _packets.size() * length, length)
		var packet := _packets[i]
		packet.visible = travel <= _reach
		packet.global_transform = Transform3D(along * Basis.from_scale(Vector3(0.03, 0.03, 0.14)), _from + direction * travel)
		_set_alpha(packet, _strength)
	var landed := _reach >= length - 0.001
	_reticle.visible = landed
	_impact.visible = landed
	if landed:
		_reticle.global_transform = Transform3D(along * Basis(Vector3.BACK, _time * 3.2) * Basis.from_scale(Vector3.ONE * (0.9 + 0.12 * sin(_time * 9.0)) * flash), _to - direction * 0.03)
		_impact.global_transform = Transform3D(along * Basis(Vector3.BACK, PI / 4.0) * Basis.from_scale(Vector3.ONE * flicker * flash), _to - direction * 0.02)
		for edge in _reticle.get_children():
			_set_alpha(edge as MeshInstance3D, _strength)
		_set_alpha(_impact, _strength)
	_sparks.global_position = _to - direction * 0.04
	_burst.global_position = _sparks.global_position
	var spray := Basis.looking_at(-direction, up)
	_sparks.global_basis = spray
	_burst.global_basis = spray
	_impact_light.global_position = _to - direction * 0.25
	_impact_light.light_energy = (1.1 + 1.4 * (_pulse / PULSE_TIME)) * flicker * _strength if landed else 0.0
	_lens_light.global_position = _from
	_lens_light.light_energy = 0.55 * _strength * flicker
	# The scan plane sweeps the blueprint bottom to top and back.
	var has_bounds := _bounds.size.length_squared() > 0.0001
	_scan.visible = has_bounds and landed
	if _scan.visible:
		var phase := 0.5 - 0.5 * cos(_time * TAU / SCAN_PERIOD)
		var height := _bounds.position.y + _bounds.size.y * phase
		var center := _bounds.get_center()
		_scan.global_transform = Transform3D(Basis.from_scale(Vector3(_bounds.size.x + 0.06, 0.018, _bounds.size.z + 0.06)), Vector3(center.x, height, center.z))
		_set_alpha(_scan, 0.30 * _strength * (0.75 + 0.25 * flicker))

func _bar(color: Color, glow: float, alpha := 1.0) -> MeshInstance3D:
	var bar := _box(Vector3.ONE, color, glow, alpha)
	add_child(bar)
	return bar

func _box(size: Vector3, color: Color, glow: float, alpha := 1.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(color, alpha)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = glow
	material.set_meta("alpha", alpha)
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part

func _set_alpha(part: MeshInstance3D, alpha: float) -> void:
	var material := (part.mesh as BoxMesh).material as StandardMaterial3D
	material.albedo_color.a = clampf(alpha, 0.0, 1.0)

func _spark_emitter(amount: int, lifetime: float, explosiveness: float) -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	sparks.top_level = true
	sparks.amount = amount
	sparks.lifetime = lifetime
	sparks.explosiveness = explosiveness
	sparks.local_coords = false
	sparks.emitting = false
	sparks.direction = Vector3(0, 0, -1)
	sparks.spread = 62.0
	sparks.initial_velocity_min = 1.1
	sparks.initial_velocity_max = 2.9
	sparks.gravity = Vector3(0, -7.5, 0)
	sparks.damping_min = 1.0
	sparks.damping_max = 2.5
	sparks.scale_amount_min = 0.6
	sparks.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(CORE, 1.0))
	ramp.set_color(1, Color(MINT, 0.0))
	ramp.add_point(0.35, Color(MINT, 0.95))
	sparks.color_ramp = ramp
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.035, 0.035, 0.035)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mesh.material = material
	sparks.mesh = mesh
	add_child(sparks)
	return sparks
