extends Node

const Paint = preload("res://presentation/voxel_paint.gd")
const HitRim = preload("res://presentation/hit_rim.gdshader")
const HealthBars = preload("res://ui/health_bars.gd")
const LifeVignette = preload("res://presentation/life_vignette.gd")
const MeleeTrail = preload("res://presentation/melee_trail.gd")

signal melee_swing(weapon_id: String)
# Local presentation for a bullet that hits a living actor.
# Numbers, tint, sparks, and screen shake stay on the shooter's client.
# The shake offset is in screen pixels and is applied by a second camera,
# so ground picking on TEMPORARY_CAMERA does not move.

enum NumberSource { OBSERVED, LOCAL }

const NUMBER_COLOR := Color("#edf5ff")
const HEAVY_NUMBER_COLOR := Color("#ffd684")
const OBSERVED_NUMBER_COLOR := Color("#b9c8d3")
const NUMBER_OUTLINE := Color("#07101c")
const CREAM := Color("#fff0cd")
const RED_TINT := Color("#ff7761")
const SPARK_CORE := Color(1.0, 0.95, 0.82, 1.0)
const SPARK_EDGE := Color(1.0, 0.60, 0.19, 1.0)

const NUMBER_LIFE := 0.620
const OBSERVED_NUMBER_LIFE := 0.500
const NUMBER_FADE := 0.175
const NUMBER_RISE := 54.0
const MERGE_WINDOW := 0.115
const POP_TIME := 0.090
const NUMBER_LIMIT := 16
const VISIBLE_NUMBER_LIMIT := 12
const SPARK_LIMIT := 24
const PAINT_LIMIT := 12
const PAINT_STAMPS_PER_FRAME := 4
const OBSERVED_STAMPS_PER_FRAME := PAINT_STAMPS_PER_FRAME - 1
const TINT_LIMIT := 24
const NUMBER_LANES := [0, 1, -1, 2, -2]
const NUMBER_MAX_LIFT := 82.0
const HEAVY_DAMAGE := 50
const TINT_CREAM := 0.045
const TINT_LIFE := 0.155
const TINT_RETRIGGER := 0.095
const TINT_STRENGTH := 0.58
const SPARK_LIFE := 0.148
const SURFACE_SPARK_LIMIT := 4
const SURFACE_SPARK_RANGE := 24.0
const SURFACE_CONTACT_OFFSET := 0.045
# Chip count, tint, lifetime, transverse scale, length, and spread radius.
const SURFACE_SPARKS := {
	"stone": [4, Color("#d2dae0"), 0.156, 1.0, 0.064, 0.076],
	"wood": [4, Color("#e3a268"), 0.142, 0.78, 0.092, 0.067],
	"metal": [5, Color("#ffd487"), 0.108, 0.58, 0.172, 0.051],
	"ground": [3, Color("#b0c296"), 0.164, 1.24, 0.043, 0.084],
	"water": [3, Color("#81cad5"), 0.124, 0.91, 0.066, 0.077],
	"solid": [4, Color("#a3b1be"), 0.141, 0.90, 0.071, 0.067],
}
const MELEE_SPARKS := {
	"actor": [6, Color("#e8f3d4"), 0.112, 0.66, 0.069, 0.076],
	"hammer": [6, Color("#ffce87"), 0.158, 1.31, 0.107, 0.099],
	"construction": [4, Color("#82decf"), 0.178, 0.90, 0.095, 0.126],
}
const ARMOR_CHIPS := [4, Color("#86dfff"), 0.112, 1.9, 0.045, 0.095]
const HIT_MARK_LIFE := 0.120
const HEAVY_HIT_MARK_LIFE := 0.175
const HIT_MARK_INTERVAL := 0.065
const HURT_LIFE := 0.22
const HURT_REPEAT_GAP := 1.0
const HURT_UNKNOWN_ALPHA := 0.12
const HURT_LIGHT_ALPHA := 0.13
const HURT_HEAVY_ALPHA := 0.27
const HURT_BAND := 0.075
const HURT_SECTORS := 8
const HURT_ARC_LIMIT := 2
const FIRE_HURT_RADIUS := 0.75
const HEAVY_POSE_HOLD := 0.045
const FIRE_KICK_LIFE := 0.14
const SHAKE_CARRY_DECAY := 18.0

var shake_scale := 1.0
var reduced_flashing := false

var _numbers_root: Control
var _life_vignette: LifeVignette
var _melee_trail: MeleeTrail
var _number_font := FontVariation.new()
var _number_pool: Array[Label] = []
var _numbers: Array[Dictionary] = []
var _next_number_order := 0
var _tints: Array[Dictionary] = []
var _tint_pool: Array[ShaderMaterial] = []
var _sparks: Array[Dictionary] = []
var _spark_pool: Array[Node3D] = []
var _surface_frame := -1
var _surface_emissions := 0
var _surface_bins := {}
var _paints: Array[Dictionary] = []
var _paint_pool: Array[Paint] = []
var _paint_frame := -1
var _paint_writes := 0
var _observed_paint_writes := 0

var _shake_active := false
var _shake_fresh := false
var _shake_age := 0.0
var _shake_carry_age := 0.0
var _shake_peak := 0.0
var _shake_amplitude := 0.0
var _shake_frequency := 0.0
var _shake_lambda := 0.0
var _shake_dir := Vector2(0, -1)
var _shake_carry := Vector2.ZERO
var _shake_offset := Vector2.ZERO
var _hit_mark_time := 0.0
var _hit_mark_duration := HIT_MARK_LIFE
var _hit_mark_heavy := false
var _hurt_time := 0.0
var _hurt_strength := 0.0
var _hurt_heavy := false
var _hurt_neutral := true
var _hurt_calls := 0
var _hurt_lock := 0.0
var _hurt_directions: Array[int] = []
var _fire_kick_time := 0.0
var _fire_kick_peak := 0.0


static func raw_peak(dealt: float) -> float:
	return clampf(3.2 * sqrt(maxf(dealt, 0.0) / 10.0), 2.0, 10.0)


static func tier(dealt: float) -> Vector2:
	if dealt > 45.0:
		return Vector2(6.0, 14.0)
	if dealt > 12.0:
		return Vector2(7.5, 13.0)
	return Vector2(9.0, 16.0)


static func amplitude(peak: float, frequency: float, decay: float) -> float:
	var omega := TAU * frequency
	var at := atan(omega / decay) / omega
	var env := sin(omega * at) * exp(-decay * at)
	if env <= 0.0001:
		return 0.0
	return peak / env


static func sample(dealt: float, t: float) -> float:
	var band := tier(dealt)
	return shaped(amplitude(raw_peak(dealt), band.x, band.y), band.x, band.y, t)


static func shaped(amount: float, frequency: float, decay: float, t: float) -> float:
	return amount * sin(TAU * frequency * t) * exp(-decay * t)


