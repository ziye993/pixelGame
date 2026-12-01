extends RefCounted

const TRIAL_MS := 15000
const DEFAULT_WINDOW_SIZE := Vector2i(960, 540)
const DECORATION_MARGIN := Vector2i(16, 48)

var _window: Window
var _previous: Dictionary = {}
var _deadline_ms := 0
var _candidate := Window.MODE_WINDOWED
var _windowed_bounds := Rect2i()

func _init(window: Window) -> void:
	_window = window

static func supported_mode(mode: int) -> bool:
	return mode in [Window.MODE_WINDOWED, Window.MODE_FULLSCREEN]

func current_mode() -> Window.Mode:
	return Window.MODE_FULLSCREEN if _window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN] else Window.MODE_WINDOWED

func apply_saved(mode: Window.Mode, bounds: Rect2i) -> void:
	_windowed_bounds = bounds
	_apply(mode)

func begin(mode: Window.Mode, now_ms: int) -> bool:
	if is_active() or not supported_mode(mode) or mode == current_mode():
		return false
	_previous = {
		"mode": _window.mode,
		"borderless": _window.borderless,
		"screen": _window.current_screen,
		"bounds": Rect2i(_window.position, _window.size),
	}
	_capture_windowed_bounds()
	_candidate = mode
	_deadline_ms = now_ms + TRIAL_MS
	_apply(mode)
	return true

func is_active() -> bool:
	return not _previous.is_empty()

func remaining_ms(now_ms: int) -> int:
	return maxi(0, _deadline_ms - now_ms) if is_active() else 0

func confirm(now_ms: int) -> bool:
	if not is_active():
		return false
	if remaining_ms(now_ms) == 0 or _window.mode != _candidate:
		cancel()
		return false
	_capture_windowed_bounds()
	_previous.clear()
	return true

func cancel() -> bool:
	if not is_active():
		return false
	var screen := int(_previous.screen)
	var mode: Window.Mode = _previous.mode
	var bounds: Rect2i = _previous.bounds
	var borderless := bool(_previous.borderless)
	_previous.clear()
	if screen >= 0 and screen < DisplayServer.get_screen_count() and _window.current_screen != screen:
		_window.current_screen = screen
	if mode == Window.MODE_MAXIMIZED:
		_window.mode = Window.MODE_WINDOWED
		_window.borderless = borderless
		_window.mode = Window.MODE_MAXIMIZED
		return true
	_window.mode = mode
	_window.borderless = borderless
	if mode == Window.MODE_WINDOWED:
		_restore_windowed(bounds)
	return true

func windowed_bounds() -> Rect2i:
	return _windowed_bounds

func _apply(mode: Window.Mode) -> void:
	_window.mode = mode
	if mode == Window.MODE_WINDOWED:
		_window.borderless = false
		_restore_windowed(_windowed_bounds)

func _capture_windowed_bounds() -> void:
	if _window.mode == Window.MODE_WINDOWED:
		_windowed_bounds = Rect2i(_window.position, _window.size)

func _restore_windowed(bounds: Rect2i) -> void:
	var usable := DisplayServer.screen_get_usable_rect(_window.current_screen)
	if not usable.has_area():
		return
	var size_limit := (usable.size - DECORATION_MARGIN).max(Vector2i.ONE)
	if not bounds.has_area():
		var default_size := DEFAULT_WINDOW_SIZE.min(size_limit)
		bounds = Rect2i(usable.position + (usable.size - default_size) / 2, default_size)
	# Keep user placement as long as the title region and window body are
	# reachable on a connected display. Clamp stale geometry from a removed one.
	var title_and_corner := Rect2i(bounds.position + Vector2i(0, -24), Vector2i(96, 48))
	for screen in DisplayServer.get_screen_count():
		if DisplayServer.screen_get_usable_rect(screen).encloses(title_and_corner):
			_window.size = bounds.size
			_window.position = bounds.position
			return
	var fit := bounds.size.min(size_limit)
	var min_pos := usable.position + Vector2i(8, 32)
	var max_pos := usable.end - fit - Vector2i(8, 8)
	_window.size = fit
	_window.position = bounds.position.clamp(min_pos, max_pos.max(min_pos))
