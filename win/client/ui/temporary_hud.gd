extends CanvasLayer
class_name TemporaryHud

signal connect_requested(host: String, port_text: String, key: String, world_id: String)
signal reconnect_requested
signal shop_exit_requested
signal buy_requested(item_id: String)
signal use_requested(item_id: String)
signal activity_action_requested(action: String, payload: Dictionary)
signal blueprint_selected(structure: String)
signal leave_requested
signal activity_cue_requested(cue: String)

const ShopPanelScript = preload("res://ui/shop_panel.gd")
const PlayerHudScript := preload("res://ui/player_hud.gd")
const PortraitPicker := preload("res://ui/respawn_character_picker.gd")
const ActivityStatusScript := preload("res://ui/activity_status.gd")
const ActivityControlsScript := preload("res://ui/activity_controls.gd")
const DeploymentStatusScript := preload("res://ui/deployment_status.gd")
const ActionNoticeQueue := preload("res://ui/action_notice_queue.gd")
const SquadPanelScript := preload("res://ui/squad_panel.gd")
const BlockUI := preload("res://ui/block_ui.gd")
const NOTICE_TEXT := Color("#f2f7ff")
const NOTICE_MUTED := Color("#b3c5d5")
const NOTICE_ACCENT := Color("#63ead2")
const NOTICE_WARNING := Color("#ffce78")
const NOTICE_SURFACE := Color("#161b3dea")
const NOTICE_EDGE := Color("#3a4488")
const NOTICE_PADDING_X := 12.0
const NOTICE_PADDING_Y := 7.0
const NOTICE_GAP := 7.0

var shop_panel := ShopPanelScript.new()
var compass := preload("res://ui/compass.gd").new()
var shop_prompt: Label
var bag := preload("res://ui/inventory_panel.gd").new()
var banner: Label
var readout: Label
var equipment_readout: Label
var host_box: LineEdit
var port_box: LineEdit
var key_box: LineEdit
var world_box: LineEdit
var activity_panel := ActivityControlsScript.new()
var _activity_primary := ""
var _activity_weapon := ""
var _activity_state: Dictionary = {}
var _last_activity_phase := ""
var _activity_role_prompt_pending := false
var build_wheel := preload("res://ui/build_wheel.gd").new()
var _player_status := PlayerHudScript.new()
var _activity_status := ActivityStatusScript.new()
var _deployment_status := DeploymentStatusScript.new()
var _squad := SquadPanelScript.new()
var _diagnostics: Control
var _action_notice: Label
var _secondary_action_notice: Label
var _action_notices := ActionNoticeQueue.new()
var _notice_font := SystemFont.new()
var _connection_layer: ColorRect
var _connection_title: Label
var _connection_detail: Label
var _connection_retry: Button
var _connection_return: Button
var _movement_keys := "W A S D"
var _interact_key := "F"
## Top-down HUD preset (F6 view): compact screen-aligned minimap and no
## heading strip; the objective pointer stays. Set by main every frame.
var top_down := false

func set_top_down(enabled: bool) -> void:
	if top_down == enabled:
		return
	top_down = enabled
	compass.set_top_down(enabled)
	var minimap := get_node_or_null("ACTIVITY_MINIMAP")
	if minimap != null:
		minimap.set("screen_flip", enabled)
		(minimap as Control).queue_redraw()

