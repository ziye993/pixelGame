extends SceneTree

const CreatureArt = preload("res://presentation/voxel_creature_art.gd")
const View = preload("res://presentation/temporary_view.gd")

func _init() -> void:
	call_deferred("run")

func run() -> void:
	for kind in ["flying", "heavy", "dog"]:
		var creature := CreatureArt.compose(kind)
		var animator := creature.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if animator == null:
			fail(kind + " has no animator")
			return
		for clip in [&"idle", &"run" if kind != "flying" else &"idle", &"attack", &"hurt"]:
			if not animator.has_animation(clip):
				fail(kind + " is missing " + str(clip))
				return
		animator.play(&"attack")
		animator.advance(0.16)
		if animator.assigned_animation != &"attack":
			fail(kind + " attack did not play")
			return
		creature.queue_free()
	var view := View.new()
	root.add_child(view)
	view.build()
	var state := {"phase": "buildUp", "shipX": 10, "shipY": 10, "buildHalfExtent": 2, "monsters": [{"id": 7, "kind": "dog", "x": 6, "y": 6, "hp": 100, "attackArea": {"x": 7, "y": 7, "halfExtent": 1}}]}
	view.show_activity(state)
	var dog := view._activity_objects["monster-7"] as Node3D
	var dog_animator := view._find_animation_player(dog)
	if dog_animator.assigned_animation != &"attack":
		fail("attack area did not start the creature attack beat")
		return
	state["monsters"][0]["hp"] = 90
	state["monsters"][0]["attackArea"] = {}
	view.show_activity(state)
	if dog_animator.assigned_animation != &"hurt":
		fail("damage did not start the creature hurt beat")
		return
	if view._hit_feel._numbers.size() != 1 or view._hit_feel._numbers[0]["damage"] != 10:
		fail("monster health loss did not display the observed damage")
		return
	state["monsters"][0]["hp"] = 0
	view.show_activity(state)
	view.show_activity(state)
	var displayed := 0
	for number in view._hit_feel._numbers:
		displayed += int(number["damage"])
	if displayed != 100:
		fail("killing blow was missing or counted twice")
		return
	if view._activity_objects.has("monster-7") or view._debris.is_empty():
		fail("dead creature did not split into falling voxel fragments")
		return
	var first_piece := view._debris[0]["node"] as MeshInstance3D
	var start_y := first_piece.position.y
	view._advance_debris(0.3)
	if first_piece.position.y >= start_y + 0.6:
		fail("creature debris did not start falling")
		return
	state["supplyPackages"] = [{"id":11,"x":4,"y":4,"hp":100}]
	view.show_activity(state)
	var crate: Node3D = view._activity_objects["supply-11"]
	var pieces := crate.find_children("*","MeshInstance3D",true,false).size()
	var before := view._debris.size()
	state.supplyPackages = []
	view.show_activity(state)
	view.show_activity(state)
	if pieces < 2 or view._debris.size() != before + pieces or view._activity_objects.has("supply-11"):
		fail("Completed dismantle must scatter each crate part exactly once")
		return
	view.queue_free()
	await process_frame
	print("CREATURE_ANIMATION_CHECK_OK")
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
