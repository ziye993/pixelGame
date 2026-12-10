extends SceneTree
## Forest trunks and crowns block the body; open ground and a crown above head height do not.
##   PIXELGAME_CHECK=res://tests/check_forest_collision.gd godot --headless --path client --script res://tests/run_check.gd

const Forest = preload("res://presentation/flat_world_forest.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var span := 48
	var surface := PackedByteArray()
	surface.resize(span * span)
	surface.fill(8)
	var forest = Forest.new(func(_x, _y): return 0.0, surface, span)
	var trees: Array[Dictionary] = []
	for iy in range(1, 6):
		for ix in range(1, 6):
			var tree: Dictionary = forest.tree_at(ix, iy)
			if not tree.is_empty():
				trees.append(tree)
	var trunk_hit := false
	var crown_hit := false
	var under_crown := false
	var clear := false
	for tree in trees:
		var kind := int(tree.kind)
		var scale := float(tree.scale)
		var at := Vector2(float(tree.x), float(tree.y))
		if not forest.blocks(at, 0.28):
			push_error("trunk did not block at %s kind %d" % [at, kind])
			quit(1)
			return
		trunk_hit = true
		var shape: Dictionary = forest.volume(kind)
		var crown_r := float(shape.crown) * scale
		var trunk_r := float(shape.trunk) * scale
		var gap := trunk_r + 0.28 + (crown_r - trunk_r) * 0.55
		var beside := at + Vector2(gap, 0.0)
		var alone := true
		for other in trees:
			if other == tree:
				continue
			var other_shape: Dictionary = forest.volume(int(other.kind))
			var other_r := float(other_shape.crown) * float(other.scale) + 0.4
			if Vector2(float(other.x), float(other.y)).distance_to(beside) < other_r:
				alone = false
				break
		if alone and gap < crown_r:
			var hangs := float(shape.y0) * scale < float(shape.body)
			var blocked := forest.blocks(beside, 0.28)
			if hangs and blocked:
				crown_hit = true
			elif hangs and not blocked:
				push_error("low crown did not block kind %d at %.2f m" % [kind, gap])
				quit(1)
				return
			elif not hangs and not blocked:
				under_crown = true
		if not forest.blocks(at + Vector2(16.0, 0.0), 0.28):
			clear = true
	if not trunk_hit or not crown_hit or not under_crown or not clear:
		push_error("coverage trunk %s crown %s under %s clear %s" % [trunk_hit, crown_hit, under_crown, clear])
		quit(1)
		return
	print("FOREST_COLLISION_OK")
	quit(0)
