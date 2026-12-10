extends Control

const ITEMS := preload("res://ui/loot_items.gd")
const BlockUI := preload("res://ui/block_ui.gd")
const PAPER := Color("#f2f7ff")
const MUTED := Color("#b3c5d5")
const EDGE := Color("#436172")
const PANEL := Color("#0b1524f0")
const TRACK := Color("#243849")
const MINT := Color("#63ead2")
const AMBER := Color("#ffca69")
const DANGER := Color("#ff6d77")
const RECOVERY := Color("#a8f3b1")
const RECOVERY_MERGE_MS := 220
const LOW_HEALTH_ENTER_PERCENT := 25
const LOW_HEALTH_EXIT_PERCENT := 30
const LOW_HEALTH_EDGE_ALPHA := 0.16
const LOW_HEALTH_EDGE_BAND := 0.018
const VITAL_CUE_MS := 150
const ARMOR_PARTS := ["head", "body"]
const SATIETY_MAX := 100
const SATIETY_TRACK := Vector2(76, 5)
var ARMOR_LABELS := [Locale.tr_key("hud.head.armor.241a8a"), Locale.tr_key("hud.body.armor.6374c8")]
const DOCK_HEIGHT := 96.0
const DOCK_MARGIN := 12.0
const DOCK_CLEARANCE := 28.0

var _font := SystemFont.new()
var _hp := 0
var _max_hp := 0
var _satiety := 0
var _armor: Array[String] = ["", ""]
var _armor_known: Array[bool] = [false, false]
var _armor_cue_until: Array[int] = [0, 0]
var _critical := false
var _critical_cue_until := 0
var _reduced_flashing := false
var _health_trail := 0.0
var _health_tween: Tween
var _recovery_from := 0
var _recovery_amount := 0
var _recovery_alpha := 0.0
var _recovery_at_ms := 0
var _recovery_tween: Tween
var _weapon := ""
var _mag := 0
var _reserve := 0
var _slot := 3
var _primary := ""
var _secondary := ""
## Slot 3: the Leader 03 hammer, or empty for every other character.
var melee_id := ""
var _minimap_reserved := false
var _minimap_compact := false
var _reload_status := ""
var _reload_key := "R"
var _weapon_keys: Array[String] = ["1", "2", "3"]
var _inventory_key := "Tab"
var _pack := {}
var _pending_slot := 0
var _player_name := ""
var _show_performance := true
var _performance_timer := Timer.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Microsoft YaHei UI", "Noto Sans CJK JP"])
	resized.connect(queue_redraw)
	set_process(false)
	# The frame-rate chip refreshes twice a second without a per-frame redraw.
	_performance_timer.wait_time = 0.5
	_performance_timer.timeout.connect(func() -> void:
		if _show_performance and _hp > 0:
			queue_redraw())
	add_child(_performance_timer)
	_performance_timer.start()

