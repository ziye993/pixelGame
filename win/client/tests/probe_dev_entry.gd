extends SceneTree
## Probe: what a DevTools "Open Client" entry lands in, against the running local server.
## Boots the real main scene with the DevTools environment and, once the world is ready, prints:
## lobby shown, activity phase, the local skin and weapon slots, and any developer showcase
## objects on the map; as Guardian it also sends one move order to an owned dog. Needs the local server (PixelGameServer.exe) listening on 17660.
##   PIXELGAME_CHECK=res://tests/probe_dev_entry.gd godot --path client --script res://tests/run_check.gd

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for pair in [["PIXELGAME_CANONICAL_DEV_LAUNCH", "1"], ["PIXELGAME_DEV_ADDR", "127.0.0.1"], ["PIXELGAME_DEV_PORT", "17660"],
			["PIXELGAME_DEV_KEY", "slice-alpha"], ["PIXELGAME_WORLD", "map_20260731_121503"]]:
		OS.set_environment(pair[0], pair[1])
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	var started := Time.get_ticks_msec()
	while not game._world_ready and Time.get_ticks_msec() - started < 30000:
		await process_frame
	for f in 120:
		await process_frame
	var activity: Dictionary = game._hud._activity_state
	var owners := {}
	for row in activity.get("structures", []) + activity.get("monsters", []):
		var owner := str(row.get("ownerId", ""))
		owners[owner] = int(owners.get(owner, 0)) + 1
	var me: Dictionary = activity.get("players", {}).get(game._player_id, {})
	print("ENTRY world_ready=%s lobby_visible=%s player=%s phase=%s profession=%s guardian=%s" % [game._world_ready, game._lobby.visible, game._player_id, activity.get("phase", "<none>"), me.get("profession", "?"), game._is_local_guardian(activity)])
	print("ENTRY skin view=%s picker=%s sent=%s | slots primary=%s secondary=%s melee=%s held=%s" % [game._view._local_role, game._skin_picker.selected, game._sent_skin, game._inventory.get("primary", ""), game._inventory.get("secondary", ""), game._hud.bag.melee_id, game._weapon])
	print("ENTRY object owners %s | gallery=%s" % [owners, game._view._activity_objects.has("animation-gallery")])
	if game._is_local_guardian(activity):
		# Order one owned dog 4 tiles east, the way a right-click move order is sent.
		var dog := {}
		for monster in activity.get("monsters", []):
			if str(monster.get("ownerId", "")) == game._player_id and monster.get("kind") == "dog":
				dog = monster
				break
		var goal := Vector2i(int(dog.get("x", 0)) + 4, int(dog.get("y", 0)))
		game._send_type("activityMonsterCommand", {"monsterIds": [int(dog.get("id", -1))], "x": goal.x, "y": goal.y, "order": "move"})
		for f in 300:
			await process_frame
		for monster in game._hud._activity_state.get("monsters", []):
			if int(monster.get("id", -2)) == int(dog.get("id", -1)):
				print("ENTRY guardian move order: dog %s from (%s,%s) to (%s,%s), goal %s" % [dog.get("id"), dog.get("x"), dog.get("y"), monster.get("x"), monster.get("y"), goal])
	print("ENTRY errors=%s" % [game._errors])
	quit(0)
