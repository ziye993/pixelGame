extends Node3D

const HOLSTER_TIME := 0.070
const DRAW_TIME := 0.128
const LONG_GUN := [Vector3(0.035, -0.35, -0.028), Vector3(-0.31, 0.11, -0.14)]
const SIDEARM := [Vector3(0.025, -0.26, -0.046), Vector3(-0.24, 0.05, -0.11)]
const HAMMER := [Vector3(0.052, -0.42, -0.032), Vector3(-0.25, 0.13, -0.18)]

var _outgoing: Node3D
var _incoming: Node3D
var _holster_pose: Array
var _draw_pose: Array
var _pose_scale := 1.0
var _age := 0.0


# Copy only draw nodes. The hand socket, muzzle, reload and melee probes
# continue to use the original live model throughout the transition.
static func capture(source: Node3D, reference: Node3D, excluded: Node3D) -> Node3D:
	if not is_instance_valid(source) or not is_instance_valid(reference):
		return null
	var proxy := Node3D.new()
	var inverse := reference.global_transform.affine_inverse()
	for child in source.find_children("*", "MeshInstance3D", true, false):
		var original := child as MeshInstance3D
		if original.mesh == null or not original.is_visible_in_tree() or (is_instance_valid(excluded) and (original == excluded or excluded.is_ancestor_of(original))):
			continue
		var part := MeshInstance3D.new()
		part.mesh = original.mesh
		part.material_override = original.material_override
		part.material_overlay = original.material_overlay
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.layers = original.layers
		for surface in original.get_surface_override_material_count():
			var material := original.get_surface_override_material(surface)
			if material != null:
				part.set_surface_override_material(surface, material)
		part.transform = inverse * original.global_transform
		proxy.add_child(part)
	if proxy.get_child_count() == 0:
		proxy.free()
		return null
	return proxy


func begin(outgoing: Node3D, incoming: Node3D, previous_weapon: String, incoming_weapon: String, viewmodel: bool) -> void:
	name = "WeaponMountTransition"
	_outgoing = outgoing
	_incoming = incoming
	_holster_pose = _pose_for(previous_weapon)
	_draw_pose = _pose_for(incoming_weapon)
	_pose_scale = 1.0 if viewmodel else 0.46
	if _outgoing != null:
		_outgoing.name = "Holstering"
		add_child(_outgoing)
	else:
		_age = HOLSTER_TIME
	_incoming.name = "Drawing"
	add_child(_incoming)
	advance(0.0)


func advance(delta: float) -> bool:
	_age += delta
	if _age < HOLSTER_TIME:
		_outgoing.show()
		_incoming.hide()
		_apply_pose(_outgoing, _holster_pose, smoothstep(0.0, HOLSTER_TIME, _age))
	else:
		if _outgoing != null:
			_outgoing.hide()
		_incoming.show()
		var remaining := 1.0 - clampf((_age - HOLSTER_TIME) / DRAW_TIME, 0.0, 1.0)
		_apply_pose(_incoming, _draw_pose, pow(remaining, 2.6))
	return _age < HOLSTER_TIME + DRAW_TIME


func _pose_for(weapon: String) -> Array:
	match weapon:
		"pistol", "activity_medic_heal_pistol", "activity_engineer_builder": return SIDEARM
		"hammer": return HAMMER
	return LONG_GUN


func _apply_pose(proxy: Node3D, pose: Array, weight: float) -> void:
	var blend := weight * _pose_scale
	proxy.position = (pose[0] as Vector3) * blend
	proxy.rotation = (pose[1] as Vector3) * blend
