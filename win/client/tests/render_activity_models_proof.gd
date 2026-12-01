extends SceneTree

# One-shot visual proof that uses the same TemporaryView and preloaded GLB
# resources as the released client. It is not part of normal game startup.
const TemporaryViewScript = preload("res://presentation/temporary_view.gd")
const OUTPUT = "C:/Users/ziye993/Desktop/workshop/pixelGame/win/proof_activity_models.png"

func _init() -> void:
	call_deferred("_render_proof")

func _render_proof() -> void:
	var view := TemporaryViewScript.new()
	root.add_child(view)
	view.build()
	view.show_map(32, 32, "0".repeat(32 * 32))
	view.show_activity({
		"shipX": 8,
		"shipY": 8,
		"shipHp": 10000,
		"buildHalfExtent": 5,
		"phase": "buildUp",
		"monsters": [],
		"structures": [],
		"supplyPackages": [],
		"fireZones": [],
	})
	# Frame the human ship and the nearby guardian pads in the real game camera.
	view.focus_camera(Vector2(8.5, 8.5))
	for frame in 6:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(OUTPUT)
	quit()
