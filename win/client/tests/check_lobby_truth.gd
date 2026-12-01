extends SceneTree

const Lobby := preload("res://ui/home_lobby.gd")
const Art := preload("res://presentation/voxel_weapon_art.gd")
const HitFeel := preload("res://presentation/hit_feel.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_window()
	_check_tracers()
	_check_crit_policy()
	_check_lobby()
	if _failures == 0:
		print("LOBBY_TRUTH_OK")
	quit(0 if _failures == 0 else 1)


func _check_window() -> void:
	_check(str(ProjectSettings.get_setting("application/config/name")) == "PixDog", "The window title is not PixDog.")
	var description := str(ProjectSettings.get_setting("application/config/description"))
	_check(not description.contains("TEMPORARY"), "The application description still says it is temporary.")


func _check_tracers() -> void:
	var first := Art.tracer("12")
	var second := Art.tracer("99")
	_check(_tint(first).is_equal_approx(Art.NEUTRAL_TRACER), "A shot without a weapon family used a decorative color.")
	_check(_tint(first).is_equal_approx(_tint(second)), "Shot ids still chose different tracer colors.")
	var rifle := Art.tracer("1", "rifle")
	var shotgun := Art.tracer("2", "shotgun")
	_check(_tint(rifle).is_equal_approx(Art.tracer_tint("rifle")), "The rifle tracer did not use its family color.")
	_check(not _tint(rifle).is_equal_approx(_tint(shotgun)), "Rifle and shotgun tracers used the same color.")
	for node in [first, second, rifle, shotgun]:
		node.free()


func _check_crit_policy() -> void:
	_check(not HitFeel.separate_crit_mark({"crit": true, "damage": 80}), "A crit flag created a separate mark.")
	_check(HitFeel.hit_mark_is_heavy(HitFeel.HEAVY_DAMAGE, {"crit": false}), "The existing heavy threshold stopped marking a heavy hit.")
	_check(not HitFeel.hit_mark_is_heavy(HitFeel.HEAVY_DAMAGE - 1, {"crit": true}), "A crit flag promoted a normal hit into a special mark.")


func _check_lobby() -> void:
	var lobby := Lobby.new()
	root.add_child(lobby)
	lobby.build()
	var starts := 0
	lobby.start_requested.connect(func() -> void: starts += 1)
	lobby._show_page("planet")
	lobby._set_servers(true)
	_check(lobby._server_population.text == "未知" and lobby._server_latency.text == "未知", "Unknown population or latency was shown as a measurement.")
	_check(not lobby._server_population.text.contains("ms") and not lobby._server_latency.text.contains("ms"), "Latency was shown in milliseconds without a sample.")
	_check(lobby._weapon_status.text == "正在预览" and lobby._weapon_toggle.text == "浏览武器 ↑", "The weapon page still reads as an equipment change.")
	var copy := _texts(lobby)
	_check(copy.has("预览武器，不改变开局装备"), "The weapon page did not say preview leaves the loadout unchanged.")
	_check(copy.has("购买未开放"), "The shop still implies a purchase can sync.")
	_check(not copy.has("购买状态待同步"), "The shop still says purchase state is waiting to sync.")
	lobby._choose_server_tab("third")
	_check(lobby._enter_button.disabled and lobby._server_return.visible, "The empty server list still offered entry.")
	lobby._activate()
	lobby._server_return.pressed.emit()
	_check(starts == 0 and lobby._server_kind == "official", "Leaving the empty server list started a connection.")
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	lobby._choose_server_tab("third")
	lobby._input(escape)
	_check(lobby._server_kind == "official" and starts == 0, "Escape on the empty list did not return to the official row.")
	lobby._input(escape)
	_check(not lobby._servers_open and starts == 0, "Escape did not close the server list.")
	lobby.queue_free()


func _tint(tracer: Node3D) -> Color:
	var material := (tracer.get_child(1) as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	return material.albedo_color


func _texts(node: Node) -> PackedStringArray:
	var found := PackedStringArray()
	if node is Label:
		found.append((node as Label).text)
	for child in node.get_children():
		found.append_array(_texts(child))
	return found


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
