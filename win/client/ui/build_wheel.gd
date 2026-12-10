extends Control

const IDS := ["wall","wire","machineGun","closeDefenseGun","armorPiercingCannon","antiAirGun"]
var TITLES := [Locale.tr_key("activity.controls.fence.d3b112"),Locale.tr_key("activity.controls.wire.netting.4a0869"),Locale.tr_key("activity.controls.fixed.machine.gun.aeddd8"),Locale.tr_key("activity.controls.ciws.7da837"),Locale.tr_key("activity.controls.armor.piercing.cannon.6266e8"),Locale.tr_key("activity.controls.anti.aircraft.gun.bd57d7")]
const COSTS := [200, 100, 600, 1000, 1200, 800]
const KILL_REQUIREMENTS := [0, 0, 0, 50, 150, 300]
const ICONS := [
	preload("res://ui/build_icons/wall.png"), preload("res://ui/build_icons/wire.png"),
	preload("res://ui/build_icons/machineGun.png"), preload("res://ui/build_icons/closeDefenseGun.png"),
	preload("res://ui/build_icons/armorPiercingCannon.png"), preload("res://ui/build_icons/antiAirGun.png"),
]
const INNER := 60.0
const OUTER := 163.0
const SEGMENT_GAP := 0.019
const ACCENT := Color("#72f2df")
const MUTED := Color("#b3c5d5")
const LOCKED := Color("#ffce85")
var selected := -1
var _engineer_kills := 0
var _construction_allowed := true
var _developer := false

func set_context(state: Dictionary, developer: bool) -> void:
	var kills := int(state.get("engineerKillCount", 0))
	var allowed := bool(state.get("constructionAllowed", str(state.get("phase", "")) in ["buildUp", "extraction"]))
	if kills == _engineer_kills and allowed == _construction_allowed and _developer == developer:
		return
	_engineer_kills = kills
	_construction_allowed = allowed
	_developer = developer
	queue_redraw()

func open(at: Vector2) -> void:
	var viewport_size := get_viewport_rect().size
	var extent := OUTER + 9.0
	var display_scale := minf(1.0, minf(viewport_size.x, viewport_size.y) / (extent * 2.0))
	var margin := Vector2.ONE * extent * display_scale
	position = at.clamp(margin, viewport_size - margin)
	scale = Vector2.ONE * display_scale
	selected = -1
	show()
	queue_redraw()

func index_at(cursor: Vector2) -> int:
	var offset := (cursor - position) / scale
	if offset.length_squared() < INNER * INNER or offset.length_squared() > OUTER * OUTER:
		return -1
	var arc := TAU / IDS.size()
	var angle := fposmod(offset.angle() + PI / 2.0 + arc / 2.0, TAU)
	var local_angle := fmod(angle, arc)
	if local_angle < SEGMENT_GAP or local_angle > arc - SEGMENT_GAP:
		return -1
	return floori(angle / arc)

func unavailable_reason_at(cursor: Vector2) -> String:
	var index := index_at(cursor)
	return "" if index < 0 else _lock_reason(index)

func _lock_reason(index: int) -> String:
	if not _construction_allowed:
		return Locale.tr_key("structures.cannot.be.built.at.this.stage.8beb48")
	if not _developer and _engineer_kills < KILL_REQUIREMENTS[index]:
		return Locale.tr_key("structures.engineer.kills.5d1405") % [_engineer_kills, KILL_REQUIREMENTS[index]]
	return ""

func preview(cursor: Vector2) -> void:
	var index := index_at(cursor)
	if index != selected:
		selected = index
		queue_redraw()

func _draw() -> void:
	draw_circle(Vector2.ZERO, OUTER+4, Color("#081120b8"), true, -1, true)
	for index in IDS.size():
		var angle := index * TAU/IDS.size()-PI/2
		var active := index == selected
		var locked := not _lock_reason(index).is_empty()
		var start := angle - PI / 6.0 + SEGMENT_GAP
		var finish := angle + PI / 6.0 - SEGMENT_GAP
		var polygon := PackedVector2Array()
		for i in 19:
			polygon.append(Vector2.from_angle(lerpf(start,finish,i/18.0))*OUTER)
		for i in range(18,-1,-1):
			polygon.append(Vector2.from_angle(lerpf(start,finish,i/18.0))*INNER)
		var surface := Color("#192e41f5")
		if locked:
			surface = Color("#4a382af8") if active else Color("#222b36f5")
		elif active:
			surface = Color("#16545bfa")
		draw_colored_polygon(polygon, surface)
		var ring := Color("#516e86")
		if active:
			ring = LOCKED if locked else ACCENT
		draw_arc(Vector2.ZERO, OUTER - 2.0, start, finish, 24, ring, 4 if active else 2, true)
		var center := Vector2.from_angle(angle)*111.0
		draw_texture_rect(ICONS[index], Rect2(center + Vector2(-31, -37), Vector2(62, 49)), false, Color(0.70, 0.78, 0.82, 0.67) if locked else Color.WHITE)
		_caption(TITLES[index], center + Vector2(0, 22), 15, MUTED if locked else Color.WHITE)
		if locked:
			_caption(Locale.tr_key("structures.lock.0b707d"), center + Vector2(0, 38), 12, LOCKED)
	draw_circle(Vector2.ZERO, INNER-4,Color("#0d1b2afc"),true,-1,true)
	draw_arc(Vector2.ZERO,INNER-5,0,TAU,80,Color("#567f89"),1.5,true)
	var reason := "" if selected < 0 else _lock_reason(selected)
	_caption(Locale.tr_key("hud.upgrade.858f36") if selected < 0 else TITLES[selected], Vector2(0, -7), 18, ACCENT if reason.is_empty() else LOCKED)
	if selected < 0:
		_caption(Locale.tr_key("structures.center.outer.ring.cancellation.3d57ee"), Vector2(0, 17), 12, MUTED)
	elif reason.is_empty():
		_caption(Locale.tr_key("structures.total.supplies.fa7194") % COSTS[selected], Vector2(0, 13), 13, MUTED)
		_caption(Locale.tr_key("structures.deselect.a98442"), Vector2(0, 31), 12, ACCENT)
	else:
		_caption(reason, Vector2(0, 16), 12, LOCKED)

func _caption(label: String, baseline: Vector2, font_size: int, tint: Color) -> void:
	var font := get_theme_default_font()
	draw_string(font,baseline-Vector2(64,0),label,HORIZONTAL_ALIGNMENT_CENTER,128,font_size,tint)
