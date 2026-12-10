extends SceneTree
## Renders every lobby page (and the server dialog) to PNGs for visual review.
## Run through tests/run_check.gd with PIXELGAME_CHECK set to this script and
## PIXELGAME_RENDER_DIR set to an output folder. Needs a real (non-headless) window.

const Lobby := preload("res://ui/home_lobby.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_environment("PIXELGAME_RENDER_DIR")
	if out.is_empty():
		out = "user://lobby_review"
	DirAccess.make_dir_recursive_absolute(out)
	var locale := OS.get_environment("PIXELGAME_RENDER_LOCALE")
	if not locale.is_empty():
		# Set in memory only: set_locale() would save it to the player's settings file.
		Locale.set("_current", locale)
	root.size = Vector2i(1920, 1080)
	var lobby := Lobby.new()
	root.add_child(lobby)
	lobby.build()
	lobby.show_identity("Player")
	await _settle(90)
	await _shot(out, "01_home")
	for page in ["planet", "weapons", "character", "shop"]:
		lobby._show_page(page)
		await _settle(60)
		await _shot(out, "02_" + page)
	lobby._show_page("planet")
	lobby._set_servers(true)
	await _settle(60)
	await _shot(out, "03_servers")
	lobby._choose_server_tab("third")
	await _settle(30)
	await _shot(out, "04_servers_third")
	# Mid-transition frames: page slide, then the deploy paint wipe.
	lobby._choose_server_tab("official")
	lobby._set_servers(false)
	await _settle(30)
	lobby._show_page("weapons")
	await _settle(8)
	await _shot(out, "05_transition_page")
	await _settle(40)
	lobby._show_page("planet")
	await _settle(40)
	lobby._set_servers(true)
	await _settle(40)
	lobby._request_start()
	await _settle(18)
	await _shot(out, "06_transition_deploy")
	await _settle(26)
	await _shot(out, "07_transition_deploy_peak")
	await _settle(60)
	await _shot(out, "08_after_refused_entry")
	quit(0)

func _settle(frames: int) -> void:
	for i in frames:
		await process_frame

func _shot(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("RENDERED ", name)