func build() -> void:
	name = "TEMPORARY_HUD"
	# Fit against the final world hints and compass target for this frame.
	process_priority = 20
	_notice_font.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Microsoft YaHei UI", "Noto Sans CJK JP"])
	_notice_font.font_weight = 600
	add_child(compass)
	add_child(_player_status)
	_build_diagnostics()
	_build_player_notices()
	add_child(_deployment_status)
	banner = Label.new()
	banner.text = Locale.tr_key("hud.development.version.automatically.enters.t.87c7f2")
	banner.position = Vector2(16, 141)
	_diagnostics.add_child(banner)
	add_child(_activity_status)
	add_child(_squad)
	_activity_status.cue_requested.connect(func(cue: String) -> void: activity_cue_requested.emit(cue))
	activity_panel.hide()
	add_child(activity_panel)
	activity_panel.action_requested.connect(func(action: String, payload: Dictionary) -> void: activity_action_requested.emit(action, payload))
	activity_panel.blueprint_selected.connect(func(structure: String) -> void: blueprint_selected.emit(structure))
	get_viewport().size_changed.connect(_fit_activity_panel)
	_fit_activity_panel()
	# Selection happens on right-button release in main.gd.  The wheel is
	# display-only, so it must never consume that release event.
	build_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_wheel.hide()
	add_child(build_wheel)
	readout = Label.new()
	readout.text = Locale.tr_key("hud.not.connected.f2f3e9")
	readout.position = Vector2(16, 51)
	_diagnostics.add_child(readout)
	equipment_readout = Label.new()
	equipment_readout.position = Vector2(16, 75)
	equipment_readout.add_theme_color_override("font_color", Color("9fe8ff"))
	_diagnostics.add_child(equipment_readout)
	host_box = _field("127.0.0.1", Vector2(16, 96))
	port_box = _field("17660", Vector2(180, 96))
	key_box = _field("slice-alpha", Vector2(300, 96))
	key_box.placeholder_text = Locale.tr_key("hud.visitors.2f7ccc")
	world_box = _field("map_20260731_121503", Vector2(460, 96))
	var connect := Button.new()
	connect.text = Locale.tr_key("hud.connect.7328de")
	# These are mouse-only development controls. Keeping keyboard focus here
	# makes Space (the jump key) activate a connection action mid-match.
	connect.focus_mode = Control.FOCUS_NONE
	connect.position = Vector2(720, 96)
	connect.pressed.connect(_emit_connect)
	_diagnostics.add_child(connect)
	var again := Button.new()
	again.text = Locale.tr_key("hud.reconnect.bac95e")
	again.focus_mode = Control.FOCUS_NONE
	again.position = Vector2(820, 96)
	again.pressed.connect(func() -> void: reconnect_requested.emit())
	_diagnostics.add_child(again)
	add_child(shop_panel)
	shop_panel.build()
	shop_panel.purchase_requested.connect(func(id: String) -> void: buy_requested.emit(id))
	shop_panel.exit_requested.connect(func() -> void: shop_exit_requested.emit())
	shop_prompt = _notice_label("SHOP_TRAVEL_NOTICE", 16, NOTICE_WARNING)
	shop_prompt.self_modulate.a = 0.0
	shop_prompt.show()
	add_child(bag)
	bag.hide()
	bag.use_requested.connect(func(id: String) -> void: use_requested.emit(id))
	_build_connection_layer()

func _build_diagnostics() -> void:
	_diagnostics = Control.new()
	_diagnostics.name = "DEVELOPMENT_DIAGNOSTICS"
	_diagnostics.mouse_filter = Control.MOUSE_FILTER_PASS
	_diagnostics.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_diagnostics.offset_bottom = 170
	var background := ColorRect.new()
	background.color = Color("#06101be8")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_diagnostics.add_child(background)
	add_child(_diagnostics)
	_diagnostics.hide()

func _build_player_notices() -> void:
	_action_notice = _notice_label("ACTION_NOTICE", 17, NOTICE_TEXT)
	_secondary_action_notice = _notice_label("SECONDARY_ACTION_NOTICE", 15, NOTICE_MUTED)