static func meters_per_pixel(distance: float, fov_degrees: float, viewport_height: float) -> float:
	if viewport_height <= 1.0:
		return 0.0
	return (2.0 * distance * tan(deg_to_rad(fov_degrees * 0.5))) / viewport_height


static func group_reports(reports: Array, impact_details := {}) -> Array:
	var order: Array[String] = []
	var grouped := {}
	for report in reports:
		if typeof(report) != TYPE_DICTIONARY:
			continue
		var damage := int(report.get("damage", 0))
		if damage <= 0 or not report.has("target"):
			continue
		var id := str(report.get("target", ""))
		if id == "":
			continue
		if grouped.has(id):
			grouped[id]["damage"] = int(grouped[id]["damage"]) + damage
			if report.has("path"):
				grouped[id]["path"] = report["path"]
		else:
			var copy := {"target": id, "damage": damage}
			if report.has("path"):
				copy["path"] = report["path"]
			grouped[id] = copy
			order.append(id)
		var impact: Dictionary = impact_details.get(str(report.get("shot", "")), {})
		if impact.get("material") == "actor" and impact.get("target") == id:
			grouped[id]["impact"] = impact
	var result: Array = []
	for id in order:
		result.append(grouped[id])
	return result


func screen_offset() -> Vector2:
	if shake_scale <= 0.0:
		return Vector2.ZERO
	var kick := pow(_fire_kick_time / FIRE_KICK_LIFE, 2.0) * _fire_kick_peak * shake_scale
	return (_shake_offset + Vector2(0, -kick)).limit_length(14.0)


func kick_weapon(strength: float) -> void:
	_fire_kick_peak = strength
	_fire_kick_time = FIRE_KICK_LIFE


static func inside_fire_zone(activity: Variant, position: Vector2) -> bool:
	if not activity is Dictionary:
		return false
	for fire in activity.get("fireZones", []):
		if typeof(fire) != TYPE_DICTIONARY:
			continue
		var center := Vector2(float(fire.get("xMilli", 0)) / 1000.0, float(fire.get("yMilli", 0)) / 1000.0)
		if position.distance_to(center) <= FIRE_HURT_RADIUS:
			return true
	return false


static func permitted_hurt_direction(direction: Vector2, activity: Variant, position: Vector2) -> Vector2:
	# Fire and an unconfirmed bearing stay neutral. A supplied vector is only a
	# presentation heading; it does not change who took the damage.
	if inside_fire_zone(activity, position) or not direction.is_finite() or direction.length_squared() <= 0.0001:
		return Vector2.ZERO
	return direction.normalized()


static func hurt_sector(direction: Vector2) -> int:
	var turned := wrapf(direction.angle() + PI / float(HURT_SECTORS), 0.0, TAU)
	return int(turned / (TAU / float(HURT_SECTORS))) % HURT_SECTORS


func hurt(damage: int, direction := Vector2.ZERO) -> void:
	if damage <= 0 or (_hurt_lock > 0.0 and _hurt_time <= 0.0):
		return
	var next := sqrt(clampf(float(damage) / 55.0, 0.0, 1.0))
	var heavy := damage >= HEAVY_DAMAGE
	if _hurt_time > 0.0:
		_hurt_strength = maxf(next, _hurt_strength * _hurt_time / HURT_LIFE)
		_note_hurt_direction(direction, heavy)
		_hurt_calls += 1
		return
	_hurt_strength = next
	_hurt_time = HURT_LIFE
	_hurt_calls = 1
	_hurt_heavy = false
	_hurt_neutral = true
	_hurt_directions.clear()
	_note_hurt_direction(direction, heavy)


func hurt_alpha() -> float:
	return _hurt_strength * _hurt_time / HURT_LIFE * (0.35 if reduced_flashing else 1.0)


func hurt_edge() -> Dictionary:
	var fade := _hurt_time / HURT_LIFE if HURT_LIFE > 0.0 else 0.0
	var flash := 0.35 if reduced_flashing else 1.0
	var neutral := _hurt_neutral or _hurt_directions.is_empty() or _hurt_time <= 0.0
	var alpha := 0.0
	if _hurt_time > 0.0:
		alpha = HURT_UNKNOWN_ALPHA * _hurt_strength * fade * flash if neutral else (HURT_HEAVY_ALPHA if _hurt_heavy else HURT_LIGHT_ALPHA) * fade * flash
	return {
		"neutral": neutral,
		"alpha": alpha,
		"sectors": [] if neutral else _hurt_directions.duplicate(),
		"band": HURT_BAND,
	}


func _note_hurt_direction(direction: Vector2, heavy: bool) -> void:
	if heavy:
		_hurt_heavy = true
	if not direction.is_finite() or direction.length_squared() <= 0.0001:
		return
	var sector := hurt_sector(direction)
	_hurt_neutral = false
	if _hurt_directions.has(sector) or _hurt_directions.size() >= HURT_ARC_LIMIT:
		return
	_hurt_directions.append(sector)


func hit_mark_alpha() -> float:
	return smoothstep(0.0, _hit_mark_duration * 0.72, _hit_mark_time)


static func separate_crit_mark(_report: Dictionary) -> bool:
	return false

static func hit_mark_is_heavy(damage: int, _report: Dictionary) -> bool:
	return damage >= HEAVY_DAMAGE and not separate_crit_mark(_report)

func hit_mark_heavy() -> bool:
	return _hit_mark_time > 0.0 and _hit_mark_heavy


func active_peak() -> float:
	return _shake_peak if _shake_active else 0.0


func _ready() -> void:
	_melee_trail = MeleeTrail.new()
	add_child(_melee_trail)
	_melee_trail.sweep_started.connect(melee_swing.emit)
	var layer := CanvasLayer.new()
	layer.name = "HIT_NUMBERS"
	layer.layer = 0
	add_child(layer)
	_life_vignette = LifeVignette.new()
	layer.add_child(_life_vignette)
	_numbers_root = Control.new()
	_numbers_root.name = "HIT_NUMBER_ROOT"
	_numbers_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_numbers_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer.add_child(_numbers_root)
	_number_font.base_font = ThemeDB.fallback_font
	_number_font.variation_embolden = 0.5
	_number_font.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	for _index in NUMBER_LIMIT:
		var label := Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.label_settings = LabelSettings.new()
		label.label_settings.font = _number_font
		label.label_settings.outline_color = NUMBER_OUTLINE
		label.visible = false
		_numbers_root.add_child(label)
		_number_pool.append(label)
	for _index in SPARK_LIMIT:
		var spark := _make_spark()
		add_child(spark)
		_spark_pool.append(spark)
	for _index in PAINT_LIMIT:
		var paint := Paint.new()
		add_child(paint)
		_paint_pool.append(paint)


