extends SceneTree
## Real-engine review sheet of the monsters (CreatureArt.compose, the same call the
## game makes): each cell is one kind, clip, moment and view. Also checks the clip
## set, loop flags, frame-exact lengths and that every block of the posed body is
## found for the death shatter. Output: records/monsters/godot/<name>.png
##   PIXELGAME_CHECK=res://tests/render_monster_v2_review.gd PIXELGAME_REVIEW=<name> godot --path client --script res://tests/run_check.gd

const CreatureArt = preload("res://presentation/voxel_creature_art.gd")
const View = preload("res://presentation/temporary_view.gd")
const OUT := "res://../records/monsters/godot/"
const CELL := Vector2i(400, 330)

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1

func _cells(name: String) -> Array:
	match name:
		"rest":
			var rows := []
			for kind in ["heavy", "dog", "flying"]:
				for view in ["three", "front", "side", "back"]:
					rows.append([kind, "idle", 0.0, view])
			return rows
		"heavy":
			return [["heavy", "run", 0.0, "side"], ["heavy", "run", 0.17, "side"], ["heavy", "run", 0.33, "side"], ["heavy", "run", 0.5, "side"],
				["heavy", "attack", 0.45, "three"], ["heavy", "attack", 0.58, "three"], ["heavy", "attack_gore", 0.18, "three"], ["heavy", "attack_gore", 0.42, "three"],
				["heavy", "hurt", 0.07, "three"], ["heavy", "death", 0.45, "three"], ["heavy", "death", 0.9, "three"], ["heavy", "death", 1.3, "three"]]
		"dog":
			return [["dog", "run", 0.0, "side"], ["dog", "run", 0.125, "side"], ["dog", "run", 0.25, "side"], ["dog", "run", 0.375, "side"],
				["dog", "attack", 0.22, "side"], ["dog", "attack", 0.38, "side"], ["dog", "attack", 0.46, "side"], ["dog", "attack", 0.6, "side"],
				["dog", "attack_claw", 0.26, "three"], ["dog", "attack_claw", 0.34, "three"], ["dog", "hurt", 0.06, "three"], ["dog", "death", 1.0, "three"]]
		"flying":
			return [["flying", "idle", 0.0, "three"], ["flying", "run", 0.17, "three"], ["flying", "attack", 0.44, "three"], ["flying", "hurt", 0.08, "three"],
				["flying", "death", 0.1, "side"], ["flying", "death", 0.5, "side"], ["flying", "death", 0.86, "side"], ["flying", "death", 1.2, "side"]]
	return []

const VIEWS := {
	"front": Vector3(0, 0.15, 1), "back": Vector3(0, 0.15, -1), "side": Vector3(1, 0.1, 0),
	"three": Vector3(0.85, 0.5, 1),
}

func _run() -> void:
	var name := OS.get_environment("PIXELGAME_REVIEW")
	if name.is_empty():
		name = "rest"
	_validate()
	var cells := _cells(name)
	var cols := mini(4, cells.size())
	var rows := (cells.size() + cols - 1) / cols
	var sheet := Image.create(CELL.x * cols, CELL.y * rows, false, Image.FORMAT_RGBA8)
	var viewport := SubViewport.new()
	viewport.size = CELL
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.own_world_3d = true
	root.add_child(viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#16203a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#9fb4e6")
	env.environment.ambient_light_energy = 0.55
	env.environment.glow_enabled = true
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	viewport.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	viewport.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#3b4255")
	ground.material_override = gm
	viewport.add_child(ground)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	camera.current = true
	for index in cells.size():
		var cell: Array = cells[index]
		var kind: String = cell[0]
		var model := CreatureArt.compose(kind)
		viewport.add_child(model)
		model.position = Vector3(0, 0.9 if kind == "flying" else 0.0, 0)
		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		player.play(StringName(cell[1]))
		player.seek(float(cell[2]), true)
		player.pause()
		var size := 2.7 if kind == "heavy" else (3.2 if kind == "flying" else 1.9)
		var direction: Vector3 = (VIEWS[cell[3]] as Vector3).normalized()
		var target := Vector3(0, size * 0.36 + (0.6 if kind == "flying" else 0.0), 0)
		camera.size = size * 1.25
		camera.look_at_from_position(target + direction * 10.0, target)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i((index % cols) * CELL.x, (index / cols) * CELL.y))
		model.queue_free()
		await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	sheet.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("monster_review: ", failures, " failures -> ", OUT + name + ".png")
	quit(0 if failures == 0 else 1)

func _validate() -> void:
	_expect(View != null, "temporary_view.gd compiles")
	var expected := {
		"heavy": ["idle", "run", "attack", "attack_gore", "hurt", "death"],
		"dog": ["idle", "run", "attack", "attack_claw", "hurt", "death"],
		"flying": ["idle", "run", "attack", "hurt", "death"],
	}
	for kind: String in expected:
		var model := CreatureArt.compose(kind)
		root.add_child(model)
		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for clip: String in expected[kind]:
			var ok := player != null and player.has_animation(clip)
			_expect(ok, "%s has %s" % [kind, clip])
			if not ok:
				continue
			var animation := player.get_animation(clip)
			var looping := clip in ["idle", "run"]
			_expect((animation.loop_mode == Animation.LOOP_LINEAR) == looping, "%s/%s loop=%s" % [kind, clip, looping])
			if kind != "flying":
				var frames := animation.length * 30.0
				_expect(absf(frames - roundf(frames)) < 0.01, "%s/%s is whole 30 fps frames (%.3f s)" % [kind, clip, animation.length])
		_expect(HitClipCheck.ok(kind, player), "%s hit clip exists" % kind)
		if kind != "flying":
			var info := CreatureArt.block_info(kind)
			var blocks := CreatureArt.posed_blocks(model)
			_expect(blocks.size() == info.get("blocks", []).size() and blocks.size() > 100, "%s posed blocks %d" % [kind, blocks.size()])
			_expect(model.find_child("Mouth", true, false) != null, "%s has a Mouth marker" % kind)
			_expect(absf(CreatureArt.event_time(kind, "attack", "impact", -1.0) - (CreatureArt.HEAVY_SLAM_AT if kind == "heavy" else CreatureArt.HOUND_BITE_AT)) < 0.001, "%s attack impact matches the view's beat" % kind)
		model.free()

class HitClipCheck:
	static func ok(kind: String, player: AnimationPlayer) -> bool:
		return player != null and player.has_animation(StringName(CreatureArt.HIT_CLIPS[kind]))