func _notice_label(node_name: String, pixels: int, tint: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.max_lines_visible = 2
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", _notice_font)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color(BlockUI.INK, 0.8))
	label.add_theme_color_override("font_color", tint)
	label.add_theme_constant_override("line_spacing", 2)
	label.add_theme_font_size_override("font_size", pixels)
	var box := StyleBoxFlat.new()
	box.bg_color = NOTICE_SURFACE
	box.border_color = NOTICE_EDGE
	box.set_border_width_all(2)
	box.border_width_bottom = 4
	box.set_corner_radius_all(2)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 1
	box.shadow_offset = Vector2(2, 3)
	box.content_margin_left = NOTICE_PADDING_X
	box.content_margin_right = NOTICE_PADDING_X
	box.content_margin_top = NOTICE_PADDING_Y
	box.content_margin_bottom = NOTICE_PADDING_Y
	label.add_theme_stylebox_override("normal", box)
	add_child(label)
	label.hide()
	return label

func _build_connection_layer() -> void:
	_connection_layer = ColorRect.new()
	_connection_layer.name = "CONNECTION_STATE"
	_connection_layer.color = Color("#06101bd9")
	_connection_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_connection_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_connection_layer)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connection_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 420
	var shell := StyleBoxFlat.new()
	shell.bg_color = Color("#161b3d")
	shell.border_color = NOTICE_ACCENT
	shell.set_border_width_all(2)
	shell.border_width_top = 4
	shell.border_width_bottom = 6
	shell.shadow_color = Color(0, 0, 0, 0.45)
	shell.shadow_size = 2
	shell.shadow_offset = Vector2(4, 6)
	shell.content_margin_left = 26
	shell.content_margin_right = 26
	shell.content_margin_top = 22
	shell.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", shell)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	_connection_title = Label.new()
	_connection_title.add_theme_font_size_override("font_size", 26)
	_connection_title.add_theme_color_override("font_color", NOTICE_TEXT)
	content.add_child(_connection_title)
	_connection_detail = Label.new()
	_connection_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_connection_detail.add_theme_color_override("font_color", NOTICE_MUTED)
	content.add_child(_connection_detail)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)
	_connection_retry = _connection_button(actions, Locale.tr_key("hud.reconnect.bac95e"))
	_connection_retry.pressed.connect(func() -> void: reconnect_requested.emit())
	_connection_return = _connection_button(actions, Locale.tr_key("settings.back.525f89"))
	_connection_return.pressed.connect(func() -> void: leave_requested.emit())
	_connection_layer.hide()

func _fit_activity_panel() -> void:
	activity_panel.fit(get_viewport().get_visible_rect().size, _diagnostics.visible)

func _connection_button(parent: Control, title: String) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 39
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(button)
	return button

func diagnostics_visible() -> bool:
	return _diagnostics.is_visible_in_tree()