func present(reports: Array, view: Node3D, first_person: bool, impact_details := {}) -> int:
	var hits := group_reports(reports, impact_details)
	if hits.is_empty():
		return 0
	var strongest: Dictionary = hits[0]
	var strongest_chest := Vector3.ZERO
	for hit in hits:
		var placed := _body_points(view, str(hit["target"]), hit.get("path", []))
		_present_hit_effects(hit, view, placed, NumberSource.LOCAL)
		if int(hit.get("damage", 0)) > int(strongest.get("damage", 0)):
			strongest = hit
		if hit == strongest:
			strongest_chest = placed["chest"]
	var dealt := int(strongest.get("damage", 0))
	# This report is a result of local prediction. The marker expresses amount
	# only, and does not confirm a kill, a critical roll, or an accepted hit.
	_show_local_hit_mark(hit_mark_is_heavy(dealt, strongest))
	push_shake(dealt, _kick_direction(view, strongest.get("path", []), strongest_chest), first_person)
	_flush_paints(view)
	return dealt


func present_world_hit(target: String, damage: int, view: Node3D) -> void:
	if target.is_empty() or damage <= 0:
		return
	# A snapshot can show HP falling without identifying the attacker.
	var placed := _body_points(view, target, [])
	if not _live_anchor(placed["node"]):
		return
	var camera := get_viewport().get_camera_3d()
	if not _effect_position_visible(view, target, placed["head"], placed["chest"], camera):
		return
	_present_hit_effects({"target": target, "damage": damage}, view, placed, NumberSource.OBSERVED)
	_flush_paints(view)

func present_world_hits(damage_by_target: Dictionary, view: Node3D) -> void:
	if damage_by_target.is_empty():
		return
	if damage_by_target.size() == 1:
		var target = damage_by_target.keys()[0]
		present_world_hit(str(target), int(damage_by_target[target]), view)
		return
	# Resolve the authorized and unoccluded targets once before touching any
	# pooled nodes. Near-first applies to this snapshot, with stable ties.
	var camera := get_viewport().get_camera_3d()
	var aim_camera := _camera_on(view)
	var eye := aim_camera.global_position if aim_camera != null else Vector3.ZERO
	var candidates: Array[Dictionary] = []
	for id in damage_by_target:
		var damage := int(damage_by_target[id])
		if str(id).is_empty() or damage <= 0:
			continue
		var placed := _body_points(view, str(id), [])
		if not _live_anchor(placed["node"]) or not _effect_position_visible(view, str(id), placed["head"], placed["chest"], camera):
			continue
		candidates.append({
			"target": str(id), "damage": damage, "placed": placed,
			"distance": eye.distance_squared_to(placed["chest"]) if aim_camera != null else 0.0,
		})
	candidates.sort_custom(_candidate_first)
	for rank in mini(candidates.size(), maxi(SPARK_LIMIT, TINT_LIMIT)):
		var item := candidates[rank]
		_present_hit_effects(item, view, item["placed"], NumberSource.OBSERVED, item["distance"], rank)

func _candidate_first(left: Dictionary, right: Dictionary) -> bool:
	if left["distance"] != right["distance"]:
		return float(left["distance"]) < float(right["distance"])
	return str(left["target"]) < str(right["target"])

func _effect_position_visible(view: Node3D, target: String, head: Vector3, chest: Vector3, camera: Camera3D) -> bool:
	return camera == null or not view.has_method("combat_target_clear") or view.combat_target_clear(target, head, chest, camera.global_position)

func _present_hit_effects(hit: Dictionary, view: Node3D, placed: Dictionary, source: NumberSource, distance := -1.0, rank := -1) -> void:
	if hit.has("impact") and not _live_anchor(placed["node"]):
		return
	if distance < 0.0:
		var camera := _camera_on(view)
		distance = camera.global_position.distance_squared_to(placed["chest"]) if camera != null else 0.0
	var effect := {
		"source": source, "distance": distance, "age": 0.0, "anchor": placed["node"],
		"track_target": placed["node"] != null, "target": str(hit["target"]),
	}
	if rank < NUMBER_LIMIT:
		_spawn_number(hit, view, source, false, placed, distance, rank >= 0)
	_spawn_tint(effect, int(hit["damage"]), placed["mesh_parts"])
	_spawn_spark(hit, view, placed, effect)

func present_surface_contacts(impact_details: Dictionary, view: Node3D) -> void:
	if impact_details.is_empty() or not is_instance_valid(view):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var frame := Engine.get_process_frames()
	if _surface_frame != frame:
		_surface_frame = frame
		_surface_emissions = 0
		_surface_bins.clear()
	if _surface_emissions >= SURFACE_SPARK_LIMIT:
		return
	var eye := camera.global_position
	var candidates: Array[Dictionary] = []
	for id in impact_details:
		var contact: Dictionary = impact_details[id]
		if not SURFACE_SPARKS.has(contact.get("material", "")):
			continue
		var point: Vector3 = contact["point"]
		var distance := eye.distance_squared_to(point)
		if distance > SURFACE_SPARK_RANGE * SURFACE_SPARK_RANGE:
			continue
		candidates.append({"target": str(id), "contact": contact, "distance": distance})
	candidates.sort_custom(_candidate_first)
	for row in candidates:
		if _surface_emissions >= SURFACE_SPARK_LIMIT:
			break
		var hit: Dictionary = row["contact"]
		var point: Vector3 = hit["point"]
		var normal: Vector3 = hit["normal"]
		var material: String = hit["material"]
		var bin := Vector3i((point * 4.0).floor())
		if _surface_bins.has([material, bin, normal]):
			continue
		var exposed := point + normal * SURFACE_CONTACT_OFFSET
		if camera.is_position_behind(exposed) or not _effect_position_visible(view, "", exposed, exposed, camera):
			continue
		var effect := {
			"source": -1, "distance": row["distance"], "age": 0.0, "anchor": null,
			"track_target": false, "target": row["target"], "material": material,
		}
		if _show_surface_spark(view, exposed, normal, effect):
			_surface_bins[[material, bin, normal]] = true
			_surface_emissions += 1

func track_melee(weapon_id: String, motion: Tween, sample_points: Callable) -> void:
	if weapon_id not in ["knife", "activity_engineer_hammer"]:
		return
	_melee_trail.begin(weapon_id, motion, sample_points)

func cancel_melee_trail() -> void:
	if _melee_trail != null:
		_melee_trail.cancel()

func present_melee_contact(weapon_id: String, view: Node3D, detail: Dictionary, anchor: Node3D = null) -> bool:
	if weapon_id not in ["knife", "activity_engineer_hammer"]:
		return false
	var material: String = detail.get("material", "")
	if material == "actor" and not _live_anchor(anchor):
		return false
	if material != "actor" and not SURFACE_SPARKS.has(material):
		return false
	var style := "hammer" if weapon_id == "activity_engineer_hammer" else material
	return _present_melee_at(view, detail.get("point", Vector3.ZERO), detail.get("normal", Vector3.ZERO), style, material, anchor)

func present_construction_ready(view: Node3D, point: Vector3, body: Node3D) -> bool:
	if not _live_anchor(body):
		return false
	return _present_melee_at(view, point, Vector3.UP, "construction", "construction", body)

