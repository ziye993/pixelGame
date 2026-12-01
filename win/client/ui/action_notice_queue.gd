extends RefCounted

enum Priority { INFO, ACTION_REQUIRED }

const VISIBLE_LIMIT := 2
const QUEUE_LIMIT := 6
const REPEAT_LIMIT := 12
const REPEAT_MS := 750
const INFO_MS := 1200
const ACTION_REQUIRED_MS := 2500
const PENDING_MS := 3000

class Notice:
	var presentation: Dictionary
	var expires_ms := -1
	var queued_ms: int

	func _init(text: String, category: StringName, priority: int, now_ms: int) -> void:
		presentation = {"text": text, "category": category, "priority": priority}
		presentation.make_read_only()
		queued_ms = now_ms

var _entries: Array[Notice] = []
var _last_seen: Dictionary[String, int] = {}

func push(text: String, category: StringName = &"", priority: int = Priority.INFO, replace_category := false, now_ms := -1) -> void:
	text = text.strip_edges()
	if text.is_empty():
		return
	now_ms = _clock(now_ms)
	priority = clampi(priority, Priority.INFO, Priority.ACTION_REQUIRED)
	_remove_expired(now_ms)

	var replaces := replace_category and category != &""
	var supersedes := false
	for entry in _entries:
		if entry.presentation.category != category:
			continue
		if entry.presentation.text != text:
			supersedes = supersedes or replaces
		elif int(entry.presentation.priority) >= priority:
			_remember(_repeat_key(category, text, priority), now_ms)
			return

	var key := _repeat_key(category, text, priority)
	var recent := _last_seen.has(key) and now_ms - _last_seen[key] < REPEAT_MS
	_remember(key, now_ms)
	if recent and not supersedes:
		return

	# Only an explicit supersession may remove other reasons for the same action.
	for index in range(_entries.size() - 1, -1, -1):
		var entry := _entries[index]
		if entry.presentation.category == category and (replaces or entry.presentation.text == text):
			_entries.remove_at(index)

	var slot := _entries.size()
	for index in range(_entries.size()):
		if int(_entries[index].presentation.priority) < priority:
			slot = index
			break
	if slot < QUEUE_LIMIT:
		_entries.insert(slot, Notice.new(text, category, priority, now_ms))
		if _entries.size() > QUEUE_LIMIT:
			_entries.pop_back()
	_activate_visible(now_ms)

func visible_entries(now_ms := -1) -> Array[Dictionary]:
	now_ms = _clock(now_ms)
	_remove_expired(now_ms)
	_activate_visible(now_ms)
	var visible: Array[Dictionary] = []
	for index in range(mini(VISIBLE_LIMIT, _entries.size())):
		visible.append(_entries[index].presentation)
	return visible

func reset() -> void:
	_entries.clear()
	_last_seen.clear()

func _remove_expired(now_ms: int) -> void:
	for index in range(_entries.size() - 1, -1, -1):
		var entry := _entries[index]
		var deadline := entry.expires_ms if entry.expires_ms >= 0 else entry.queued_ms + PENDING_MS
		if now_ms >= deadline:
			_entries.remove_at(index)

func _activate_visible(now_ms: int) -> void:
	for index in range(mini(VISIBLE_LIMIT, _entries.size())):
		var entry := _entries[index]
		if entry.expires_ms < 0:
			var duration := ACTION_REQUIRED_MS if entry.presentation.priority == Priority.ACTION_REQUIRED else INFO_MS
			entry.expires_ms = now_ms + duration

func _remember(key: String, now_ms: int) -> void:
	_last_seen.erase(key)
	_last_seen[key] = now_ms
	if _last_seen.size() > REPEAT_LIMIT:
		_last_seen.erase(_last_seen.keys()[0])

func _repeat_key(category: StringName, text: String, priority: int) -> String:
	return "%d\n%s\n%s" % [priority, category, text]

func _clock(now_ms: int) -> int:
	return Time.get_ticks_msec() if now_ms < 0 else now_ms