func set_diagnostics_visible(value: bool) -> void:
	_diagnostics.visible = value
	activity_panel.set_developer_visible(value and OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") == "1")
	_activity_status.set_diagnostic_layout(value)
	_fit_activity_panel()

func toggle_diagnostics() -> void:
	set_diagnostics_visible(not _diagnostics.visible)

func show_action_notice(text: String, category: StringName = &"", actionable := false, replace_category := false) -> void:
	var priority := ActionNoticeQueue.Priority.ACTION_REQUIRED if actionable else ActionNoticeQueue.Priority.INFO
	_action_notices.push(text, category, priority, replace_category)
	_refresh_action_notices()
	_fit_transient_notices()

func _refresh_action_notices() -> void:
	var entries := _action_notices.visible_entries()
	var labels := [_action_notice, _secondary_action_notice]
	for index in labels.size():
		var label: Label = labels[index]
		label.visible = index < entries.size()
		if label.visible:
			var entry: Dictionary = entries[index]
			var caption := str(entry.text)
			if label.text != caption:
				label.text = caption
			var tint := NOTICE_WARNING if entry.priority == ActionNoticeQueue.Priority.ACTION_REQUIRED else (NOTICE_TEXT if index == 0 else NOTICE_MUTED)
			if label.get_theme_color("font_color") != tint:
				label.add_theme_color_override("font_color", tint)
				var style := label.get_theme_stylebox("normal") as StyleBoxFlat
				style.border_color = NOTICE_WARNING.darkened(0.38) if tint == NOTICE_WARNING else NOTICE_EDGE

func transient_notice_rects() -> Array[Rect2]:
	var visible_rects: Array[Rect2] = []
	for label: Label in [_action_notice, _secondary_action_notice, shop_prompt]:
		if is_instance_valid(label) and label.is_visible_in_tree() and label.self_modulate.a > 0.0:
			visible_rects.append(label.get_global_rect())
	return visible_rects

func _fit_transient_notices() -> void:
	var screen := get_viewport().get_visible_rect().size
	var top := 179.0 if _diagnostics.visible else 61.0
	var blockers := _notice_blockers(screen)
	var center_width := floorf(minf(440.0, screen.x * 0.48))
	var side_width := floorf(minf(300.0, screen.x * 0.29))
	var center_lane := Rect2(floorf((screen.x - center_width) * 0.5), top, center_width, maxf(0.0, screen.y * 0.43 - top))
	var side_height := maxf(0.0, screen.y * 0.72 - top)
	var lanes: Array[Rect2] = [center_lane,
		Rect2(screen.x - side_width - 16.0, top, side_width, side_height),
		Rect2(16.0, top, side_width, side_height)]
	for label: Label in [_action_notice, _secondary_action_notice]:
		if not label.visible:
			continue
		var frame := _place_notice(label, lanes, blockers)
		_apply_notice_frame(label, frame)
		if frame.has_area():
			blockers.append(frame.grow(NOTICE_GAP))
	_fit_shop_notice(screen, blockers)

func _notice_blockers(screen: Vector2) -> Array[Rect2]:
	var blockers: Array[Rect2] = []
	# Leave room at the center for the aim and its directional/interaction cues.
	blockers.append(Rect2(screen.x * 0.35, screen.y * 0.43, screen.x * 0.30, screen.y * 0.14))
	for node: Control in [_activity_status._stage_card, _activity_status._banner, _squad,
		activity_panel, get_node_or_null("NETWORK_SYNC_STATUS") as Control,
		get_node_or_null("FIRST_MATCH_GUIDE") as Control, get_node_or_null("WORLD_ACTION_HINT") as Control]:
		if is_instance_valid(node) and node.is_visible_in_tree():
			blockers.append(node.get_global_rect().grow(NOTICE_GAP))
	if compass._hint_visible:
		var extent := Vector2(62.0, 21.0) * compass._hint_scale()
		blockers.append(Rect2(compass._hint_center - extent, extent * 2.0).grow(NOTICE_GAP))
	if _player_status.is_visible_in_tree() and _player_status._hp > 0:
		var zoom := PlayerHudScript.hud_scale(screen)
		var margin := PlayerHudScript.DOCK_MARGIN * zoom
		var dock := PlayerHudScript.life_panel_rect(screen)
		var clearance := PlayerHudScript.DOCK_CLEARANCE * zoom
		dock.position.y -= clearance
		dock.size.y += clearance
		blockers.append(dock.grow(NOTICE_GAP))
		var conditions := get_node_or_null("COMBAT_CONDITIONS") as Control
		if is_instance_valid(conditions) and conditions.is_visible_in_tree():
			var reserved: float = conditions.reservation()
			if reserved > 0.0:
				blockers.append(Rect2(margin, dock.position.y - reserved, 263.0 * zoom, reserved).grow(NOTICE_GAP))
		var role := PlayerHudScript.role_lines(_player_status._weapon)
		if not role.is_empty():
			blockers.append(PlayerHudScript.role_card_rect(screen, _player_status._minimap_reserved, _player_status._minimap_compact).grow(NOTICE_GAP))
	return blockers

func _notice_size(label: Label, max_width: float) -> Vector2:
	var font_size := label.get_theme_font_size("font_size")
	var metrics: Array = label.get_meta(&"measured_text", [])
	if metrics.is_empty() or metrics[0] != label.text:
		var width := 0.0
		var lines := label.text.split("\n")
		for line in lines:
			width = maxf(width, _notice_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		metrics = [label.text, width, lines.size()]
		label.set_meta(&"measured_text", metrics)
	var desired_width := ceilf(float(metrics[1]) + NOTICE_PADDING_X * 2.0 + 2.0)
	var two_lines := int(metrics[2]) > 1 or desired_width > max_width
	var line_height := ceilf(_notice_font.get_height(font_size))
	return Vector2(minf(max_width, maxf(104.0, desired_width)), NOTICE_PADDING_Y * 2.0 + (line_height * 2.0 + 2.0 if two_lines else line_height))

func _place_notice(label: Label, lanes: Array[Rect2], blockers: Array[Rect2]) -> Rect2:
	for lane in lanes:
		var dimensions := _notice_size(label, lane.size.x)
		var frame := Rect2(Vector2(roundf(lane.get_center().x - dimensions.x * 0.5), lane.position.y), dimensions)
		for _attempt in blockers.size() + 1:
			var next_y := frame.position.y
			for occupied in blockers:
				if frame.intersects(occupied):
					next_y = maxf(next_y, ceilf(occupied.end.y))
			if next_y == frame.position.y:
				if lane.encloses(frame):
					return frame
				break
			frame.position.y = next_y
			if frame.end.y > lane.end.y:
				break
	return Rect2()

func _fit_shop_notice(screen: Vector2, blockers: Array[Rect2]) -> void:
	if shop_prompt.text.is_empty() or not shop_prompt.visible:
		_apply_notice_frame(shop_prompt, Rect2())
		return
	var use_hint := get_node_or_null("WORLD_ACTION_HINT") as Control
	if is_instance_valid(use_hint) and use_hint.is_visible_in_tree():
		_apply_notice_frame(shop_prompt, Rect2())
		return
	var width := floorf(minf(440.0, screen.x * 0.48))
	var dimensions := _notice_size(shop_prompt, width)
	var dock_top := screen.y - PlayerHudScript.vitals_recovery_inset(screen) - 8.0
	var top := roundf(maxf(screen.y * 0.58, dock_top - dimensions.y))
	var center := Rect2(floorf((screen.x - width) * 0.5), top, width, maxf(0.0, dock_top - top))
	var side_width := floorf(minf(300.0, screen.x * 0.29))
	var side_top := 61.0
	var lanes: Array[Rect2] = [center,
		Rect2(screen.x - side_width - 16.0, side_top, side_width, maxf(0.0, dock_top - side_top)),
		Rect2(16.0, side_top, side_width, maxf(0.0, dock_top - side_top))]
	_apply_notice_frame(shop_prompt, _place_notice(shop_prompt, lanes, blockers))

func _apply_notice_frame(label: Label, frame: Rect2) -> void:
	var alpha := 1.0 if frame.has_area() else 0.0
	if label.self_modulate.a != alpha:
		label.self_modulate.a = alpha
	if not frame.has_area():
		return
	if label.custom_maximum_size.x != frame.size.x:
		label.custom_maximum_size.x = frame.size.x
	if label.position != frame.position:
		label.position = frame.position
	if label.size != frame.size:
		label.size = frame.size

func show_player_phase(phase: String, hp: int = 0, activity: Dictionary = {}, player_id: String = "") -> void:
	_deployment_status.show_phase(phase, hp, activity, player_id)
	activity_panel.set_context(player_id, _activity_primary, _activity_weapon)
	var alive := phase == "Alive" and hp > 0
	_player_status.visible = alive
	_player_status.set_player_name(player_id)
	if not alive:
		_squad.hide()
	if not alive:
		activity_panel.hide()
	elif _activity_role_prompt_pending:
		_activity_role_prompt_pending = false
		activity_panel.open(true)

func show_spawn_pending() -> void:
	_deployment_status.show_spawn_pending()

func show_spawn_rejected(message: String) -> void:
	_deployment_status.show_spawn_rejected(message)

func spawn_request_pending() -> bool:
	return _deployment_status.spawn_request_pending()

func show_spawn_candidate(state: String) -> void:
	_deployment_status.show_spawn_candidate(state)

func show_vitals(hp: int, max_hp: int, armor_head: Variant, armor_body: Variant, satiety: int) -> void:
	_player_status.show_vitals(hp, max_hp, armor_head, armor_body, satiety)

func show_pack(counts: Dictionary) -> void:
	_player_status.show_pack(counts)

func set_reduced_flashing(enabled: bool) -> void:
	_player_status.set_reduced_flashing(enabled)

func show_weapon_slots(slot: int, primary: String, secondary: String) -> void:
	_player_status.show_weapon_slots(slot, primary, secondary)
	_activity_primary = primary

func show_reload_status(text: String) -> void:
	_player_status.show_reload_status(text)

func show_pending_weapon(slot: int) -> void:
	_player_status.show_pending_weapon(slot)

func show_connection_state(title: String, detail: String = "", can_retry := false, can_return := false, return_title := "") -> void:
	if return_title.is_empty():
		return_title = Locale.tr_key("settings.back.525f89")
	var had_actions := _connection_retry.visible or _connection_return.visible
	var move_focus := not _connection_layer.visible or not had_actions or (_connection_retry.has_focus() and not can_retry) or (_connection_return.has_focus() and not can_return)
	_connection_title.text = title
	_connection_detail.text = detail
	_connection_detail.visible = not detail.is_empty()
	_connection_retry.visible = can_retry
	_connection_return.visible = can_return
	_connection_return.text = return_title
	_connection_layer.show()
	if _connection_layer.get_index() != get_child_count() - 1:
		move_child(_connection_layer, -1)
	if move_focus and (can_retry or can_return):
		(_connection_retry if can_retry else _connection_return).grab_focus()

func connection_state_visible() -> bool:
	return _connection_layer.is_visible_in_tree()

func gameplay_notice_visible() -> bool:
	return (_action_notice.is_visible_in_tree() and _action_notice.self_modulate.a > 0.0) or _activity_status._banner.is_visible_in_tree()

func set_binding_labels(movement: String, interaction: String, reload: String, inventory: String, jump: String, sprint: String, slots: Array[String]) -> void:
	_movement_keys = movement
	_interact_key = interaction
	_player_status.set_reload_key(reload)
	_player_status.set_weapon_keys(slots)
	_player_status.set_inventory_key(inventory)
	bag.set_inventory_key(inventory)
	shop_panel.set_interact_key(interaction)
	activity_panel.set_interact_key(interaction)
	banner.text = Locale.tr_key("hud.development.version.move.run.jump.climb.le.f57be7") % [
		movement, sprint, jump, reload, " / ".join(slots), inventory, interaction,
	]

func clear_connection_state() -> void:
	_connection_layer.hide()

func clear_player_state() -> void:
	_deployment_status.reset()
	_player_status.clear()
	_player_status.hide()
	_squad.clear()
	_action_notices.reset()
	_refresh_action_notices()
	activity_panel.reset_session()
	_activity_primary = ""
	_activity_weapon = ""
	_activity_status.reset()
	_activity_state.clear()
	_last_activity_phase = ""
	_activity_role_prompt_pending = false
	hide_build_wheel()
	set_status(Locale.tr_key("hud.not.connected.f2f3e9"))
	set_diagnostics_visible(false)

func show_shop(inside: bool, alive: bool, state: Dictionary, gold: int) -> void:
	shop_panel.show_state(inside and alive, state, gold)
	shop_prompt.text = ""
	if not alive:
		return
	if inside:
		if shop_panel.visible:
			return
		elif state.get("near") != null:
			shop_prompt.text = Locale.tr_key("hud.view.counter.items.p.leave.store.130e07") % _interact_key
		else:
			shop_prompt.text = Locale.tr_key("hud.approach.the.counter.p.leave.the.store.97d9dc") % _movement_keys
		return
	var channel_ms := int(state.get("channelMs", 0))
	if channel_ms > 0:
		shop_prompt.text = Locale.tr_key("hud.entering.the.store.in.1f.seconds.tap.to.ca.21c524") % (channel_ms / 1000.0)
	elif bool(state.get("nearDoor", false)):
		shop_prompt.text = Locale.tr_key("hud.press.to.enter.the.store.from.the.entrance.165053") % _interact_key
	elif bool(state.get("stillReady", false)):
		shop_prompt.text = Locale.tr_key("hud.press.p.to.enter.the.store.0fa9ad")
	else:
		shop_prompt.text = Locale.tr_key("hud.stand.still.for.3.seconds.and.press.p.to.e.81a36d")

func set_status(text: String) -> void:
	readout.text = text

func show_squad(rows: Array) -> void:
	if not _player_status.visible:
		_squad.clear()
		return
	_squad.show_rows(rows)
	_place_squad()

func _fit_minimap(minimap: Control) -> void:
	var frame := PlayerHudScript.minimap_rect(get_viewport().get_visible_rect().size, top_down)
	if minimap.position != frame.position or minimap.size != frame.size:
		minimap.set_anchors_preset(Control.PRESET_TOP_LEFT)
		minimap.custom_minimum_size = Vector2.ZERO
		minimap.position = frame.position
		minimap.size = frame.size
		minimap.queue_redraw()

func _place_squad() -> void:
	var card := _activity_status._stage_card
	var top := 56.0
	if card.is_visible_in_tree():
		top = card.position.y + card.size.y * card.scale.y + 14.0
	var at := Vector2(16.0, roundf(top))
	if _squad.position != at:
		_squad.position = at
	if _squad.scale != card.scale:
		_squad.scale = card.scale

func _process(_delta: float) -> void:
	if _squad.visible:
		_place_squad()
	if _action_notice.visible:
		_refresh_action_notices()
	var minimap := get_node_or_null("ACTIVITY_MINIMAP") as Control
	if minimap != null:
		_fit_minimap(minimap)
	_player_status.reserve_minimap_space(minimap != null and minimap.is_visible_in_tree(), top_down)
	if _action_notice.visible or (shop_prompt.visible and not shop_prompt.text.is_empty()):
		_fit_transient_notices()
	elif shop_prompt.self_modulate.a > 0.0:
		_apply_notice_frame(shop_prompt, Rect2())

func show_activity_notice(message: Dictionary) -> void:
	_activity_status.show_notice(message)

func show_activity_state(state: Dictionary) -> void:
	_activity_status.show_state(state)
	if state.is_empty():
		activity_panel.reset_session()
		_activity_state.clear()
		_last_activity_phase = ""
		_activity_role_prompt_pending = false
		return
	var incoming_phase := str(state.get("phase", ""))
	if incoming_phase == "freeForAll" and _last_activity_phase != "freeForAll":
		activity_panel.hide()
	# Defer the role prompt until the player has spawned and can interact.
	if incoming_phase != "buildUp":
		_activity_role_prompt_pending = false
	elif _last_activity_phase != "buildUp":
		_activity_role_prompt_pending = OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") != "1"
	_last_activity_phase = incoming_phase
	_activity_state = state.duplicate(true)
	activity_panel.show_state(_activity_state)
	if build_wheel.visible:
		_build_wheel_context()

func toggle_activity_panel(near_ship: bool, is_guardian := false) -> bool:
	if activity_panel.visible:
		activity_panel.hide()
		return false
	if _last_activity_phase not in ["buildUp", "extraction"] or (not near_ship and not is_guardian):
		return false
	activity_panel.open(false, is_guardian)
	return true

func show_activity_action_error(code: String, detail: String) -> void:
	activity_panel.show_action_error(code, detail)

func show_build_wheel(at: Vector2) -> void:
	_build_wheel_context()
	build_wheel.open(at)

func _build_wheel_context() -> void:
	var canonical_developer := OS.get_environment("PIXELGAME_CANONICAL_DEV_LAUNCH") == "1"
	build_wheel.set_context(_activity_state, canonical_developer)

func hide_build_wheel() -> void:
	build_wheel.hide()

func preview_build_wheel_at(cursor: Vector2) -> void:
	build_wheel.preview(cursor)

func choose_build_wheel_at(cursor: Vector2) -> String:
	if not build_wheel.visible:
		return ""
	var index := build_wheel.index_at(cursor)
	var reason := build_wheel.unavailable_reason_at(cursor)
	hide_build_wheel()
	if index < 0:
		return ""
	if not reason.is_empty():
		show_action_notice("%s · %s" % [build_wheel.TITLES[index], reason], &"build_wheel", true, true)
		return ""
	var choice: String = build_wheel.IDS[index]
	blueprint_selected.emit(choice)
	return choice

func show_authority(player_id: String, tile_x: float, tile_y: float, tick: int, hp: int, gold: int, satiety: int, shop: String, inside: bool, note: String, phase: String, weapon: String, mag: int, reserve: int) -> void:
	var place := shop if inside else "world"
	readout.text = Locale.tr_key("hud.player.position.1f.1f.hp.gold.satiety.fram.c8939e") % [player_id, tile_x, tile_y, hp, gold, satiety, place, tick, phase, note]

func show_equipment(weapon: String, mag: int, reserve: int, activity_near_ship := false) -> void:
	_player_status.show_equipment(weapon, mag, reserve)
	_activity_weapon = weapon
	var weapon_name: String = preload("res://ui/loot_items.gd").title(weapon)
	var profession: String = {
		"activity_engineer_laser": Locale.tr_key("activity.controls.engineer.73ca2e"),
		"activity_engineer_builder": Locale.tr_key("activity.controls.engineer.73ca2e"),
		"activity_medic_smg": Locale.tr_key("activity.controls.medic.b75bbe"),
		"activity_medic_heal_pistol": Locale.tr_key("activity.controls.medic.b75bbe"),
		"activity_heavy_gatling": Locale.tr_key("activity.controls.armored.soldier.26c934"),
		"activity_technician_grenade": Locale.tr_key("activity.controls.tech.1c6e56"),
	}.get(weapon, "")
	equipment_readout.text = Locale.tr_key("hud.current.equipment.ammunition.c558c1") % [weapon_name, mag, reserve]
	if activity_near_ship and not profession.is_empty():
		equipment_readout.text = Locale.tr_key("hud.current.class.ammo.personal.weapons.are.te.e8705a") % [profession, weapon_name, mag, reserve]

func hide_bag() -> void:
	bag.hide()

func _field(value: String, at: Vector2) -> LineEdit:
	var box := LineEdit.new()
	box.text = value
	box.position = at
	box.size = Vector2(110, 28)
	_diagnostics.add_child(box)
	return box

func _emit_connect() -> void:
	connect_requested.emit(host_box.text, port_box.text, key_box.text, world_box.text)

var _portrait_skin := -1
var _portrait_host: Node

## The player card shows the deployed character (its live head portrait).
func set_player_skin(skin: int) -> void:
	var melee := "hammer" if skin == preload("res://presentation/voxel_character_art.gd").HAMMER_SKIN else ""
	if _player_status.melee_id != melee or bag.melee_id != melee:
		_player_status.melee_id = melee
		bag.melee_id = melee
		_player_status.queue_redraw()
		bag.queue_redraw()
	if skin == _portrait_skin or skin < 0 or skin >= PortraitPicker.CHOICES.size():
		return
	_portrait_skin = skin
	if is_instance_valid(_portrait_host):
		_portrait_host.queue_free()
	_portrait_host = Node.new()
	_portrait_host.name = "PortraitRender"
	add_child(_portrait_host)
	var accent: Color = PortraitPicker.CHOICES[skin][3]
	_player_status.set_portrait(PortraitPicker.render_portrait(_portrait_host, skin, accent, Vector2i(160, 160), true))
