extends SceneTree

func _init() -> void:
	var collision = load("res://prediction/local_collision.gd")
	var terrain := "0000000000000000000000000"
	var wall_cells: Array = [{"x": 2, "y": 1, "kind": "brick", "hp": 3}]
	var stopped_at_wall: Vector2 = collision.move(Vector2(1.5, 1.5), Vector2.RIGHT, 1.0, terrain, 5, 5, wall_cells, {}, "me", false, "", [])
	if stopped_at_wall.x > 1.72:
		push_error("local prediction crossed a blocking cell")
		quit(1)
		return
	var actors := {"other": {"x": 2.5, "y": 1.5, "hp": 100, "inside": false}}
	var stopped_at_actor: Vector2 = collision.move(Vector2(1.5, 1.5), Vector2.RIGHT, 1.0, terrain, 5, 5, [], actors, "me", false, "", [])
	if stopped_at_actor.x > 1.86:
		push_error("local prediction crossed another actor")
		quit(1)
		return
	var predictor = load("res://prediction/predictor.gd").new()
	# Both current movement implementations step at 2.5 tiles per second.
	predictor.note_input(1, Vector2(1, 0), 0.05)
	if abs(predictor.shown().x - 0.125) > 0.001:
		push_error("prediction did not advance")
		quit(1)
		return
	predictor.confirm(Vector2.ZERO, 0)
	if abs(predictor.shown().x - 0.125) > 0.001:
		push_error("unacked input was dropped")
		quit(1)
		return
	predictor.confirm(Vector2.ZERO, 1)
	if predictor.shown() != Vector2.ZERO or predictor.pending_count() != 0:
		push_error("acked input was replayed")
		quit(1)
		return
	var remote = load("res://interpolation/blender.gd").new()
	remote.push(0, Vector3(0, 0, 0))
	remote.push(100, Vector3(10, 0, 0))
	var mid: Vector3 = remote.at(100, 50)
	if abs(mid.x - 5.0) > 0.05:
		push_error("remote sample was not between the snapshots")
		quit(1)
		return
	var snapped: Vector3 = remote.at(800, 50)
	if abs(snapped.x - 10.0) > 0.05:
		push_error("stale remote actor did not resync")
		quit(1)
		return
	print("MOTION_CHECK_OK")
	quit(0)
