extends SceneTree
## Leader 03 close-up captures on the game's own mount (TemporaryView), for inspecting surfaces the
## standard back camera hides: shoulders and abdomen from the sides, held weapons, hand contact.
##   PIXELGAME_CHECK=res://tests/capture_leader03_closeups.gd godot --path client --script res://tests/run_check.gd -- <outdir>
## Env: PIXELGAME_CLOSE_WEAPON (default rifle), PIXELGAME_CLOSE_CLIPS (comma list, default idle,armed_run,run,jump,rifle_fire),
##      PIXELGAME_CLOSE_TIMES (fractions of the clip, default 0.2,0.6).
## Writes <outdir>/<clip>_<t>_<view>.png. Capture only: judges nothing.

const View = preload("res://presentation/temporary_view.gd")
const LEADER := 4
# name -> [camera position, look-at point] in the marker's space (character faces +Z)
const VIEWS := {
	"L_shoulder": [Vector3(0.95, 1.2, 0.05), Vector3(0, 1.1, 0)],
	"R_shoulder": [Vector3(-0.95, 1.2, 0.05), Vector3(0, 1.1, 0)],
	"L_abdomen": [Vector3(0.95, 0.9, 0.15), Vector3(0, 0.88, 0)],
	"R_abdomen": [Vector3(-0.95, 0.9, 0.15), Vector3(0, 0.88, 0)],
	"back34_L": [Vector3(0.8, 1.15, -0.8), Vector3(0, 1.0, 0)],
	"front34_R": [Vector3(-0.75, 1.2, 0.85), Vector3(0, 1.05, 0)],
	"gun_top": [Vector3(0.35, 1.75, 0.55), Vector3(0, 1.05, 0.25)],
}

var _out := ""
var _view: View
var _animator: AnimationPlayer
var _camera: Camera3D

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = str(args[0]) if args.size() > 0 else ProjectSettings.globalize_path("res://../records/leader03/phase4/closeups")
	DirAccess.make_dir_recursive_absolute(_out)
	call_deferred("_run")

func _env_list(key: String, fallback: String) -> PackedStringArray:
	var v := OS.get_environment(key)
	return (fallback if v.is_empty() else v).split(",", false)

func _run() -> void:
	root.size = Vector2i(640, 640)
	var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-50, 150, 0); root.add_child(light)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.29, 0.32, 0.38)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	root.add_child(env)
	_camera = Camera3D.new(); _camera.fov = 40; _camera.near = 0.02; root.add_child(_camera)
	_view = View.new()
	root.add_child(_view)
	_view.build()
	var gc := _view.get_node_or_null("TEMPORARY_CAMERA") as Camera3D
	if gc != null:
		gc.current = false
	_view.use_local_role(LEADER)
	_view.marker.show()
	_view.place(Vector3.ZERO)
	_view.marker.rotation.y = 0.0
	_view.set_local_weapon(OS.get_environment("PIXELGAME_CLOSE_WEAPON") if not OS.get_environment("PIXELGAME_CLOSE_WEAPON").is_empty() else "rifle", false)
	_view.set_process(false)
	_camera.current = true
	_animator = _view.marker.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _animator == null:
		printerr("CLOSE: rig missing"); quit(4); return
	var times := _env_list("PIXELGAME_CLOSE_TIMES", "0.2,0.6")
	var n := 0
	for clip in _env_list("PIXELGAME_CLOSE_CLIPS", "idle,armed_run,run,jump,rifle_fire"):
		var full := "combat/" + clip
		if not _animator.has_animation(full):
			printerr("CLOSE: no clip ", full); continue
		var length := _animator.get_animation(full).length
		for tf in times:
			_animator.play(full, 0.0)
			_animator.seek(length * float(tf), true)
			_animator.pause()
			for view in VIEWS:
				var m := _view.marker.global_transform
				_camera.look_at_from_position(m * VIEWS[view][0], m * VIEWS[view][1])
				await process_frame
				await process_frame
				root.get_texture().get_image().save_png(_out.path_join("%s_%s_%s.png" % [clip, tf, view]))
				n += 1
	print("CLOSE_DONE ", n)
	quit(0)
