extends Control

const ITEMS := preload("res://ui/loot_items.gd")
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
const ARMOR_LABELS := ["头甲", "身甲"]
const DOCK_HEIGHT := 96.0
const DOCK_MARGIN := 12.0
const DOCK_CLEARANCE := 28.0
const ROLE_COPY := {
	"activity_engineer_laser": ["工程师", "建造 / 防御"],
	"activity_engineer_hammer": ["工程师", "建造 / 防御"],
	"activity_medic_smg": ["医疗兵", "治疗 / 支援"],
	"activity_medic_heal_pistol": ["医疗兵", "治疗 / 支援"],
	"activity_heavy_gatling": ["装甲兵", "持续火力"],
	"activity_technician_grenade": ["技术员", "炮台 / 火力"],
}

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
var _minimap_reserved := false
var _reload_status := ""
var _reload_key := "R"
var _weapon_keys: Array[String] = ["1", "2", "3"]
var _inventory_key := "Tab"
var _pack := {}
var _pending_slot := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Microsoft YaHei"])
	resized.connect(queue_redraw)
	set_process(false)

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

func reserve_minimap_space(value: bool) -> void:
	if _minimap_reserved != value:
		_minimap_reserved = value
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
	var copy: Array = ROLE_COPY.get(weapon, [])
	if copy.is_empty():
		return PackedStringArray()
	return PackedStringArray([str(copy[0]), str(copy[1])])

func low_health_frame_alpha() -> float:
	return LOW_HEALTH_EDGE_ALPHA if _critical else 0.0

func satiety_fill() -> float:
	return SATIETY_TRACK.x * clampf(float(_satiety) / float(SATIETY_MAX), 0.0, 1.0)

func armor_caption(index: int) -> String:
	if not _armor_known[index]:
		return "…"
	if _armor[index].is_empty():
		return "空"
	return "%s级" % _armor[index].right(1)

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

func _draw_dock(dock: Rect2, zoom: float) -> void:
	var now := Time.get_ticks_msec()
	var accent := DANGER if _critical else Color("#3ddc84")
	draw_rect(dock, Color("#10192bcc"))
	draw_rect(dock, Color("#2a4660"), false, maxf(1.0, zoom))
	draw_rect(Rect2(dock.position, Vector2(dock.size.x, 2.0 * zoom)), Color("#39c6e0"))
	var portrait_size := minf(64.0 * zoom, dock.size.y - 16.0 * zoom)
	var portrait := Rect2(dock.position + Vector2(12.0 * zoom, (dock.size.y - portrait_size) * 0.5), Vector2(portrait_size, portrait_size))
	_draw_portrait(portrait, zoom)
	var cue := _cue_strength(_critical_cue_until, now)
	if _critical and cue > 0.0 and not _reduced_flashing:
		draw_rect(portrait.grow(2.0), Color(DANGER, 0.85 * cue), false, 2.0)
	var info_x := portrait.end.x + 12.0 * zoom
	var block_top := portrait.position.y + 4.0 * zoom
	_text("生命危急" if _critical else "本地玩家", Vector2(info_x, block_top + 15.0 * zoom), roundi(15.0 * zoom), DANGER if _critical else PAPER)
	var bar_w := 118.0 * zoom
	var hp_bar := Rect2(info_x, block_top + 22.0 * zoom, bar_w, 8.0 * zoom)
	var current := clampf(float(_hp) / float(maxi(_max_hp, 1)), 0.0, 1.0)
	var trail := clampf(_health_trail / float(maxi(_max_hp, 1)), 0.0, 1.0)
	_draw_meter(hp_bar, current, trail, accent, Color("#a75e55"))
	if _recovery_alpha > 0.0:
		var start := clampf(float(_recovery_from) / float(maxi(_max_hp, 1)), 0.0, current)
		draw_rect(Rect2(hp_bar.position.x + hp_bar.size.x * start, hp_bar.position.y, hp_bar.size.x * (current - start), hp_bar.size.y), Color(RECOVERY, _recovery_alpha))
		_text("生命 +%d" % _recovery_amount, Vector2(info_x, dock.position.y - 4.0 * zoom), roundi(14.0 * zoom), Color(RECOVERY, _recovery_alpha))
	var value_x := hp_bar.end.x + 8.0 * zoom
	_text("%d / %d" % [_hp, _max_hp], Vector2(value_x, hp_bar.end.y + 1.0 * zoom), roundi(13.0 * zoom), PAPER)
	var sat_bar := Rect2(info_x + 34.0 * zoom, hp_bar.end.y + 8.0 * zoom, bar_w - 34.0 * zoom, 6.0 * zoom)
	_text("饱腹", Vector2(info_x, sat_bar.end.y + 1.0 * zoom), roundi(12.0 * zoom), Color("#7ec8ff"))
	_draw_meter(sat_bar, clampf(float(_satiety) / float(SATIETY_MAX), 0.0, 1.0), 0.0, Color("#7ec8ff"), Color("#7ec8ff"))
	_text("%d / %d" % [_satiety, SATIETY_MAX], Vector2(value_x, sat_bar.end.y + 1.0 * zoom), roundi(12.0 * zoom), Color("#7ec8ff"))
	var chip := 30.0 * zoom
	var chip_x := value_x + 72.0 * zoom
	var chip_y := dock.position.y + (dock.size.y - chip) * 0.5
	_draw_armor_chip(0, Rect2(chip_x, chip_y, chip, chip), zoom, now)
	_draw_armor_chip(1, Rect2(chip_x + chip + 6.0 * zoom, chip_y, chip, chip), zoom, now)
	var button_w := 58.0 * zoom
	var button_gap := 8.0 * zoom
	var actions_w := button_w * 3.0 + button_gap * 2.0
	var actions_x := dock.end.x - 12.0 * zoom - actions_w
	_draw_hotbar(dock, zoom, chip_x + chip * 2.0 + 20.0 * zoom, actions_x - 14.0 * zoom)
	_draw_actions(dock, zoom, actions_x, button_w, button_gap)

