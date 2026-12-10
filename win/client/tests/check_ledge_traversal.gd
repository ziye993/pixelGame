extends SceneTree
## Climbs a character onto a 1.6 m ledge and drops it back down, sampling the
## real foot and hip bones. The feet must never float above the ledge, must end
## standing on it, and the drop must land on the ground without a pop.

const CharacterArt = preload("res://presentation/voxel_character_art.gd")
const Catalog = preload("res://presentation/model_catalog.gd")
const LEDGE := 1.6
var _failures := 0

func _initialize() -> void:
	var catalog: ModelCatalog = Catalog.new()
	var model := CharacterArt.instantiate(CharacterArt.RED, catalog)
	get_root().add_child(model)
	var ground := -catalog.model_bounds(model).position.y
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var feet := [skeleton.find_bone("mixamorig_LeftFoot"), skeleton.find_bone("mixamorig_RightFoot")]
	var hips := skeleton.find_bone("mixamorig_Hips")
	var climb := player.get_animation(&"combat/climb")
	_check(climb != null, "In-place climb clip exists.")
	var duration := CharacterArt.climb_up_duration(LEDGE)
	var highest_foot := -INF
	var end_foot := 0.0
	var old_highest := -INF
	for i in 21:
		var t := i / 20.0
		# New: in-place mantle, elevation follows the take's own hip curve.
		model.position.y = ground + CharacterArt.climb_rise(t) * LEDGE
		player.play(&"combat/climb")
		player.seek(t * climb.length, true)
		var foot := _lowest(skeleton, feet)
		highest_foot = maxf(highest_foot, foot)
		end_foot = foot
		# Old: full climb_001 squeezed into 0.55 s on top of a smoothstep elevation.
		model.position.y = ground + smoothstep(0.0, 0.78, t) * LEDGE
		player.play(&"climb_001")
		player.seek(t * player.get_animation(&"climb_001").length, true)
		old_highest = maxf(old_highest, _lowest(skeleton, feet))
	print("climb %.2f s (was 0.55 s for a 3.50 s take, %.1fx); lowest foot peak %.2f m (was %.2f m) over a %.2f m ledge; ends at %.2f m" % [duration, 3.5 / 0.55, highest_foot, old_highest, LEDGE, end_foot])
	_check(highest_foot <= LEDGE + 0.12, "Feet never float above the ledge while mantling.")
	_check(absf(end_foot - LEDGE) <= 0.12, "Mantle ends with the feet on the ledge.")
	_check(duration >= 0.8 and duration <= 1.0, "A wall mantle takes 0.8-1.0 s.")
	var fall := player.get_animation(&"combat/fall")
	_check(fall != null, "Falling pose exists for drops.")
	var drop := CharacterArt.drop_duration(LEDGE)
	var last := 1.0
	var monotonic := true
	for i in 21:
		var remaining := CharacterArt.drop_remaining(i / 20.0, LEDGE)
		monotonic = monotonic and remaining <= last + 0.0001
		last = remaining
	print("drop %.2f s from %.2f m (was a reversed climb in 0.45 s)" % [drop, LEDGE])
	_check(monotonic and last == 0.0, "Drop height falls steadily to the ground.")
	_check(CharacterArt.drop_remaining(0.1, LEDGE) == 1.0, "Drop starts with a step off the edge.")
	if _failures == 0:
		print("LEDGE_TRAVERSAL_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _lowest(skeleton: Skeleton3D, bones: Array) -> float:
	var lowest := INF
	for bone: int in bones:
		lowest = minf(lowest, (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin.y)
	return lowest

func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