func _present_melee_at(view: Node3D, point: Vector3, normal: Vector3, style: String, material: String, anchor: Node3D) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(view) or not normal.is_finite() or normal.length_squared() <= 0.01 or not point.is_finite():
		return false
	var outward := normal.normalized()
	var exposed := point + outward * SURFACE_CONTACT_OFFSET
	if camera.is_position_behind(exposed) or not _effect_position_visible(view, "", exposed, exposed, camera):
		return false
	var target := str(anchor.get_instance_id()) if is_instance_valid(anchor) else ""
	var effect := {
		"source": NumberSource.LOCAL if material == "actor" else -1,
		"distance": camera.global_position.distance_squared_to(exposed), "age": 0.0, "anchor": anchor,
		"track_target": anchor != null, "target": "melee:" + target, "material": material,
	}
	var profile: Array = MELEE_SPARKS[style] if MELEE_SPARKS.has(style) else SURFACE_SPARKS[style]
	return _show_surface_spark(view, exposed, outward, effect, profile)

func _show_surface_spark(view: Node3D, exposed: Vector3, normal: Vector3, effect: Dictionary, profile: Array = []) -> bool:
	var root := _take_spark(view, effect)
	if root == null:
		return false
	var material: String = effect["material"]
	if profile.is_empty():
		profile = SURFACE_SPARKS[material]
	var chip_count: int = profile[0]
	var tint: Color = profile[1]
	tint.a = 0.56 if reduced_flashing else 0.92
	var length: float = profile[4]
	var radius: float = profile[5]
	root.global_position = exposed
	root.basis = Basis.looking_at(normal, Vector3.FORWARD if absf(normal.y) > 0.95 else Vector3.UP)
	root.scale = Vector3.ONE
	root.set_meta("surface_layout", true)
	var streak := 0
	for child in root.get_children():
		var mesh := child as MeshInstance3D
		mesh.visible = mesh.has_meta("streak_axis") and streak < chip_count
		if not mesh.visible:
			continue
		var angle := TAU * float(streak) / float(chip_count)
		var axis := Vector3(sin(angle), cos(angle), 0.0)
		mesh.position = axis * radius - Vector3(0.0, 0.0, length * 0.5)
		mesh.rotation = axis * (0.23 if material == "metal" else 0.82)
		mesh.scale = Vector3(profile[3], profile[3], length * (0.73 if streak % 2 == 0 else 1.0))
		mesh.set_meta("surface_axis", axis)
		var finish := mesh.material_override as StandardMaterial3D
		finish.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		finish.albedo_color = tint
		streak += 1
	root.show()
	effect.merge({"node": root, "fresh": true, "length": length, "life": profile[2], "surface_color": tint})
	_sparks.append(effect)
	return true

func _show_local_hit_mark(heavy: bool) -> void:
	if _numbers_root != null and not _numbers_root.visible:
		return
	if _hit_mark_time > 0.0:
		if _hit_mark_heavy and not heavy:
			return
		if _hit_mark_heavy == heavy and _hit_mark_duration - _hit_mark_time < HIT_MARK_INTERVAL:
			return
	_hit_mark_heavy = heavy
	_hit_mark_duration = HEAVY_HIT_MARK_LIFE if heavy else HIT_MARK_LIFE
	_hit_mark_time = _hit_mark_duration

func set_numbers_visible(enabled: bool) -> void:
	if _numbers_root == null or _numbers_root.visible == enabled:
		return
	_numbers_root.visible = enabled
	if not enabled:
		cancel_melee_trail()
		_clear_numbers()
		_hit_mark_time = 0.0
		cancel_life_transition()

func present_life_transition(downed: bool) -> void:
	# The world owner emits an event once from an accepted life-state edge.
	if downed:
		cancel_melee_trail()
		_clear_numbers()
		_clear_screen_impulses()
	if _life_vignette != null and _numbers_root.visible:
		_life_vignette.play(downed)

func cancel_life_transition() -> void:
	if _life_vignette != null:
		_life_vignette.hide()

func clear_combat_feedback() -> void:
	cancel_melee_trail()
	_clear_numbers()
	cancel_life_transition()
	for tint in _tints:
		_clear_tint(tint)
	_tints.clear()
	for spark in _sparks:
		_release_spark(spark["node"])
	_sparks.clear()
	_surface_bins.clear()
	for effect in _paints:
		_release_paint(effect)
	_paints.clear()
	_clear_screen_impulses()

func forget_target(actor: Node3D) -> void:
	for index in range(_numbers.size() - 1, -1, -1):
		var number := _numbers[index]
		if number["track_target"] and number["node"] == actor:
			_recycle_number(index)
	for index in range(_tints.size() - 1, -1, -1):
		if _tints[index]["anchor"] == actor:
			_clear_tint(_tints[index])
			_tints.remove_at(index)
	for index in range(_sparks.size() - 1, -1, -1):
		if _sparks[index]["anchor"] == actor:
			_release_spark(_sparks[index]["node"])
			_sparks.remove_at(index)
	for index in range(_paints.size() - 1, -1, -1):
		if _paints[index]["anchor"] == actor:
			_release_paint(_paints[index])
			_paints.remove_at(index)

func _clear_screen_impulses() -> void:
	_shake_active = false
	_shake_fresh = false
	_shake_offset = Vector2.ZERO
	_shake_carry = Vector2.ZERO
	_shake_peak = 0.0
	_hit_mark_time = 0.0
	_hit_mark_heavy = false
	_hurt_time = 0.0
	_hurt_strength = 0.0
	_hurt_heavy = false
	_hurt_neutral = true
	_hurt_calls = 0
	_hurt_lock = 0.0
	_hurt_directions.clear()
	_fire_kick_time = 0.0

func _clear_numbers() -> void:
	for number in _numbers:
		_release_number(number)
	_numbers.clear()


func push_shake(dealt: float, screen_dir: Vector2, first_person: bool) -> void:
	if shake_scale <= 0.0 or dealt <= 0.0:
		return
	var peak := raw_peak(dealt) * shake_scale
	if first_person:
		peak *= 0.78
	if _shake_active and peak <= _shake_peak and _shake_offset.length() > peak * 0.40:
		return
	var band := tier(dealt)
	_shake_carry = _shake_offset
	_shake_carry_age = 0.0
	_shake_age = 0.0
	_shake_fresh = true
	_shake_active = true
	_shake_peak = peak
	_shake_frequency = band.x
	_shake_lambda = band.y
	_shake_amplitude = amplitude(peak, band.x, band.y)
	_shake_dir = screen_dir.normalized() if screen_dir.length_squared() > 0.0001 else Vector2(0, -1)
	_shake_offset = _shake_carry


