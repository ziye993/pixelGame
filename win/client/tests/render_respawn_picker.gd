extends SceneTree
## Renders the respawn picker over a dark map-like backdrop. Arg: output png.

const Picker = preload("res://ui/respawn_character_picker.gd")

func _initialize() -> void:
	var back := ColorRect.new()
	back.color = Color("#1b2a3a")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	get_root().add_child(back)
	var picker: Control = Picker.new()
	get_root().add_child(picker)
	picker.build()
	picker.set_selected(3)
	for i in 6:
		await process_frame
	get_root().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit(0)
