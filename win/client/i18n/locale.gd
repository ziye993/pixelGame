extends Node
class_name GameLocale

signal locale_changed(code: String)

const SUPPORTED := ["en-US", "ja-JP"]
const DEFAULT_LOCALE := "en-US"
const SETTINGS_PATH := "user://player_settings.cfg"
const CATALOG_PATHS := {
	"en-US": "res://i18n/en_US.json",
	"ja-JP": "res://i18n/ja_JP.json",
}

var _current := ""
var _catalogs: Dictionary = {}


func current() -> String:
	if _current.is_empty():
		_current = _load_saved_locale()
	return _current


func set_locale(code: String) -> void:
	var normalized := code if code in SUPPORTED else DEFAULT_LOCALE
	var changed := normalized != current()
	_current = normalized
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("locale", "code", _current)
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_warning("Unable to save player locale (%s)." % error_string(error))
	if changed:
		locale_changed.emit(_current)


func tr_key(key: String, args: Dictionary = {}) -> String:
	var text := _catalog_value(current(), key)
	if text.is_empty() and current() != DEFAULT_LOCALE:
		text = _catalog_value(DEFAULT_LOCALE, key)
	if text.is_empty():
		text = key
	for name in args:
		if str(name) in ["format", "seconds", "0"]:
			continue
		text = text.replace("{%s}" % str(name), str(args[name]))
	if text.contains("%d") and (args.has("seconds") or args.has("0")):
		text = _replace_first(text, "%d", str(args.get("seconds", args.get("0", ""))))
	var legacy: Variant = args.get("format", [])
	if legacy is Array:
		for value in legacy:
			var percent_d := text.find("%d")
			var percent_s := text.find("%s")
			if percent_d < 0 and percent_s < 0:
				break
			var token := "%d" if percent_d >= 0 and (percent_s < 0 or percent_d < percent_s) else "%s"
			text = _replace_first(text, token, str(value))
	return text


func tr_phase(phase_key: String) -> String:
	var key := phase_key if phase_key.begins_with("phase.") else "phase.%s" % phase_key
	return tr_key(key)


func _load_saved_locale() -> String:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return DEFAULT_LOCALE
	var saved := str(config.get_value("locale", "code", DEFAULT_LOCALE))
	return saved if saved in SUPPORTED else DEFAULT_LOCALE


func _catalog_value(code: String, key: String) -> String:
	var catalog := _catalog(code)
	var value: Variant = catalog.get(key, "")
	return value if value is String else ""


func _catalog(code: String) -> Dictionary:
	if _catalogs.has(code):
		return _catalogs[code]
	var catalog: Dictionary = {}
	var path := str(CATALOG_PATHS.get(code, ""))
	if not path.is_empty():
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				catalog = parsed
			else:
				push_warning("Locale catalog is not a JSON object: %s" % path)
		else:
			push_warning("Unable to read locale catalog: %s" % path)
	_catalogs[code] = catalog
	return catalog


func _replace_first(text: String, token: String, replacement: String) -> String:
	var index := text.find(token)
	if index < 0:
		return text
	return text.substr(0, index) + replacement + text.substr(index + token.length())