func advance(delta: float, project_numbers := true) -> void:
	if _melee_trail != null:
		_melee_trail.advance(delta, reduced_flashing)
	if _life_vignette != null:
		_life_vignette.advance(delta)
		if reduced_flashing and _life_vignette.visible:
			var vignette := _life_vignette.material as ShaderMaterial
			vignette.set_shader_parameter("opacity", float(vignette.get_shader_parameter("opacity")) * 0.45)
	_fire_kick_time = maxf(0.0, _fire_kick_time - delta)
	_hit_mark_time = maxf(0.0, _hit_mark_time - delta)
	var hurt_was_visible := _hurt_time > 0.0
	_hurt_time = maxf(0.0, _hurt_time - delta)
	if hurt_was_visible and _hurt_time <= 0.0:
		if _hurt_calls > 1:
			_hurt_lock = HURT_REPEAT_GAP - HURT_LIFE
		_hurt_calls = 0
		_hurt_directions.clear()
		_hurt_neutral = true
	elif _hurt_lock > 0.0:
		_hurt_lock = maxf(0.0, _hurt_lock - delta)
	var shake_delta := 0.0 if _shake_fresh else delta
	_shake_fresh = false
	if _shake_active:
		_shake_age += shake_delta
		_shake_carry_age += shake_delta
		var kick := _shake_dir * shaped(_shake_amplitude, _shake_frequency, _shake_lambda, _shake_age)
		var carried := _shake_carry * exp(-SHAKE_CARRY_DECAY * _shake_carry_age)
		_shake_offset = kick + carried
		if _shake_age > 0.45 and _shake_offset.length() < 0.05:
			_shake_active = false
			_shake_offset = Vector2.ZERO
			_shake_carry = Vector2.ZERO
			_shake_peak = 0.0
	if project_numbers:
		advance_projected_numbers(delta)
	_advance_tints(delta)
	_advance_sparks(delta)
	_advance_paints()

func _advance_paints() -> void:
	for index in range(_paints.size() - 1, -1, -1):
		var effect := _paints[index]
		var paint := effect["node"] as Paint
		if _effect_anchor_left(effect) or (not paint.visible and not effect.has("point")):
			_release_paint(effect)
			_paints.remove_at(index)
		elif paint.visible:
			effect["age"] = paint.age
	_flush_paints(get_parent())


func advance_projected_numbers(delta: float) -> void:
	if _numbers_root == null or _numbers.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	var rect := get_viewport().get_visible_rect()
	var pixel_scale := clampf(rect.size.y / 1080.0, 0.74, 1.5)
	_numbers_root.position = rect.position
	_numbers_root.size = rect.size
	var occupied := _number_blockers(rect, pixel_scale)
	var static_blockers := occupied.size()
	var viewport_bounds := Rect2(Vector2.ZERO, rect.size)
	var content_bounds := viewport_bounds.grow(-8.0 * pixel_scale)
	var visible_count := 0
	# Give recent local shots first claim to crowded areas above targets.
	var ordered := _numbers.duplicate()
	ordered.sort_custom(_number_first)
	var alive: Array[Dictionary] = []
	for number in ordered:
		var step := 0.0 if bool(number.get("fresh", false)) else delta
		number["fresh"] = false
		number["age"] = float(number["age"]) + step
		number["pop_age"] = float(number["pop_age"]) + step
		var age: float = number["age"]
		var observed: bool = number["source"] == NumberSource.OBSERVED
		var lifetime := OBSERVED_NUMBER_LIFE if observed else NUMBER_LIFE
		if age >= lifetime or _number_target_left(number):
			_release_number(number)
			continue
		var label := number["label"] as Label
		if camera == null or camera.is_position_behind(number["head"]):
			_release_number(number)
			continue
		var screen := camera.unproject_position(number["head"]) - rect.position
		if not viewport_bounds.has_point(screen) or not _effect_position_visible(get_parent(), number["target"], number["head"], number["chest"], camera):
			_release_number(number)
			continue
		alive.append(number)
		if visible_count >= VISIBLE_NUMBER_LIMIT:
			label.hide()
			continue
		var rise := NUMBER_RISE * (1.0 - pow(1.0 - age / lifetime, 3.0))
		var anchor := screen - Vector2(0.0, (26.0 + rise) * pixel_scale)
		var rebound := 1.0 - clampf(float(number["pop_age"]) / POP_TIME, 0.0, 1.0)
		var pop := (1.0 + 0.22 * rebound * rebound) if not observed else 1.0
		_style_number(label, int(number["damage"]), observed, pixel_scale)
		var runway := (NUMBER_RISE - rise) * pixel_scale
		var number_bounds := _place_number(number, anchor, label.size * pop, pixel_scale, runway, occupied, static_blockers, content_bounds)
		if number_bounds.size == Vector2.ZERO:
			label.hide()
			continue
		label.pivot_offset = label.size * 0.5
		label.scale = Vector2.ONE * pop
		label.position = (number_bounds.get_center() - label.pivot_offset).round()
		label.modulate = Color(1, 1, 1, smoothstep(0.0, NUMBER_FADE, lifetime - age))
		label.visible = true
		occupied.append(number_bounds.grow(4.0 * pixel_scale))
		visible_count += 1
	_numbers = alive

func _number_target_left(number: Dictionary) -> bool:
	return number["track_target"] and not _live_anchor(number["node"])

func _live_anchor(node) -> bool:
	return is_instance_valid(node) and not node.is_queued_for_deletion() and node.is_visible_in_tree()

func _effect_anchor_left(effect: Dictionary) -> bool:
	return effect["track_target"] and not _live_anchor(effect["anchor"])

func _effect_first(left: Dictionary, right: Dictionary) -> bool:
	if left["source"] != right["source"]:
		return int(left["source"]) > int(right["source"])
	if left["distance"] != right["distance"]:
		return float(left["distance"]) < float(right["distance"])
	if left["age"] != right["age"]:
		return float(left["age"]) < float(right["age"])
	return str(left["target"]) < str(right["target"])

func _replaceable_effect(active: Array[Dictionary], incoming: Dictionary) -> int:
	var weakest := 0
	for index in range(1, active.size()):
		if _effect_first(active[weakest], active[index]):
			weakest = index
	return -1 if _effect_first(active[weakest], incoming) else weakest

func _number_priority(number: Dictionary) -> int:
	if number["source"] == NumberSource.OBSERVED:
		return 0
	return 2 if int(number["damage"]) >= HEAVY_DAMAGE else 1

func _number_first(left: Dictionary, right: Dictionary) -> bool:
	var left_priority := _number_priority(left)
	var right_priority := _number_priority(right)
	if left_priority != right_priority:
		return left_priority > right_priority
	if left["distance"] != right["distance"]:
		return float(left["distance"]) < float(right["distance"])
	return int(left["order"]) > int(right["order"])

