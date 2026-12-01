extends Control

const BAR_SIZE := Vector2(54, 6)
const BAR_OFFSET := Vector2(27, 14)
const MAX_BARS := 7
const MAX_VISIBILITY_CHECKS := 18
const MAX_DISTANCE := 42.0
const FOCUS_RADIUS := 52.0
const SHORTLIST_BUCKET := Vector2(76, 22)
const PER_BUCKET := 2
const TRACK_COLOR := Color("#142431")
const BORDER_COLOR := Color("#08111c")
const FOCUS_ACCENT := Color("#e4f0ee")
const TRAIL_COLOR := Color("#e6b272")

var _view: Node3D
var _trails := {}

static func bar_is_visible(hp: float, max_hp: float) -> bool:
	return max_hp > 0.0 and hp > 0.0 and hp < max_hp - 0.01

static func bar_screen_rect(screen: Vector2) -> Rect2:
	return Rect2(screen - BAR_OFFSET, BAR_SIZE).grow(1.0)

static func project_layout(camera: Camera3D, viewport: Rect2, bars: Array, clear_sight: Callable, focus_point := Vector2.INF) -> Array[Dictionary]:
	var visible_bars: Array[Dictionary] = []
	if camera == null or bars.is_empty():
		return visible_bars
	var scale_px := clampf(viewport.size.y / 540.0, 0.85, 1.55)
	var center := focus_point - viewport.position if focus_point.is_finite() else viewport.size * 0.5
	var bounds := Rect2(Vector2.ZERO, viewport.size).grow(-3.0 * scale_px)
	var eye := camera.global_position
	var shortlist: Array[Dictionary] = []
	var bucket_counts := {}
	for bar: Dictionary in bars:
		var world: Vector3 = bar.world
		var body: Vector3 = bar.body
		var distance := eye.distance_to(body)
		if distance > MAX_DISTANCE or camera.is_position_behind(world) or camera.is_position_behind(body):
			continue
		var screen := camera.unproject_position(world) - viewport.position
		if not bounds.has_point(screen):
			continue
		var aim_distance := (camera.unproject_position(body) - viewport.position).distance_to(center)
		var focus := str(bar.kind) != "self" and aim_distance < FOCUS_RADIUS * scale_px
		var hp_ratio := float(bar.hp) / float(bar.maxHp)
		var score := 26.0 - distance + (1.0 - hp_ratio) * 10.0
		if bool(bar.get("selected", false)):
			score += 38.0
		if bar.kind == "ship":
			score += 27.0
		if focus:
			score += 100.0 - aim_distance / scale_px
		if shortlist.size() == MAX_VISIBILITY_CHECKS and score < float(shortlist.back().score):
			continue
		var bucket := Vector2i((screen / (SHORTLIST_BUCKET * scale_px)).floor())
		var entry := {"id": bar.id, "screen": screen, "ratio": hp_ratio, "color": bar.color, "focus": focus, "score": score, "bar": bar, "bucket": bucket}
		# A crowded screen patch gets two chances at LOS. Reserve the rest of
		# the shortlist for targets that could actually fit elsewhere.
		if int(bucket_counts.get(bucket, 0)) >= PER_BUCKET:
			var worst := shortlist.size() - 1
			while shortlist[worst].bucket != bucket:
				worst -= 1
			if not _precedes(entry, shortlist[worst]):
				continue
			shortlist.remove_at(worst)
			bucket_counts[bucket] -= 1
		var place := shortlist.size()
		while place > 0 and _precedes(entry, shortlist[place - 1]):
			place -= 1
		shortlist.insert(place, entry)
		bucket_counts[bucket] = int(bucket_counts.get(bucket, 0)) + 1
		if shortlist.size() > MAX_VISIBILITY_CHECKS:
			var removed: Dictionary = shortlist.pop_back()
			bucket_counts[removed.bucket] -= 1
	var focus_taken := false
	var aperture := Rect2(center - Vector2(18, 10) * scale_px, Vector2(36, 20) * scale_px)
	for entry: Dictionary in shortlist:
		var has_focus := bool(entry.focus) and not focus_taken
		var size_px := Vector2(66, 8) if has_focus else Vector2(48, 6)
		var screen: Vector2 = entry.screen
		var rect := Rect2(screen - Vector2(size_px.x * 0.5, size_px.y + 7.0) * scale_px, size_px * scale_px)
		if rect.intersects(aperture):
			rect.position.y -= rect.end.y - aperture.position.y + 3.0 * scale_px
		if not bounds.encloses(rect):
			continue
		var room := rect.grow(3.0 * scale_px)
		var occupied := visible_bars.any(func(shown: Dictionary) -> bool: return room.intersects(shown.rect))
		if occupied or not clear_sight.call(entry.bar):
			continue
		entry.rect = rect
		entry.focus = has_focus
		focus_taken = focus_taken or has_focus
		visible_bars.append(entry)
		if visible_bars.size() == MAX_BARS:
			break
	return visible_bars

static func _precedes(left: Dictionary, right: Dictionary) -> bool:
	var difference := float(left.score) - float(right.score)
	return difference > 0 or (difference == 0 and str(left.id) < str(right.id))

func build(view: Node3D) -> void:
	name = "HEALTH_BARS"
	_view = view
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _process(_delta: float) -> void:
	var rect := get_viewport().get_visible_rect()
	position = rect.position
	size = rect.size
	queue_redraw()

func _draw() -> void:
	if _view == null or not _view.has_method("health_bar_layout"):
		return
	var now := Time.get_ticks_msec()
	var next_trails := {}
	for entry: Dictionary in _view.health_bar_layout():
		var id := str(entry.id)
		var ratio := float(entry.ratio)
		var trail: Dictionary = _trails.get(id, {"ratio": ratio, "from": ratio, "at": now})
		if ratio < float(trail.ratio):
			trail = {"ratio": ratio, "from": maxf(float(trail.ratio), _trail_at(trail, now)), "at": now}
		elif ratio > float(trail.ratio):
			trail = {"ratio": ratio, "from": ratio, "at": now}
		next_trails[id] = trail
		_draw_bar(entry, _trail_at(trail, now))
	_trails = next_trails

func _trail_at(trail: Dictionary, now: int) -> float:
	var fade := smoothstep(0.0, 1.0, clampf((now - int(trail.at) - 75.0) / 240.0, 0.0, 1.0))
	return lerpf(float(trail.from), float(trail.ratio), fade)

func _draw_bar(entry: Dictionary, trail: float) -> void:
	var rect: Rect2 = entry.rect
	var ratio := float(entry.ratio)
	var focus := bool(entry.focus)
	var color: Color = entry.color
	draw_rect(rect, BORDER_COLOR)
	var core := rect.grow(-1.0)
	if focus:
		draw_rect(Rect2(rect.position, Vector2(2.0, rect.size.y)), FOCUS_ACCENT)
		core.position.x += 2.0
		core.size.x -= 2.0
	draw_rect(core, TRACK_COLOR)
	if trail > ratio:
		draw_rect(Rect2(core.position, Vector2(core.size.x * trail, core.size.y)), TRAIL_COLOR)
	var fill := Rect2(core.position, Vector2(maxf(1.0, core.size.x * ratio), core.size.y))
	draw_rect(fill, color)
	if focus:
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, 1.0)), color.lightened(0.32))
