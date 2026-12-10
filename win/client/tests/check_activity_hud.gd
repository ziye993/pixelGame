extends SceneTree

const HudScript := preload("res://ui/temporary_hud.gd")
const BUILD_UP := {"phase": "buildUp", "shipHp": 6425, "supply": 4500}
const WARNING := {
	"type": "activityWarning",
	"seconds": 10,
	"textKey": "activity.warning.enterPhase",
	"doneKey": "activity.warning.enterPhaseDone",
	"phaseKey": "phase.assault",
}
const GUARDIAN_VICTORY := {"phase": "guardianVictory", "shipHp": 0, "supply": 4500}
const INVADER_VICTORY := {"phase": "invaderVictory", "shipHp": 851, "supply": 3400}

var _cues: Array[String] = []
var _failures := 0
var _previous_locale := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_previous_locale = Locale.current()
	Locale.set_locale("en-US")
	var hud := HudScript.new()
	root.add_child(hud)
	hud.build()
	hud.activity_cue_requested.connect(func(cue: String) -> void: _cues.append(cue))
	var status = hud._activity_status

	hud.show_activity_notice(WARNING)
	var deadline: int = status._warning_until_ms
	hud.show_activity_state({})
	_check(status._banner_kind == "warning"
		and status._banner_body.text == "Activity advances to Assault Phase in 10 seconds",
		"An empty snapshot hid the countdown before the activity started.")
	hud.show_activity_state(BUILD_UP)
	hud.show_activity_state(BUILD_UP)
	hud.show_activity_notice(WARNING)
	_check(status._banner_kind == "warning" and status._warning_until_ms == deadline,
		"A routine snapshot or duplicate warning reset the countdown.")
	_check(_cues == ["activity_warning"], "Duplicate warning played another cue.")

	status._warning_until_ms = Time.get_ticks_msec() - 1
	status._process(0.0)
	hud.show_activity_state(BUILD_UP)
	_check(status._banner_kind == "warning"
		and status._banner_title.text == "Waiting for battlefield confirmation"
		and status._banner_body.text == "Entering Assault Phase…"
		and not status._banner_time.visible, "Zero displayed a completed stage before confirmation.")
	hud.show_activity_notice({
		"type": "activityPhaseAdvanced",
		"textKey": "activity.phase.entered",
		"phaseKey": "phase.assault",
	})
	_check(status._banner_kind == "confirm" and status._banner_body.text == "Entered Assault Phase",
		"The authoritative stage message did not resolve the warning.")

	hud.show_activity_state(GUARDIAN_VICTORY)
	hud.show_activity_state(GUARDIAN_VICTORY)
	_check(status._banner_kind == "result" and status._banner_title.text == "Guardian Victory",
		"The authoritative guardian victory was not presented.")
	_check(_cues == ["activity_warning", "activity_result"], "Repeated victory snapshot replayed the cue.")
	hud.show_activity_state({"phase": "freeForAll"})
	_check(not status._stage_card.visible and not status._banner.visible,
		"The settled activity remained visible during free-for-all.")

	hud.show_activity_state(INVADER_VICTORY)
	_check(status._banner_title.text == "Invader Victory" and _cues.count("activity_result") == 2,
		"The authoritative invader victory was not presented.")
	hud.clear_player_state()
	hud.show_activity_notice({"type": "activityWarning"})
	_check(status._banner_title.text == "Waiting for battlefield confirmation"
		and status._banner_body.text == "Waiting for battlefield confirmation"
		and not status._banner_time.visible,
		"A warning without server timing displayed an invented countdown.")
	hud.show_activity_notice({"type": "activityStarted"})
	_check(status._banner_kind == "confirm" and status._banner_body.text == "Unknown assault has begun",
		"The authoritative start message did not resolve the warning.")
	hud.clear_player_state()
	_check(not status._stage_card.visible and not status._banner.visible, "Reset left activity UI visible.")

	if _failures == 0:
		print("ACTIVITY_HUD_CHECK_OK")
	Locale.set_locale(_previous_locale)
	quit(0 if _failures == 0 else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
