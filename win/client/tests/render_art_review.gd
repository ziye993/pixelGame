extends SceneTree

# Run with the normal renderer from the repository root.
const View = preload("res://presentation/temporary_view.gd")
const Catalog = preload("res://presentation/model_catalog.gd")

func _initialize() -> void:
	call_deferred("_render")

func _render() -> void:
	root.size = Vector2i(1440, 810)
	var view := View.new()
	root.add_child(view)
	view.build()
	view.marker.hide()
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.make_current()
	view.set_process(false)
	var args := OS.get_cmdline_user_args()
	var output := ProjectSettings.globalize_path("res://../run/art-review")
	DirAccess.make_dir_recursive_absolute(output)
	if args.has("dragon"):
		var dragon := view._build_monster("flying")
		view.add_child(dragon)
		var animator := dragon.get_node("AnimationPlayer") as AnimationPlayer
		animator.play("idle")
		animator.seek(.40, true)
		animator.pause()
		camera.position = Vector3(-3.55, 3.7, 4.1)
		camera.fov = 35
		camera.look_at(Vector3(0,.87,-.08))
	elif args.has("lineup"):
		var catalog := Catalog.new()
		catalog.load_index()
		for i in 6:
			var paths := ["role-blue", "role-red", "role-yellow", "hero", "hero2", "hero3"]
			var model := (load("res://mold/skins/%s.glb" % paths[i]) as PackedScene).instantiate() as Node3D
			view.add_child(model)
			var bounds := catalog.model_bounds(model)
			model.scale *= 1.7 / bounds.size.y
			bounds = catalog.model_bounds(model)
			model.position = Vector3((i - 2.5) * 1.1, -bounds.position.y, 0)
			var animator := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
			for clip in animator.get_animation_list():
				if str(clip).begins_with("idle"):
					animator.play(clip)
					animator.advance(0.4)
					break
		camera.fov = 42
		camera.position = Vector3(0, 1.7, 5.6)
		camera.look_at(Vector3(0, 0.87, 0))
	else:
		var tiles := ""
		for z in 24:
			for x in 28:
				var water := x in [10, 11, 12] and not z in [10, 11]
				var wall := (z in [5, 17] and x in [4, 5, 6, 7, 15, 16, 17, 20, 21, 22, 23])
				tiles += "2" if water else ("1" if wall else "0")
		view.show_map(28, 24, tiles)
		view.use_local_role(int(OS.get_environment("PIXELGAME_REVIEW_ROLE")) if OS.get_environment("PIXELGAME_REVIEW_ROLE") != "" else 3)
		view.marker.show()
		view.place(Vector3(15.5, 0, 12.0))
		view.marker.rotation.y = -0.5
		var review_weapon := OS.get_environment("PIXELGAME_REVIEW_WEAPON")
		if review_weapon.is_empty():
			review_weapon = "activity_engineer_laser"
		view.set_local_weapon(review_weapon)
		view.set_local_player_motion(Vector2.ZERO)
		view.show_actors({"red-unit": Vector3(12.0, 0, 13), "blue-unit": Vector3(16.7, 0, 15.8), "bot-art": Vector3(14.7, 0, 18.1)}, view.marker.position, 100)
		var scene := {"phase": "freeForAll", "monsters": [
			{"id": 1, "kind": "heavy", "x": 17, "y": 15, "hp": 150},
			{"id": 2, "kind": "dog", "x": 14, "y": 15, "hp": 100},
			{"id": 3, "kind": "flying", "x": 16, "y": 17, "hp": 90},
		]}
		view.show_activity(scene)
		view.show_drops({"yellow": Vector3(13.2, 0, 11.35), "green": Vector3(15.95, 0, 10.80), "gold": Vector3(16.95, 0, 14.8)})
		scene["monsters"][0]["hp"] = 90
		scene["monsters"][1]["hp"] = 75
		view.show_activity(scene)
		if args.has("first") or args.has("follow"):
			view.set_process(true)
			view.set_first_person(true)
			if args.has("follow"):
				view.toggle_follow_view()
			view.play_local_weapon_fire(review_weapon, 0.0)
			if OS.get_environment("PIXELGAME_REVIEW_SWING") != "":
				await create_timer(float(OS.get_environment("PIXELGAME_REVIEW_SWING"))).timeout
			if OS.get_environment("PIXELGAME_REVIEW_PROBE") == "1":
				await process_frame
				var cam := view.get_viewport().get_camera_3d()
				var gun: Node3D = view._held_weapon
				var into := cam.global_basis.orthonormalized().inverse() * gun.global_basis.orthonormalized()
				print("PROBE barrel(+Y)=", into.y.snapped(Vector3.ONE * 0.01), " sights(-Z)=", (-into.z).snapped(Vector3.ONE * 0.01))
		else:
			view.play_local_weapon_fire(review_weapon, 0.0)
			view.present_hits([{"target": "red-unit", "damage": 60, "path": [15.5, 12.0, 12.0, 13.0]}])
			view.show_projectiles({"art-review-shot": Vector3(13.8, .7, 12.7)}, 100)
			camera.fov = 49
			camera.position = Vector3(14.55, 2.28, 15.77)
			camera.look_at(Vector3(13.65, .91, 12.45))
			camera.make_current()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var mode := "lineup" if args.has("lineup") else ("first" if args.has("first") else ("follow" if args.has("follow") else "arena"))
	var suffix := "" if OS.get_environment("PIXELGAME_REVIEW_WEAPON").is_empty() else "-" + OS.get_environment("PIXELGAME_REVIEW_WEAPON")
	var path := output.path_join(mode + suffix + ".png")
	if args.has("dragon"):
		path = output.path_join("dragon.png")
	var result := frame.save_png(path) if frame != null else ERR_UNAVAILABLE
	print("ART_REVIEW ", path, " ", result)
	quit(0 if result == OK else 1)
