extends SceneTree
## Times building each monster kind (CreatureArt.compose), putting it in the
## tree, its first clip and a blended clip change, and moving it.
##   PIXELGAME_CHECK=res://tests/probe_monster_build_cost.gd godot --path client --script res://tests/run_check.gd

const CreatureArt = preload("res://presentation/voxel_creature_art.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	for kind in ["flying", "dog", "heavy"]:
		var rows: Array = []
		for i in 5:
			var t0 := Time.get_ticks_usec()
			var node := CreatureArt.compose(kind)
			var t1 := Time.get_ticks_usec()
			holder.add_child(node)
			var t2 := Time.get_ticks_usec()
			var animator := node.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
			animator.play(&"idle")
			var t3 := Time.get_ticks_usec()
			animator.play(&"run", 0.22)
			var t4 := Time.get_ticks_usec()
			node.position = Vector3(i, 0, 0)
			node.rotation.y = 0.3
			animator.speed_scale = 1.2
			var t5 := Time.get_ticks_usec()
			await process_frame
			var t6 := Time.get_ticks_usec()
			rows.append("compose=%.1f add=%.1f play=%.1f blend=%.1f move=%.1f frame=%.1f" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, (t4 - t3) / 1000.0, (t5 - t4) / 1000.0, (t6 - t5) / 1000.0])
		print("BUILD %s ms: %s" % [kind, rows])
	quit(0)