func show_vitals(hp: int, max_hp: int, armor_head: Variant, armor_body: Variant, satiety: int) -> void:
	var now := Time.get_ticks_msec()
	var armor_changed := _sync_armor(hp > 0 and max_hp > 0, [armor_head, armor_body], now)
	if hp == _hp and max_hp == _max_hp and not armor_changed and satiety == _satiety:
		return
	_sync_critical(hp, max_hp, now)
	if max_hp != _max_hp or hp != _hp:
		if _health_tween != null:
			_health_tween.kill()
		if hp < _hp and hp > 0 and max_hp == _max_hp:
			_health_trail = maxf(_health_trail, _hp)
			_health_tween = create_tween()
			_health_tween.tween_method(_set_health_trail, _health_trail, float(hp), 0.24).set_delay(0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			_health_trail = float(hp)
		if hp > _hp and _hp > 0 and max_hp == _max_hp:
			_show_recovery(hp)
		else:
			_clear_recovery()
	_hp = hp
	_max_hp = max_hp
	_satiety = satiety
	queue_redraw()

func _sync_armor(alive: bool, confirmed: Array, now: int) -> bool:
	var changed := false
	for index in ARMOR_PARTS.size():
		if not alive:
			changed = changed or _armor_known[index]
			_armor[index] = ""
			_armor_known[index] = false
			_armor_cue_until[index] = 0
			continue
		var item: Variant = confirmed[index]
		if not item is String or (not item.is_empty() and (not ITEMS.ARMOR.has(item) or not item.begins_with(ARMOR_PARTS[index] + "_"))):
			continue
		if _armor_known[index] and _armor[index] == item:
			continue
		if _armor_known[index] and _hp > 0:
			_armor_cue_until[index] = now + VITAL_CUE_MS
			set_process(true)
		_armor[index] = item
		_armor_known[index] = true
		changed = true
	return changed

func _sync_critical(hp: int, max_hp: int, now: int) -> void:
	var percent := hp * 100
	var critical := hp > 0 and max_hp > 0 and (percent < max_hp * LOW_HEALTH_EXIT_PERCENT if _critical else percent <= max_hp * LOW_HEALTH_ENTER_PERCENT)
	if not critical:
		_critical_cue_until = 0
	elif not _critical and _hp > 0 and _max_hp == max_hp and not _reduced_flashing:
		_critical_cue_until = now + VITAL_CUE_MS
		set_process(true)
	_critical = critical

func set_reduced_flashing(enabled: bool) -> void:
	if _reduced_flashing == enabled:
		return
	_reduced_flashing = enabled
	if enabled:
		_critical_cue_until = 0
	queue_redraw()

func _process(_delta: float) -> void:
	queue_redraw()
	var latest := maxi(_critical_cue_until, maxi(_armor_cue_until[0], _armor_cue_until[1]))
	if Time.get_ticks_msec() >= latest:
		set_process(false)

func _set_health_trail(value: float) -> void:
	_health_trail = value
	queue_redraw()

func _show_recovery(next_hp: int) -> void:
	var now := Time.get_ticks_msec()
	if _recovery_alpha <= 0.0 or now - _recovery_at_ms > RECOVERY_MERGE_MS:
		_recovery_from = _hp
		_recovery_amount = 0
	_recovery_amount += next_hp - _hp
	_recovery_at_ms = now
	if _recovery_tween != null:
		_recovery_tween.kill()
	_recovery_alpha = 1.0
	_recovery_tween = create_tween()
	_recovery_tween.tween_method(_set_recovery_alpha, 1.0, 0.0, 0.40).set_delay(0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _set_recovery_alpha(value: float) -> void:
	_recovery_alpha = value
	queue_redraw()

func _clear_recovery() -> void:
	if _recovery_tween != null:
		_recovery_tween.kill()
		_recovery_tween = null
	_recovery_alpha = 0.0
	_recovery_amount = 0

func set_reload_key(label: String) -> void:
	if label != _reload_key:
		_reload_key = label
		queue_redraw()

func set_weapon_keys(labels: Array[String]) -> void:
	if labels.size() == 3 and labels != _weapon_keys:
		_weapon_keys = labels.duplicate()
		queue_redraw()

func show_equipment(weapon: String, mag: int, reserve: int) -> void:
	if weapon == _weapon and mag == _mag and reserve == _reserve:
		return
	_weapon = weapon
	_mag = mag
	_reserve = reserve
	queue_redraw()

func show_weapon_slots(slot: int, primary: String, secondary: String) -> void:
	if slot == _slot and primary == _primary and secondary == _secondary:
		return
	_slot = slot
	_primary = primary
	_secondary = secondary
	queue_redraw()

func show_reload_status(text: String) -> void:
	if text == _reload_status:
		return
	_reload_status = text
	queue_redraw()

func show_pack(counts: Dictionary) -> void:
	_pack = counts.duplicate()
	queue_redraw()

func set_inventory_key(key: String) -> void:
	if key == _inventory_key or key.is_empty():
		return
	_inventory_key = key
	queue_redraw()

func show_pending_weapon(slot: int) -> void:
	if slot != _pending_slot:
		_pending_slot = slot
		queue_redraw()

func reserve_minimap_space(value: bool, compact := false) -> void:
	if _minimap_reserved != value or _minimap_compact != compact:
		_minimap_reserved = value
		_minimap_compact = compact
		queue_redraw()

func clear() -> void:
	show_vitals(0, 0, "", "", 0)
	_clear_recovery()
	show_equipment("", 0, 0)
	show_weapon_slots(3, "", "")
	show_reload_status("")
	show_pending_weapon(0)
	show_pack({})
	reserve_minimap_space(false)

static func hud_scale(view_size: Vector2) -> float:
	var fitted := clampf(minf(view_size.y / 790.0, view_size.x / 1280.0), 0.83, 1.55)
	if view_size.y < 400.0:
		fitted = minf(fitted, 72.0 / (DOCK_MARGIN + DOCK_HEIGHT + DOCK_CLEARANCE))
	return fitted

static func vitals_recovery_inset(view_size: Vector2) -> float:
	var zoom := hud_scale(view_size)
	return (DOCK_MARGIN + DOCK_HEIGHT + DOCK_CLEARANCE) * zoom

static func life_panel_rect(view_size: Vector2) -> Rect2:
	var zoom := hud_scale(view_size)
	var margin := DOCK_MARGIN * zoom
	var height := DOCK_HEIGHT * zoom
	return Rect2(margin, view_size.y - margin - height, maxf(0.0, view_size.x - margin * 2.0), height)

static func role_lines(weapon: String) -> PackedStringArray:
	var copy: Array = {
		"engineer": ["activity.controls.engineer.73ca2e", "hud.build.defend.8c7a94"],
		"medic": ["activity.controls.medic.b75bbe", "hud.treatment.support.b4bc1a"],
		"heavy": ["activity.controls.armored.soldier.26c934", "hud.sustained.fire.2dd9bf"],
		"technician": ["activity.controls.tech.1c6e56", "hud.artillery.firepower.952524"],
	}.get(role_of(weapon), [])
	if copy.is_empty():
		return PackedStringArray()
	return PackedStringArray([Locale.tr_key(str(copy[0])), Locale.tr_key(str(copy[1]))])

func low_health_frame_alpha() -> float:
	return LOW_HEALTH_EDGE_ALPHA if _critical else 0.0

func satiety_fill() -> float:
	return SATIETY_TRACK.x * clampf(float(_satiety) / float(SATIETY_MAX), 0.0, 1.0)

func armor_caption(index: int) -> String:
	if not _armor_known[index]:
		return "…"
	if _armor[index].is_empty():
		return Locale.tr_key("hud.re.verification.of.ballot.paper.account.82ca4a")
	return Locale.tr_key("hud.level.3e0ed2") % _armor[index].right(1)

func armor_outline_dashed(index: int) -> bool:
	return _armor_known[index] and _armor[index].is_empty()

static func low_health_rects(view_size: Vector2) -> Array[Rect2]:
	var band := view_size.y * LOW_HEALTH_EDGE_BAND
	var middle := view_size.y - band * 2.0
	return [
		Rect2(0.0, 0.0, view_size.x, band),
		Rect2(0.0, view_size.y - band, view_size.x, band),
		Rect2(0.0, band, band, middle),
		Rect2(view_size.x - band, band, band, middle),
	]

func _draw() -> void:
	if _max_hp <= 0 or _hp <= 0:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _critical:
		var tint := Color(DANGER, LOW_HEALTH_EDGE_ALPHA)
		for rect in low_health_rects(size):
			draw_rect(rect, tint)
	var zoom := hud_scale(size)
	_draw_dock(life_panel_rect(size), zoom)
	_draw_role(zoom)
	_draw_performance(zoom)

## Player card on the left, hotbar in the middle, action keys on the right.
## Everything stays inside life_panel_rect() so notice placement is unchanged.
func _draw_dock(dock: Rect2, zoom: float) -> void:
	var now := Time.get_ticks_msec()
	var card := player_card_rect(size)
	BlockUI.panel(self, card, zoom, BlockUI.RED if _critical else BlockUI.MINT, true)
	var inner := card.grow(-8.0 * zoom)
	inner.size.y -= 3.0 * zoom
	var portrait_size := inner.size.y
	var portrait := Rect2(inner.position, Vector2(portrait_size, portrait_size))
	_draw_portrait(portrait, zoom)
	var cue := _cue_strength(_critical_cue_until, now)
	if _critical and cue > 0.0 and not _reduced_flashing:
		draw_rect(portrait.grow(3.0 * zoom), Color(DANGER, 0.85 * cue), false, 2.0 * zoom)
	var info_x := portrait.end.x + 10.0 * zoom
	var info_w := inner.end.x - info_x
	var name_y := inner.position.y + 14.0 * zoom
	var title := Locale.tr_key("hud.life.threatening.e1614a") if _critical else (_player_name if not _player_name.is_empty() else Locale.tr_key("hud.local.player.a29053"))
	BlockUI.text(self, title, Vector2(info_x, name_y), roundi(15.0 * zoom), DANGER if _critical else PAPER, info_w)
	var role := role_lines(_weapon)
	if not role.is_empty():
		BlockUI.text(self, role[0], Vector2(info_x, name_y), roundi(12.0 * zoom), Color(BlockUI.GOLD, 0.95), info_w, HORIZONTAL_ALIGNMENT_RIGHT)
	# Health row: cross glyph, meter, value.
	var row_y := name_y + 9.0 * zoom
	var icon := 14.0 * zoom
	BlockUI.tile(self, Rect2(info_x, row_y, icon, icon), zoom, Color("#1d7a3c") if not _critical else Color("#8a1f2e"), Color.TRANSPARENT)
	BlockUI.glyph(self, "cross", Rect2(info_x + 2.0 * zoom, row_y + 1.5 * zoom, icon - 4.0 * zoom, icon - 4.0 * zoom), PAPER)
	var hp_bar := Rect2(info_x + icon + 6.0 * zoom, row_y + 1.0 * zoom, info_w - icon - 6.0 * zoom, 12.0 * zoom)
	var current := clampf(float(_hp) / float(maxi(_max_hp, 1)), 0.0, 1.0)
	var trail := clampf(_health_trail / float(maxi(_max_hp, 1)), 0.0, 1.0)
	BlockUI.meter(self, hp_bar, current, DANGER if _critical else BlockUI.GREEN, zoom, trail, Color("#c9564f"), 10)
	if _recovery_alpha > 0.0:
		var start := clampf(float(_recovery_from) / float(maxi(_max_hp, 1)), 0.0, current)
		draw_rect(Rect2(hp_bar.position.x + hp_bar.size.x * start, hp_bar.position.y, hp_bar.size.x * (current - start), hp_bar.size.y), Color(RECOVERY, _recovery_alpha))
		BlockUI.text(self, Locale.tr_key("hud.hp.749043") % _recovery_amount, Vector2(card.position.x + 8.0 * zoom, card.position.y - 10.0 * zoom), roundi(14.0 * zoom), Color(RECOVERY, _recovery_alpha))
	BlockUI.text(self, "%d / %d" % [_hp, _max_hp], Vector2(hp_bar.position.x, hp_bar.end.y - 2.0 * zoom), roundi(11.0 * zoom), PAPER, hp_bar.size.x - 4.0 * zoom, HORIZONTAL_ALIGNMENT_RIGHT)
	# Satiety row.
	var sat_y := hp_bar.end.y + 8.0 * zoom
	BlockUI.tile(self, Rect2(info_x, sat_y, icon, icon), zoom, Color("#255a8a"), Color.TRANSPARENT)
	draw_circle(Vector2(info_x + icon * 0.5, sat_y + icon * 0.42), icon * 0.28, Color("#ffcf7a"))
	var sat_bar := Rect2(hp_bar.position.x, sat_y + 3.0 * zoom, hp_bar.size.x, 7.0 * zoom)
	BlockUI.meter(self, sat_bar, clampf(float(_satiety) / float(SATIETY_MAX), 0.0, 1.0), Color("#62b8ff"), zoom)
	BlockUI.text(self, Locale.tr_key("hud.satiety.943e6a"), Vector2(sat_bar.position.x, sat_bar.end.y + 13.0 * zoom), roundi(11.0 * zoom), Color("#9fd2ff"), sat_bar.size.x)
	BlockUI.text(self, "%d / %d" % [_satiety, SATIETY_MAX], Vector2(sat_bar.position.x, sat_bar.end.y + 13.0 * zoom), roundi(11.0 * zoom), Color("#9fd2ff"), sat_bar.size.x, HORIZONTAL_ALIGNMENT_RIGHT)
	# Armour bricks sit beside the card.
	var chip := 40.0 * zoom
	var chip_x := card.end.x + 10.0 * zoom
	var chip_y := card.end.y - chip - 3.0 * zoom
	_draw_armor_chip(0, Rect2(chip_x, chip_y, chip, chip), zoom, now)
	_draw_armor_chip(1, Rect2(chip_x + chip + 8.0 * zoom, chip_y, chip, chip), zoom, now)
	var button_w := 62.0 * zoom
	var button_gap := 8.0 * zoom
	var actions_w := button_w * 3.0 + button_gap * 2.0
	var actions_x := dock.end.x - actions_w
	_draw_hotbar(dock, zoom, chip_x + chip * 2.0 + 24.0 * zoom, actions_x - 18.0 * zoom)
	_draw_actions(dock, zoom, actions_x, button_w, button_gap)

static func player_card_rect(view_size: Vector2) -> Rect2:
	var zoom := hud_scale(view_size)
	var dock := life_panel_rect(view_size)
	var height := 78.0 * zoom
	return Rect2(dock.position.x, dock.end.y - height, 262.0 * zoom, height)

## The deployed character's own head-and-shoulders portrait (set_portrait),
## so the card matches the skin the player chose.
var _portrait: Texture2D

func set_portrait(texture: Texture2D) -> void:
	_portrait = texture
	queue_redraw()

## The live portrait when there is one; otherwise (no renderer, e.g. headless)
## a voxel helmet built from bricks.
func _draw_portrait(rect: Rect2, zoom: float) -> void:
	BlockUI.tile(self, rect, zoom, Color("#2a3170"), Color.TRANSPARENT)
	if _portrait != null:
		draw_texture_rect(_portrait, rect.grow(-2.0 * zoom), false)
		return
	var o := rect.position
	var w := rect.size.x
	var cell := w / 10.0
	var rows := [
		"...RRRR...",
		"..RRRRRR..",
		".RRRRRRRR.",
		".RRhhhhRR.",
		".RRhVVhRR.",
		".RRhhhhRR.",
		"..RRRRRR..",
		".DDDDDDDD.",
		"DDDPPPPDDD",
	]
	var tones := {"R": Color("#e8323c"), "h": Color("#1c1f33"), "V": Color("#68e6ff"), "D": Color("#a3172a"), "P": Color("#4a3a7a")}
	for y in rows.size():
		var line: String = rows[y]
		for x in line.length():
			var key := line[x]
			if tones.has(key):
				var c: Color = tones[key]
				var cube := Rect2(o + Vector2(x, y + 0.6) * cell, Vector2(cell, cell))
				draw_rect(cube, c)
				draw_rect(Rect2(cube.position, Vector2(cell, maxf(1.0, cell * 0.22))), c.lightened(0.25))

func _draw_meter(bar: Rect2, fill: float, trail: float, fill_color: Color, trail_color: Color) -> void:
	BlockUI.meter(self, bar, fill, fill_color, 1.0, trail, trail_color)

func _draw_armor_chip(index: int, rect: Rect2, zoom: float, now: int) -> void:
	var live := not _reduced_flashing and _cue_strength(_armor_cue_until[index], now) > 0.0
	var empty := armor_outline_dashed(index)
	BlockUI.tile(self, rect, zoom, Color("#1b2150"), AMBER if live else Color.TRANSPARENT, 2.0 if live else 0.0)
	if empty:
		_stroke_rect(rect.grow(-3.0 * zoom), MUTED, true)
	var item := _armor[index] if _armor_known[index] and not _armor[index].is_empty() else ("head" if index == 0 else "body")
	_icon(item, Rect2(rect.position + Vector2(5.0, 3.0) * zoom, rect.size - Vector2(10.0, 16.0) * zoom))
	BlockUI.text(self, armor_caption(index), Vector2(rect.position.x, rect.end.y - 4.0 * zoom), roundi(10.0 * zoom), AMBER if live else PAPER, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_hotbar(dock: Rect2, zoom: float, left: float, right: float) -> void:
	var gap := 6.0 * zoom
	var slot := minf(60.0 * zoom, maxf(0.0, (right - left - gap * 7.0) / 8.0))
	var used := slot * 8.0 + gap * 7.0
	# Centre on the screen when there is room, as in the art direction.
	var x := clampf(size.x * 0.5 - used * 0.5, left, maxf(left, right - used))
	var y := dock.end.y - slot - 3.0 * zoom
	var tray := Rect2(x - 7.0 * zoom, y - 7.0 * zoom, used + 14.0 * zoom, slot + 14.0 * zoom)
	BlockUI.panel(self, tray, zoom, Color.TRANSPARENT, false, 0.72)
	for index in 8:
		var entry: Dictionary = _hotbar_entry(index)
		var rect := Rect2(x, y, slot, slot - 2.0 * zoom)
		var active := int(entry.get("slot", 0)) == _slot and int(entry.get("slot", 0)) > 0
		var pending := int(entry.get("slot", 0)) == _pending_slot and _pending_slot > 0
		var base := Color("#2b3478") if active else Color("#1a1f4a")
		var edge := AMBER if pending else BlockUI.GOLD
		BlockUI.tile(self, rect, zoom, base, edge, 2.0 if active or pending else 0.0)
		BlockUI.text(self, str(entry.get("key", "")), Vector2(rect.position.x + 4.0 * zoom, rect.position.y + 12.0 * zoom), roundi(11.0 * zoom), BlockUI.GOLD if active or pending else MUTED)
		var item := str(entry.get("item", ""))
		var icon_rect := Rect2(rect.position.x + 6.0 * zoom, rect.position.y + 13.0 * zoom, rect.size.x - 12.0 * zoom, rect.size.y - 30.0 * zoom)
		if not item.is_empty() and icon_rect.size.y > 6.0:
			_icon(item, icon_rect)
		var detail := str(entry.get("detail", ""))
		if not detail.is_empty():
			BlockUI.text(self, detail, Vector2(rect.position.x, rect.end.y - 6.0 * zoom), roundi(11.0 * zoom), PAPER, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		x += slot + gap

func _hotbar_entry(index: int) -> Dictionary:
	if index < 3:
		var item := str([_primary, _secondary, melee_id][index])
		var detail := ""
		if index + 1 == _slot and item == _weapon and _weapon != "hammer":
			detail = "%d/%d" % [_mag, _reserve]
		elif index + 1 == _slot and not _equipment_status().is_empty():
			detail = _equipment_status()
		return {"key": _weapon_keys[index], "item": item, "detail": detail, "slot": index + 1}
	var packs := ["apple", "food", "bakedApple", "wood", "grass"]
	var item := str(packs[index - 3])
	var count := int(_pack.get(item, 0))
	return {"key": str(index + 1), "item": item if count > 0 else "", "detail": "×%d" % count if count > 0 else "", "slot": 0}

func _draw_actions(dock: Rect2, zoom: float, origin_x: float, button_w: float, gap: float) -> void:
	var actions: Array[Dictionary] = [
		{"key": Locale.tr_key("hud.right.key.1a4af9"), "label": Locale.tr_key("hud.upgrade.858f36"), "icon": "build"},
		{"key": _inventory_key, "label": Locale.tr_key("loot.backpack.ff3d08"), "icon": "bag"},
		{"key": "P", "label": Locale.tr_key("lobby.woo44commerce.83eff4"), "icon": "shop"},
	]
	var button_h := minf(dock.size.y - 10.0 * zoom, 60.0 * zoom)
	var y := dock.end.y - button_h - 3.0 * zoom
	var x := origin_x
	for action in actions:
		var rect := Rect2(x, y, button_w, button_h)
		BlockUI.panel(self, rect, zoom)
		# Key cap in the top-left corner, icon in the middle, name underneath.
		var label := short_key_label(str(action["key"]))
		var cap := Rect2(rect.position.x + 4.0 * zoom, rect.position.y + 4.0 * zoom, BlockUI.keycap_width(label, zoom), 15.0 * zoom)
		BlockUI.keycap(self, cap, label, zoom)
		var icon_size := minf(rect.size.x - 30.0 * zoom, rect.size.y - 36.0 * zoom)
		if icon_size > 8.0:
			var icon := Rect2(rect.position.x + (rect.size.x - icon_size) * 0.5, cap.end.y + 2.0 * zoom, icon_size, icon_size)
			BlockUI.glyph(self, str(action["icon"]), icon, Color("#d7e4ff"))
		BlockUI.text(self, str(action["label"]), Vector2(rect.position.x + 2.0 * zoom, rect.end.y - 7.0 * zoom), roundi(11.0 * zoom), PAPER, rect.size.x - 4.0 * zoom, HORIZONTAL_ALIGNMENT_CENTER)
		x += button_w + gap

## Key caps have room for a few characters; long names get a standard short form.
static func short_key_label(label: String) -> String:
	var lower := label.to_lower()
	if lower.contains("right") and lower.contains("mouse"):
		return "RMB"
	if lower.contains("left") and lower.contains("mouse"):
		return "LMB"
	return label if label.length() <= 5 else label.left(4)

func _draw_action_icon(kind: String, rect: Rect2, tint: Color) -> void:
	BlockUI.glyph(self, "bag" if kind == "pack" else kind, rect, tint)

## Profession roster: today's roles, with the player's current one lit.
const ROLE_ORDER := ["engineer", "heavy", "medic", "technician"]

static func role_of(weapon: String) -> String:
	if weapon.begins_with("activity_engineer"):
		return "engineer"
	if weapon.begins_with("activity_medic"):
		return "medic"
	if weapon == "activity_heavy_gatling":
		return "heavy"
	if weapon == "activity_technician_grenade":
		return "technician"
	return ""

static func role_card_rect(view_size: Vector2, minimap_reserved: bool, compact := false) -> Rect2:
	var zoom := hud_scale(view_size)
	var width := 252.0 * zoom
	var height := (34.0 + ROLE_ORDER.size() * 27.0 + 6.0) * zoom
	var top := (minimap_bottom(view_size, compact) + 12.0) if minimap_reserved else 64.0 * zoom
	return Rect2(view_size.x - DOCK_MARGIN * zoom - width, top, width, height)

func _draw_role(zoom: float) -> void:
	var current := role_of(_weapon)
	if current.is_empty():
		return
	var card := role_card_rect(size, _minimap_reserved, _minimap_compact)
	BlockUI.panel(self, card, zoom, BlockUI.GOLD, true)
	var pad := 10.0 * zoom
	BlockUI.glyph(self, "build", Rect2(card.position + Vector2(pad, 10.0 * zoom), Vector2(14, 14) * zoom), BlockUI.GOLD)
	BlockUI.text(self, Locale.tr_key("hud.active.occupation.7779d6"), card.position + Vector2(pad + 20.0 * zoom, 22.0 * zoom), roundi(14.0 * zoom), PAPER)
	var row_y := card.position.y + 32.0 * zoom
	var meta := {
		"engineer": ["wrench", Color("#3f8cff"), "activity.controls.engineer.73ca2e", "hud.build.defend.8c7a94"],
		"heavy": ["ammo", Color("#ff8a2a"), "activity.controls.armored.soldier.26c934", "hud.sustained.fire.2dd9bf"],
		"medic": ["cross", Color("#37c95a"), "activity.controls.medic.b75bbe", "hud.treatment.support.b4bc1a"],
		"technician": ["grenade", Color("#b06bff"), "activity.controls.tech.1c6e56", "hud.artillery.firepower.952524"],
	}
	for role in ROLE_ORDER:
		var info: Array = meta[role]
		var lit: bool = role == current
		var row := Rect2(card.position.x + 6.0 * zoom, row_y, card.size.x - 12.0 * zoom, 24.0 * zoom)
		if lit:
			draw_rect(row, Color(BlockUI.GOLD, 0.16))
			draw_rect(Rect2(row.position, Vector2(3.0 * zoom, row.size.y)), BlockUI.GOLD)
		var badge := Rect2(row.position + Vector2(8.0 * zoom, 3.0 * zoom), Vector2(18, 18) * zoom)
		var tint: Color = info[1]
		BlockUI.tile(self, badge, zoom, tint if lit else tint.darkened(0.5), Color.TRANSPARENT)
		BlockUI.glyph(self, str(info[0]), badge.grow(-3.0 * zoom), PAPER if lit else MUTED)
		BlockUI.text(self, Locale.tr_key(str(info[2])), Vector2(badge.end.x + 8.0 * zoom, row.position.y + 17.0 * zoom), roundi(13.0 * zoom), PAPER if lit else MUTED, 118.0 * zoom)
		BlockUI.text(self, Locale.tr_key(str(info[3])), Vector2(badge.end.x + 8.0 * zoom, row.position.y + 17.0 * zoom), roundi(11.0 * zoom), Color("#9fd2ff") if lit else BlockUI.DIM, row.end.x - badge.end.x - 14.0 * zoom, HORIZONTAL_ALIGNMENT_RIGHT, false)
		row_y += 27.0 * zoom

## The minimap sits in the top-right corner under the frame-rate chip and
## grows with the HUD scale; the profession card stacks below it.
## In top-down the camera already shows the surroundings, so the map shrinks
## to an overview (compact).
const MINIMAP_EDGE := 180.0
const MINIMAP_COMPACT_EDGE := 132.0

static func minimap_rect(view_size: Vector2, compact := false) -> Rect2:
	var zoom := hud_scale(view_size)
	var edge := roundf((MINIMAP_COMPACT_EDGE if compact else MINIMAP_EDGE) * zoom)
	return Rect2(view_size.x - DOCK_MARGIN * zoom - edge, roundf(44.0 * zoom), edge, edge)

static func minimap_bottom(view_size: Vector2, compact := false) -> float:
	return minimap_rect(view_size, compact).end.y

## Small frame-rate chip in the top-right corner.
func _draw_performance(zoom: float) -> void:
	if not _show_performance:
		return
	var label := "FPS %d" % roundi(Engine.get_frames_per_second())
	var width := BlockUI.text_width(label, roundi(12.0 * zoom)) + 16.0 * zoom
	var chip := Rect2(size.x - DOCK_MARGIN * zoom - width, 12.0 * zoom, width, 22.0 * zoom)
	BlockUI.panel(self, chip, zoom, Color.TRANSPARENT, false, 0.75)
	BlockUI.text_center(self, label, Rect2(chip.position, chip.size - Vector2(0, 3.0 * zoom)), roundi(12.0 * zoom), BlockUI.GREEN)

func set_player_name(value: String) -> void:
	var shown := value
	if shown.begins_with("dev-"):
		shown = "Player-" + shown.substr(4, 4).to_upper()
	if shown != _player_name:
		_player_name = shown
		queue_redraw()

func set_performance_visible(value: bool) -> void:
	_show_performance = value
	queue_redraw()

static func _cue_strength(deadline: int, now: int) -> float:
	return clampf(float(deadline - now) / float(VITAL_CUE_MS), 0.0, 1.0)

func _equipment_status() -> String:
	var melee := _weapon == "hammer"
	if _pending_slot > 0 and (melee or _reload_status.is_empty()):
		return Locale.tr_key("inventory.zapping.72421a")
	if melee:
		return Locale.tr_key("lobby.melee.404d12")
	if not _reload_status.is_empty():
		return _reload_status
	if _mag == 0:
		return Locale.tr_key("hud.reload.d40c6a") % _reload_key if _reserve > 0 else Locale.tr_key("hud.out.of.ammo.00aa54")
	return Locale.tr_key("hud.no.spare.ammo.b4168a") if _reserve == 0 else ""

func _stroke_rect(rect: Rect2, color: Color, dashed: bool) -> void:
	if not dashed:
		draw_rect(rect, color, false, 1.0)
		return
	_dash_line(rect.position, Vector2(rect.end.x, rect.position.y), color)
	_dash_line(Vector2(rect.position.x, rect.end.y), rect.end, color)
	_dash_line(rect.position, Vector2(rect.position.x, rect.end.y), color)
	_dash_line(Vector2(rect.end.x, rect.position.y), rect.end, color)

func _dash_line(start: Vector2, finish: Vector2, color: Color) -> void:
	var travel := finish - start
	var length := travel.length()
	if length <= 0.1:
		return
	var direction := travel / length
	var covered := 0.0
	while covered < length:
		var end := minf(covered + 4.0, length)
		draw_line(start + direction * covered, start + direction * end, color, 1.0)
		covered += 7.0

func _panel(rect: Rect2, accent: Color) -> void:
	draw_rect(rect, PANEL)
	draw_rect(rect, EDGE, false, 1.0)
	draw_rect(Rect2(rect.position, Vector2(48, 2)), accent)

func _icon(item: String, rect: Rect2) -> void:
	draw_texture_rect(ITEMS.icon(item), rect, false)

func _text(value: String, at: Vector2, pixels: int, tint: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(_font, at, value, align, width, pixels, tint)
