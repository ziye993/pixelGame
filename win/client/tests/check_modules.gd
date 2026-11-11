extends SceneTree

const ConfigScript = preload("res://config/client_config.gd")
const EnvelopeScript = preload("res://protocol/envelope.gd")
const PredictorScript = preload("res://prediction/predictor.gd")
const BlenderScript = preload("res://interpolation/blender.gd")
const ModelCatalogScript = preload("res://presentation/model_catalog.gd")

func _init() -> void:
	var parsed := ModelCatalogScript.parse_index("# model map\nplayer_local /player/player.glb // local player\nprojectile // fallback\ninvalid no-slash.glb\nplain /box/box.txt")
	if str(parsed.get("player_local", "")) != "res://mold/player/player.glb" or parsed.has("projectile") or parsed.has("invalid") or parsed.has("plain"):
		push_error("mold index parsing drifted")
		quit(1)
	var catalog := ModelCatalogScript.new()
	catalog.load_index()
	for key in ["player_local", "player_remote", "terrain_wall", "cell_crate", "cell_brick", "cell_grass", "cell_tree", "cell_iron", "drop", "shop_wall", "shop_floor", "shop_door"]:
		var model := catalog.instantiate_any([key], 1.0)
		if model == null:
			push_error("mold resource did not load: %s" % key)
			quit(1)
		model.queue_free()
	var mapped: Vector3 = ConfigScript.tile_to_world(12.5, 8.5)
	if mapped != Vector3(12.5, 0.0, 8.5):
		push_error("tile mapping drifted")
		quit(1)
		return
	if not EnvelopeScript.server_owns("damageEvent"):
		push_error("damage must stay on the server")
		quit(1)
		return
	if not EnvelopeScript.server_owns("dropSpawned"):
		push_error("drops must stay on the server")
		quit(1)
		return
	if not EnvelopeScript.server_owns("shopBuy"):
		push_error("economy must stay on the server")
		quit(1)
		return
	var predictor = PredictorScript.new()
	predictor.note_input(1, Vector2(1, 0), 0.05)
	predictor.confirm(Vector2(12.5, 8.5), 1)
	if predictor.shown() != Vector2(12.5, 8.5):
		push_error("prediction did not accept the server position")
		quit(1)
		return
	var blended: Vector3 = BlenderScript.blend(Vector3.ZERO, mapped, 1.0)
	if blended != mapped:
		push_error("interpolation did not reach the server point")
		quit(1)
		return
	print("MODULE_CHECK_OK")
	quit(0)
