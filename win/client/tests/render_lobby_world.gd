extends SceneTree

# Frames of the lobby's live Home diorama (ui/lobby_world.gd), for art review.
#   PIXELGAME_CHECK=res://tests/render_lobby_world.gd godot --path client --resolution 1160x864 --script res://tests/run_check.gd
# env PIXELGAME_RENDER_DIR (default win/run/lobby-review), PIXELGAME_WORLD_TIMES (comma seconds)

const World := preload("res://ui/lobby_world.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_environment("PIXELGAME_RENDER_DIR")
	if out.is_empty():
		out = ProjectSettings.globalize_path("res://../run/lobby-review")
	DirAccess.make_dir_recursive_absolute(out)
	var times: Array = []
	for part in OS.get_environment("PIXELGAME_WORLD_TIMES").split(",", false):
		times.append(float(part))
	if times.is_empty():
		times = [0.5, 2.2, 6.1]
	var world: SubViewport = World.new()
	root.add_child(world)
	world.build(Vector2i(1160, 864))
	world.set_active(true)
	world.set_process(false)
	var view := TextureRect.new()
	view.texture = world.get_texture()
	view.size = Vector2(1160, 864)
	root.add_child(view)
	var elapsed := 0.0
	for at in times:
		world.advance(float(at) - elapsed)
		elapsed = float(at)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/world_%05.2f.png" % [out, float(at)]
		world.get_texture().get_image().save_png(path)
		print("WORLD saved ", path)
	quit(0)
