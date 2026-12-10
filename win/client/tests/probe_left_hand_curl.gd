extends SceneTree
## Probe: finger curl of each hand in every take of a role's model (sum of the bend angles of the
## index/middle/ring chains at the take's start and middle). Prints CURL lines. Diagnostic only.
const CharacterArt = preload("res://presentation/voxel_character_art.gd")
const Catalog = preload("res://presentation/model_catalog.gd")
func _initialize() -> void:
	var role := int(OS.get_environment("PIXELGAME_HOLD_ROLE")) if not OS.get_environment("PIXELGAME_HOLD_ROLE").is_empty() else 4
	var model := CharacterArt.instantiate(role, Catalog.new())
	root.add_child(model)
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for name in ap.get_animation_list():
		var anim := ap.get_animation(name)
		for frac in [0.0, 0.5]:
			ap.play(name); ap.seek(anim.length * frac, true)
			sk.force_update_all_bone_transforms()
			var out := []
			for side in ["Left", "Right"]:
				var total := 0.0
				for f in ["Index", "Middle", "Ring"]:
					var prev := Vector3.ZERO
					var pts := []
					for j in ["", "1", "2", "3"]:
						var b := sk.find_bone("mixamorig_%sHand%s" % [side, f + j] if j != "" else "mixamorig_%sHand" % side)
						if b >= 0: pts.append(sk.get_bone_global_pose(b).origin)
					for i in range(1, pts.size() - 1):
						total += rad_to_deg((pts[i] - pts[i - 1]).angle_to(pts[i + 1] - pts[i]))
				out.append(total)
			print("CURL %-28s t%.1f  left %6.1f  right %6.1f" % [name, frac, out[0], out[1]])
	quit(0)
