extends SceneTree
## Art-direction reference: every playable role on the game's own mount (TemporaryView), idle pose, with the
## given weapon, from the front, the side and the game's back camera. Capture only.
##   PIXELGAME_CHECK=res://tests/capture_role_lineup.gd godot --path client --script res://tests/run_check.gd -- <outdir>
## Env: PIXELGAME_LINEUP_WEAPON (default rifle). Writes <outdir>/role<i>_<view>.png and prints each model's height.

const View = preload("res://presentation/temporary_view.gd")
const VIEWS := {
	"front": [Vector3(0.0, 1.0, 3.0), Vector3(0, 0.85, 0)],
	"side": [Vector3(3.0, 1.0, 0.0), Vector3(0, 0.85, 0)],
	"game": [Vector3(1.8, 2.6, -3.2), Vector3(0, 0.85, 0)],
}

var _out := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = str(args[0]) if args.size() > 0 else ProjectSettings.globalize_path("res://../records/leader03/phase4/design")
	DirAccess.make_dir_recursive_absolute(_out)
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(420, 560)
	var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-50, 150, 0); root.add_child(light)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.29, 0.32, 0.38)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	root.add_child(env)
	var camera := Camera3D.new(); camera.fov = 30; root.add_child(camera)
	var view: View = View.new()
	root.add_child(view)
	view.build()
	var gc := view.get_node_or_null("TEMPORARY_CAMERA") as Camera3D
	if gc != null:
		gc.current = false
	var weapon := OS.get_environment("PIXELGAME_LINEUP_WEAPON")
	for role in 6:
		view.use_local_role(role)
		view.marker.show()
		view.place(Vector3.ZERO)
		view.marker.rotation.y = 0.0
		view.set_local_weapon(weapon if not weapon.is_empty() else "rifle", false)
		view.set_process(false)
		camera.current = true
		var animator := view.marker.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if animator != null and animator.has_animation("combat/idle"):
			animator.play("combat/idle", 0.0); animator.seek(0.5, true); animator.pause()
		await process_frame
		await process_frame
		var box := AABB(); var first := true
		for mi in view.marker.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if not m.is_visible_in_tree() or m.mesh == null:
				continue
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b); first = false
		print("LINEUP role %d height %.3f width %.3f depth %.3f" % [role, box.size.y, box.size.x, box.size.z])
		for v in VIEWS:
			camera.look_at_from_position(VIEWS[v][0], VIEWS[v][1])
			await process_frame
			await process_frame
			root.get_texture().get_image().save_png(_out.path_join("role%d_%s.png" % [role, v]))
	print("LINEUP_DONE")
	quit(0)