func _number_blockers(rect: Rect2, pixel_scale: float) -> Array[Rect2]:
	var parent := get_parent()
	var crosshair := rect.size * 0.5
	if parent.has_method("reticle_position"):
		crosshair = parent.reticle_position(crosshair)
	var aperture := Vector2.ONE * 26.0 * pixel_scale
	var occupied: Array[Rect2] = [Rect2(crosshair - aperture, aperture * 2.0)]
	if parent.has_method("health_bar_layout"):
		for bar: Dictionary in parent.health_bar_layout():
			var bar_rect: Rect2 = bar.rect
			occupied.append(bar_rect.grow(4.0 * pixel_scale))
		return occupied
	var camera := _camera_on(parent)
	if camera == null or not parent.has_method("health_bars"):
		return occupied
	for bar in parent.health_bars():
		var world: Vector3 = bar.get("world", Vector3.ZERO)
		if not HealthBars.bar_is_visible(float(bar.get("hp", 0)), float(bar.get("maxHp", 0))) or camera.is_position_behind(world):
			continue
		var screen := camera.unproject_position(world) - rect.position
		var box := HealthBars.bar_screen_rect(screen)
		if Rect2(Vector2.ZERO, rect.size).intersects(box):
			occupied.append(box.grow(4.0 * pixel_scale))
	return occupied

func _place_number(number: Dictionary, anchor: Vector2, size: Vector2, pixel_scale: float, runway: float, occupied: Array[Rect2], static_blockers: int, bounds: Rect2) -> Rect2:
	var locked_lane: int = number["lane"]
	var lanes := [locked_lane] if locked_lane >= 0 else range(NUMBER_LANES.size())
	var side: float = number["side"]
	for lane in lanes:
		var offset := float(NUMBER_LANES[lane]) * side * 43.0 * pixel_scale
		var candidate := Rect2(anchor + Vector2(offset, 0.0) - size * 0.5, size)
		var lift: float = number["lift"] * pixel_scale
		if locked_lane < 0:
			# Leave room for the full upward path, including health bars the
			# number would otherwise pass through halfway into a hit.
			var path_box := candidate.grow_side(SIDE_TOP, runway)
			for index in static_blockers:
				var blocker := occupied[index]
				if path_box.intersects(blocker):
					lift = maxf(lift, candidate.end.y - blocker.position.y + 4.0 * pixel_scale)
		if lift > NUMBER_MAX_LIFT * pixel_scale:
			continue
		candidate.position.y -= lift
		if not bounds.encloses(candidate):
			continue
		var open := true
		for box in occupied:
			if candidate.intersects(box):
				open = false
				break
		if open:
			number["lane"] = lane
			number["lift"] = lift / pixel_scale
			return candidate
	return Rect2()

func _style_number(label: Label, damage: int, observed: bool, pixel_scale: float) -> void:
	var strength := clampf((sqrt(float(damage)) - 1.0) / 11.0, 0.0, 1.0)
	var large := damage >= HEAVY_DAMAGE
	var base_size := 20.0 + (9.0 if large else 5.0) * strength + (4.0 if large else 0.0)
	var font_size := maxi(14, roundi((18.0 if observed else base_size) * pixel_scale))
	var text := "−%d" % damage if observed else str(damage)
	var tint := OBSERVED_NUMBER_COLOR if observed else (HEAVY_NUMBER_COLOR if large else NUMBER_COLOR)
	var outline := maxi(2, roundi(2.0 * pixel_scale))
	var settings := label.label_settings
	if label.text == text and settings.font_size == font_size and settings.font_color == tint and settings.outline_size == outline:
		return
	label.text = text
	settings.font_size = font_size
	settings.font_color = tint
	settings.outline_size = outline
	label.reset_size()