func _draw_portrait(rect: Rect2, zoom: float) -> void:
	draw_rect(rect, Color("#182433"))
	var scale := rect.size.x
	var origin := rect.position
	draw_rect(Rect2(origin + Vector2(0.08, 0.58) * scale, Vector2(0.84, 0.36) * scale), Color("#b71c1c"))
	draw_rect(Rect2(origin + Vector2(0.22, 0.10) * scale, Vector2(0.56, 0.46) * scale), Color("#e53935"))
	draw_rect(Rect2(origin + Vector2(0.30, 0.26) * scale, Vector2(0.40, 0.12) * scale), Color("#1b242c"))
	draw_rect(Rect2(origin + Vector2(0.34, 0.28) * scale, Vector2(0.12, 0.05) * scale), Color("#80deea"))
	draw_rect(rect, Color("#3d5670"), false, maxf(1.0, zoom))

func _draw_meter(bar: Rect2, fill: float, trail: float, fill_color: Color, trail_color: Color) -> void:
	draw_rect(bar, TRACK)
	if trail > fill:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * trail, bar.size.y)), trail_color)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), fill_color)

func _draw_armor_chip(index: int, rect: Rect2, zoom: float, now: int) -> void:
	var live := not _reduced_flashing and _cue_strength(_armor_cue_until[index], now) > 0.0
	var empty := armor_outline_dashed(index)
	draw_rect(rect, Color("#121e30"))
	if empty:
		_stroke_rect(rect, MUTED, true)
	else:
		draw_rect(rect, AMBER if live else Color("#31485f"), false, maxf(1.0, zoom))
	var item := _armor[index] if _armor_known[index] and not _armor[index].is_empty() else ("head" if index == 0 else "body")
	_icon(item, rect.grow(-5.0 * zoom))
	_text(armor_caption(index), Vector2(rect.position.x, rect.end.y - 2.0 * zoom), roundi(10.0 * zoom), AMBER if live else PAPER, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_hotbar(dock: Rect2, zoom: float, left: float, right: float) -> void:
	var gap := 6.0 * zoom
	var slot := minf(dock.size.y - 14.0 * zoom, maxf(0.0, (right - left - gap * 7.0) / 8.0))
	var used := slot * 8.0 + gap * 7.0
	var x := left + maxf(0.0, (right - left - used) * 0.5)
	var y := dock.position.y + (dock.size.y - slot) * 0.5
	for index in 8:
		var entry: Dictionary = _hotbar_entry(index)
		var rect := Rect2(x, y, slot, slot)
		var active := int(entry.get("slot", 0)) == _slot and int(entry.get("slot", 0)) > 0
		var pending := int(entry.get("slot", 0)) == _pending_slot and _pending_slot > 0
		draw_rect(rect, Color("#16324a") if active else Color("#101a28"))
		draw_rect(rect, AMBER if pending else (Color("#f0c14a") if active else Color("#31485f")), false, maxf(1.0, 1.5 * zoom) if active or pending else maxf(1.0, zoom))
		_text(str(entry.get("key", "")), Vector2(rect.position.x + 3.0 * zoom, rect.position.y + 13.0 * zoom), roundi(11.0 * zoom), AMBER if active or pending else MUTED)
		var item := str(entry.get("item", ""))
		var icon_rect := Rect2(rect.position.x + 8.0 * zoom, rect.position.y + 14.0 * zoom, rect.size.x - 16.0 * zoom, rect.size.y - 30.0 * zoom)
		if not item.is_empty() and icon_rect.size.y > 6.0:
			_icon(item, icon_rect)
		var detail := str(entry.get("detail", ""))
		if not detail.is_empty():
			_text(detail, Vector2(rect.position.x, rect.end.y - 3.0 * zoom), roundi(11.0 * zoom), PAPER, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		x += slot + gap

func _hotbar_entry(index: int) -> Dictionary:
	if index < 3:
		var item := str([_primary, _secondary, "knife"][index])
		var detail := ""
		if index + 1 == _slot and item == _weapon and not (_weapon in ["knife", "activity_engineer_hammer"]):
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
		{"key": "右键", "label": "建造", "icon": "build"},
		{"key": _inventory_key, "label": "背包", "icon": "pack"},
		{"key": "P", "label": "商店", "icon": "shop"},
	]
	var button_h := minf(dock.size.y - 14.0 * zoom, button_w + 8.0 * zoom)
	var y := dock.position.y + (dock.size.y - button_h) * 0.5
	var x := origin_x
	for action in actions:
		var rect := Rect2(x, y, button_w, button_h)
		draw_rect(rect, Color("#121e30"))
		draw_rect(rect, Color("#31485f"), false, maxf(1.0, zoom))
		_text(str(action["key"]), Vector2(rect.position.x, rect.position.y + 14.0 * zoom), roundi(11.0 * zoom), AMBER, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		var icon_size := minf(rect.size.x - 22.0 * zoom, rect.size.y - 32.0 * zoom)
		if icon_size > 8.0:
			var icon := Rect2(rect.position.x + (rect.size.x - icon_size) * 0.5, rect.position.y + 16.0 * zoom, icon_size, icon_size)
			_draw_action_icon(str(action["icon"]), icon, Color("#d7ecff"))
		_text(str(action["label"]), Vector2(rect.position.x, rect.end.y - 4.0 * zoom), roundi(12.0 * zoom), PAPER, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		x += button_w + gap

func _draw_action_icon(kind: String, rect: Rect2, tint: Color) -> void:
	var scale := rect.size.x
	var origin := rect.position
	if kind == "build":
		draw_rect(Rect2(origin + Vector2(0.05, 0.18) * scale, Vector2(0.62, 0.22) * scale), tint)
		draw_rect(Rect2(origin + Vector2(0.42, 0.18) * scale, Vector2(0.16, 0.68) * scale), Color("#f0c14a"))
	elif kind == "pack":
		draw_rect(Rect2(origin + Vector2(0.16, 0.30) * scale, Vector2(0.68, 0.52) * scale), tint)
		draw_rect(Rect2(origin + Vector2(0.30, 0.14) * scale, Vector2(0.40, 0.18) * scale), Color("#f0c14a"))
	else:
		draw_rect(Rect2(origin + Vector2(0.08, 0.16) * scale, Vector2(0.84, 0.20) * scale), Color("#f0c14a"))
		draw_rect(Rect2(origin + Vector2(0.18, 0.40) * scale, Vector2(0.64, 0.46) * scale), tint)

func _draw_role(zoom: float) -> void:
	var lines := role_lines(_weapon)
	if lines.is_empty():
		return
	var card_y := 252.0 if _minimap_reserved else 120.0 * zoom
	var card := Rect2(size.x - (DOCK_MARGIN + 220.0) * zoom, card_y, 210.0 * zoom, 78.0 * zoom)
	draw_rect(card, Color("#0c1628f2"))
	draw_rect(card, Color("#2a5270"), false, maxf(1.0, zoom))
	draw_rect(Rect2(card.position, Vector2(3.0 * zoom, card.size.y)), Color("#f0c14a"))
	_text("活动职业", Vector2(card.position.x + 14.0 * zoom, card.position.y + 20.0 * zoom), roundi(13.0 * zoom), MUTED)
	_text(lines[0], Vector2(card.position.x + 14.0 * zoom, card.position.y + 44.0 * zoom), roundi(18.0 * zoom), PAPER)
	_text(lines[1], Vector2(card.position.x + 14.0 * zoom, card.position.y + 66.0 * zoom), roundi(13.0 * zoom), Color("#7ec8ff"))

static func _cue_strength(deadline: int, now: int) -> float:
	return clampf(float(deadline - now) / float(VITAL_CUE_MS), 0.0, 1.0)

func _equipment_status() -> String:
	var melee := _weapon in ["knife", "activity_engineer_hammer"]
	if _pending_slot > 0 and (melee or _reload_status.is_empty()):
		return "切换中"
	if melee:
		return "近战"
	if not _reload_status.is_empty():
		return _reload_status
	if _mag == 0:
		return "%s 换弹" % _reload_key if _reserve > 0 else "弹药耗尽"
	return "无备弹" if _reserve == 0 else ""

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