func _advance_tints(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for tint in _tints:
		var step := 0.0 if bool(tint.get("fresh", false)) else delta
		tint["fresh"] = false
		tint["age"] = float(tint["age"]) + step
		var age: float = tint["age"]
		if _effect_anchor_left(tint) or age >= maxf(TINT_LIFE, float(tint["hold_until"])):
			_clear_tint(tint)
			continue
		var fade := 1.0 - clampf(age / TINT_LIFE, 0.0, 1.0)
		var material: ShaderMaterial = tint["material"]
		material.set_shader_parameter("tint", CREAM.lerp(RED_TINT, clampf(age / TINT_CREAM, 0.0, 1.0)))
		material.set_shader_parameter("strength", TINT_STRENGTH * fade * fade)
		if age >= float(tint["hold_until"]):
			_resume_pose(tint)
		alive.append(tint)
	_tints = alive


func _advance_sparks(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for spark in _sparks:
		var step := 0.0 if bool(spark.get("fresh", false)) else delta
		spark["fresh"] = false
		spark["age"] = float(spark["age"]) + step
		var age := float(spark["age"])
		var life := float(spark.get("life", SPARK_LIFE))
		var root := spark["node"] as Node3D
		if age >= life or _effect_anchor_left(spark):
			_release_spark(root)
			continue
		var alpha := clampf(1.0 - age / life, 0.0, 1.0)
		var travel: float = step * float(spark["length"])
		var surface := spark.has("surface_color")
		for child in root.get_children():
			var mesh := child as MeshInstance3D
			if not mesh.visible:
				continue
			var material := mesh.material_override as StandardMaterial3D
			var base: Color = spark["surface_color"] if surface else mesh.get_meta("spark_color")
			base.a *= alpha
			material.albedo_color = base
			if mesh.has_meta("streak_axis"):
				var axis: Vector3 = mesh.get_meta("surface_axis" if surface else "streak_axis")
				mesh.position += (axis * 2.7 - Vector3(0.0, 0.0, 0.8)) * travel
			else:
				mesh.scale = Vector3.ONE * lerpf(1.0, 0.35, age / life)
		alive.append(spark)
	_sparks = alive


func _spawn_number(hit: Dictionary, view: Node3D, source := NumberSource.OBSERVED, hold_last_position := true, placed := {}, distance := -1.0, stable_distance_ties := false) -> void:
	var id := str(hit.get("target", ""))
	var damage := int(hit.get("damage", 0))
	if id.is_empty() or damage <= 0 or _numbers_root == null or not _numbers_root.visible:
		return
	if placed.is_empty():
		placed = _body_points(view, id, hit.get("path", []))
	if distance < 0.0:
		var camera := _camera_on(view)
		distance = camera.global_position.distance_squared_to(placed["chest"]) if camera != null else 0.0
	var newest := -1
	var oldest := -1
	var count := 0
	for index in _numbers.size():
		var number := _numbers[index]
		if number["target"] != id or number["source"] != source:
			continue
		if newest < 0 or int(number["order"]) > int(_numbers[newest]["order"]):
			newest = index
		if oldest < 0 or int(number["order"]) < int(_numbers[oldest]["order"]):
			oldest = index
		count += 1
	if newest >= 0 and float(_numbers[newest]["age"]) < MERGE_WINDOW:
		var number := _numbers[newest]
		number["damage"] = int(number["damage"]) + damage
		number["pop_age"] = 0.0
		if hold_last_position:
			number["track_target"] = false
		return
	if count >= (2 if source == NumberSource.LOCAL else 1):
		_recycle_number(oldest)
	elif _number_pool.is_empty():
		var weakest := 0
		for index in _numbers.size():
			if _number_first(_numbers[weakest], _numbers[index]):
				weakest = index
		var candidate := {"source": source, "damage": damage, "distance": distance, "order": _next_number_order + 1}
		var victim := _numbers[weakest]
		var stable_tie: bool = stable_distance_ties and victim["source"] == source and victim["distance"] == distance and str(victim["target"]) < id
		if stable_tie or _number_first(victim, candidate):
			return
		_recycle_number(weakest)
	if _number_pool.is_empty():
		return
	var label := _number_pool.pop_back() as Label
	label.visible = false
	_next_number_order += 1
	_numbers.append({
		"target": id,
		"source": source,
		"damage": damage,
		"distance": distance,
		"age": 0.0,
		"pop_age": 0.0,
		"fresh": true,
		"order": _next_number_order,
		"lane": -1,
		"lift": 0.0,
		"side": 1.0 if hash(id) % 2 == 0 else -1.0,
		"label": label,
		"node": placed["node"],
		"head": placed["head"],
		"chest": placed["chest"],
		# The terminal monster snapshot retains its last visible anchor briefly.
		"track_target": not hold_last_position and placed["node"] != null,
	})

func _recycle_number(index: int) -> void:
	_release_number(_numbers[index])
	_numbers.remove_at(index)


func _spawn_tint(effect: Dictionary, damage: int, mesh_parts: Array) -> void:
	var node := effect["anchor"] as Node3D
	if not _live_anchor(node):
		return
	for tint in _tints:
		if tint["anchor"] == node:
			tint["source"] = maxi(int(tint["source"]), int(effect["source"]))
			if float(tint["age"]) >= TINT_RETRIGGER:
				var hold_remaining := maxf(0.0, float(tint["hold_until"]) - float(tint["age"]))
				tint["age"] = 0.0
				tint["hold_until"] = hold_remaining
				tint["fresh"] = true
				(tint["material"] as ShaderMaterial).set_shader_parameter("strength", TINT_STRENGTH)
			_hold_pose(node, tint, damage)
			return
	if _tints.size() >= TINT_LIMIT:
		var replace := _replaceable_effect(_tints, effect)
		if replace < 0:
			return
		_clear_tint(_tints[replace])
		_tints.remove_at(replace)
	var material := ShaderMaterial.new() if _tint_pool.is_empty() else _tint_pool.pop_back() as ShaderMaterial
	material.shader = HitRim
	material.set_shader_parameter("tint", CREAM)
	material.set_shader_parameter("strength", TINT_STRENGTH)
	var overlays: Dictionary = {}
	for mesh in mesh_parts:
		var instance := mesh as MeshInstance3D
		overlays[instance] = instance.material_overlay
		instance.material_overlay = material
	var tint := effect.duplicate()
	tint.merge({"material": material, "overlays": overlays, "fresh": true, "hold_until": 0.0})
	_hold_pose(node, tint, damage)
	_tints.append(tint)


func _hold_pose(node: Node3D, tint: Dictionary, damage: int) -> void:
	if damage < 50:
		return
	tint["hold_until"] = float(tint["age"]) + HEAVY_POSE_HOLD
	if tint.has("animator"):
		return
	var animator := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animator != null:
		tint["animator"] = animator
		tint["original_speed"] = animator.speed_scale
		animator.speed_scale = 0.0


func _resume_pose(tint: Dictionary) -> void:
	if not tint.has("animator"):
		return
	var animator = tint["animator"]
	if is_instance_valid(animator) and animator.speed_scale == 0.0:
		animator.speed_scale = tint["original_speed"]
	tint.erase("animator")


func _spawn_spark(hit: Dictionary, view: Node3D, placed: Dictionary, effect: Dictionary) -> void:
	if view == null:
		return
	var id := str(hit.get("target", ""))
	for spark in _sparks:
		if spark["target"] == id and bool(spark["fresh"]):
			spark["source"] = maxi(int(spark["source"]), int(effect["source"]))
			for paint in _paints:
				if paint["target"] == id:
					paint["source"] = maxi(int(paint["source"]), int(effect["source"]))
			return
	var length := clampf(0.17 + 0.05 * sqrt(float(hit.get("damage", 1))), 0.29, 0.74)
	var travel := _world_direction(hit.get("path", []))
	var surface_depth: float = placed.get("contact_depth", 0.0)
	var contact_point := (placed["chest"] as Vector3) - travel * surface_depth
	if hit.has("impact"):
		var impact: Dictionary = hit["impact"]
		travel = impact["normal"]
		contact_point = (impact["point"] as Vector3) + travel * SURFACE_CONTACT_OFFSET
		var camera := get_viewport().get_camera_3d()
		if not _effect_position_visible(view, id, contact_point, contact_point, camera):
			return
		if int(impact.get("armor_absorbed", 0)) > 0:
			effect["material"] = "armor"
			if _show_surface_spark(view, contact_point, travel, effect, ARMOR_CHIPS) and view.has_method("obstacle_top"):
				_queue_paint(placed, int(hit["damage"]), effect)
			return
	var root := _take_spark(view, effect)
	if root == null:
		return
	root.global_position = contact_point
	var up := Vector3.UP if absf(travel.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	root.basis = Basis.looking_at(travel, up)
	root.scale = Vector3.ONE
	root.visible = true
	if view.has_method("obstacle_top"):
		_queue_paint(placed, int(hit["damage"]), effect)
	var restore_layout := bool(root.get_meta("surface_layout", false))
	for child in root.get_children():
		var mesh := child as MeshInstance3D
		if restore_layout:
			mesh.show()
		var base: Color = mesh.get_meta("spark_color")
		base.a = 1.0
		var finish := mesh.material_override as StandardMaterial3D
		if restore_layout:
			finish.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		finish.albedo_color = base
		if not mesh.has_meta("streak_axis"):
			mesh.position = Vector3.ZERO
			mesh.scale = Vector3.ONE
			continue
		var axis: Vector3 = mesh.get_meta("streak_axis")
		if restore_layout:
			mesh.rotation = axis * 0.45
		mesh.position = axis * 0.05 - Vector3(0.0, 0.0, length * 0.45)
		mesh.scale = Vector3(1.0, 1.0, length)
	if restore_layout:
		root.remove_meta("surface_layout")
	var spark := effect.duplicate()
	spark.merge({"node": root, "fresh": true, "length": length})
	_sparks.append(spark)

func _take_spark(view: Node3D, effect: Dictionary) -> Node3D:
	if _spark_pool.is_empty():
		var replace := _replaceable_effect(_sparks, effect)
		if replace < 0:
			return null
		_release_spark(_sparks[replace]["node"])
		_sparks.remove_at(replace)
	var root := _spark_pool.pop_back() as Node3D
	if root.get_parent() != view:
		root.get_parent().remove_child(root)
		view.add_child(root)
	return root

func _queue_paint(placed: Dictionary, damage: int, effect: Dictionary) -> void:
	if _paint_pool.is_empty():
		var replace := _replaceable_effect(_paints, effect)
		if replace < 0:
			return
		_release_paint(_paints[replace])
		_paints.remove_at(replace)
	var paint := _paint_pool.pop_back() as Paint
	if paint == null:
		return
	# The source effect may already name the spark root. Dictionary.merge leaves
	# existing keys in place, so the paint node has to be written directly.
	var stamp := effect.duplicate()
	stamp["node"] = paint
	stamp["point"] = placed["chest"]
	stamp["head"] = placed["head"]
	stamp["damage"] = damage
	stamp["observed_origin"] = effect["source"] == NumberSource.OBSERVED
	_paints.append(stamp)

func _flush_paints(view: Node3D) -> void:
	if view == null or _paints.is_empty():
		return
	var frame := Engine.get_process_frames()
	if frame != _paint_frame:
		_paint_frame = frame
		_paint_writes = 0
		_observed_paint_writes = 0
	if _paint_writes >= PAINT_STAMPS_PER_FRAME:
		return
	var pending := _paints.filter(func(effect: Dictionary) -> bool: return effect.has("point"))
	pending.sort_custom(_effect_first)
	var camera := get_viewport().get_camera_3d()
	for effect in pending:
		if _paint_writes >= PAINT_STAMPS_PER_FRAME:
			break
		var observed: bool = effect["source"] == NumberSource.OBSERVED
		if observed and _observed_paint_writes >= OBSERVED_STAMPS_PER_FRAME:
			break
		if _effect_anchor_left(effect) or (effect["observed_origin"] and not _effect_position_visible(view, effect["target"], effect["head"], effect["point"], camera)):
			_release_paint(effect)
			_paints.erase(effect)
			continue
		var paint := effect["node"] as Paint
		paint.stamp(effect["point"], effect["damage"], view)
		effect.erase("point")
		effect.erase("head")
		effect.erase("damage")
		_paint_writes += 1
		_observed_paint_writes += 1 if observed else 0

func _release_paint(stamp: Dictionary) -> void:
	var paint := stamp.get("node") as Paint
	if paint == null:
		return
	paint.hide()
	if not _paint_pool.has(paint):
		_paint_pool.append(paint)


func _release_number(number: Dictionary) -> void:
	var label := number["label"] as Label
	label.visible = false
	label.scale = Vector2.ONE
	if not _number_pool.has(label):
		_number_pool.append(label)


func _clear_tint(tint: Dictionary) -> void:
	_resume_pose(tint)
	var material: Material = tint["material"]
	var overlays: Dictionary = tint["overlays"]
	for mesh in overlays:
		if is_instance_valid(mesh) and mesh.material_overlay == material:
			mesh.material_overlay = overlays[mesh]
	_tint_pool.append(material)


func _release_spark(root: Node3D) -> void:
	if root == null:
		return
	root.visible = false
	if not _spark_pool.has(root):
		_spark_pool.append(root)


func _make_spark() -> Node3D:
	var root := Node3D.new()
	root.name = "HitSpark"
	root.visible = false
	var core := MeshInstance3D.new()
	core.name = "SparkCore"
	var chip := BoxMesh.new()
	chip.size = Vector3(0.092, 0.092, 0.11)
	core.mesh = chip
	core.material_override = _spark_material(SPARK_CORE)
	core.set_meta("spark_color", SPARK_CORE)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var box := BoxMesh.new()
	box.size = Vector3(0.035, 0.035, 1.0)
	for index in 8:
		var streak := MeshInstance3D.new()
		streak.name = "SparkStreak"
		streak.mesh = box
		streak.material_override = _spark_material(SPARK_EDGE)
		streak.set_meta("spark_color", SPARK_EDGE)
		var angle := TAU * float(index) / 8.0
		var axis := Vector3(sin(angle), cos(angle), 0.0)
		streak.set_meta("streak_axis", axis)
		streak.rotation = axis * 0.45
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(streak)
	return root


func _spark_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.disable_receive_shadows = true
	material.albedo_color = color
	return material


func _body_points(view: Node3D, id: String, path) -> Dictionary:
	var node: Node3D = null
	if view != null and view.has_method("visual_for_actor"):
		node = view.visual_for_actor(id)
	if node != null:
		var mesh_parts := node.find_children("*", "MeshInstance3D", true, false)
		var measured := _measure(node, mesh_parts)
		return {
			"node": node,
			"head": node.to_global(measured["head_local"]),
			"chest": node.to_global(measured["chest_local"]),
			"contact_depth": clampf(float(measured["contact_depth"]) * absf(node.global_basis.get_scale().x) + 0.045, 0.12, 0.42),
			"mesh_parts": mesh_parts,
		}
	var feet := Vector3.ZERO
	if typeof(path) == TYPE_ARRAY and path.size() >= 4:
		feet = Vector3(float(path[2]), 0.0, float(path[3]))
	return {
		"node": null,
		"head": feet + Vector3(0, 1.02, 0),
		"chest": feet + Vector3(0, 0.66, 0),
		"mesh_parts": [],
	}


func _measure(node: Node3D, mesh_parts: Array) -> Dictionary:
	var found := false
	var merged := AABB()
	var model_space := node.global_transform.affine_inverse()
	for mesh in mesh_parts:
		var instance := mesh as MeshInstance3D
		var box := model_space * (instance.global_transform * instance.get_aabb())
		if not found:
			merged = box
			found = true
		else:
			merged = merged.merge(box)
	if not found or merged.size.y < 0.2:
		return {"head_local": Vector3(0, 1.02, 0), "chest_local": Vector3(0, 0.66, 0), "contact_depth": 0.21}
	var center := merged.get_center()
	return {
		"head_local": Vector3(center.x, merged.end.y, center.z),
		"chest_local": Vector3(center.x, merged.position.y + merged.size.y * 0.55, center.z),
		"contact_depth": maxf(merged.size.x, merged.size.z) * 0.44,
	}


func _world_direction(path) -> Vector3:
	if typeof(path) != TYPE_ARRAY or path.size() < 4:
		return Vector3(0, 0, 1)
	var travel := Vector3(float(path[2]) - float(path[0]), 0.0, float(path[3]) - float(path[1]))
	if travel.length_squared() < 0.0001:
		return Vector3(0, 0, 1)
	return travel.normalized()


func _kick_direction(view: Node3D, path, chest: Vector3) -> Vector2:
	var camera := _camera_on(view)
	if camera == null or typeof(path) != TYPE_ARRAY or path.size() < 4:
		return Vector2(0, -1)
	var start := Vector3(float(path[0]), chest.y, float(path[1]))
	var finish := Vector3(float(path[2]), chest.y, float(path[3]))
	if camera.is_position_behind(start) or camera.is_position_behind(finish):
		return Vector2(0, -1)
	var travel := camera.unproject_position(finish) - camera.unproject_position(start)
	if travel.length() < 4.0:
		return Vector2(0, -1)
	return -travel.normalized()


func _camera_on(view: Node) -> Camera3D:
	if view == null:
		return null
	return view.get_node_or_null("TEMPORARY_CAMERA") as Camera3D
