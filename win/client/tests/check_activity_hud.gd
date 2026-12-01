extends SceneTree

const HudScript := preload("res://ui/temporary_hud.gd")
const BUILD_UP := {"phase": "buildUp", "shipHp": 6425, "supply": 4500}
const WARNING := {
	"type": "activityWarning",
	"seconds": 10,
	"text": "活动将在 %d 秒后进入进攻阶段",
	"done": "即将进入进攻阶段…",
}
const GUARDIAN_VICTORY := {"phase": "guardianVictory", "shipHp": 0, "supply": 4500}
const INVADER_VICTORY := {"phase": "invaderVictory", "shipHp": 851, "supply": 3400}

var _cues: Array[String] = []
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var hud := HudScript.new()
	root.add_child(hud)
	hud.build()
	hud.activity_cue_requested.connect(func(cue: String) -> void: _cues.append(cue))
	var status = hud._activity_status

	hud.show_activity_notice(WARNING)
	var deadline: int = status._warning_until_ms
	hud.show_activity_state({})
	_check(status._banner_kind == "warning" and status._banner_body.text.contains("10"),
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
	_check(status._banner_kind == "warning" and status._banner_title.text == "等待确认"
		and not status._banner_time.visible, "Zero displayed a completed stage before confirmation.")
	hud.show_activity_notice({"type": "activityPhaseAdvanced", "text": "已进入进攻阶段"})
	_check(status._banner_kind == "confirm" and status._banner_body.text == "已进入进攻阶段",
		"The authoritative stage message did not resolve the warning.")

	hud.show_activity_state(GUARDIAN_VICTORY)
	hud.show_activity_state(GUARDIAN_VICTORY)
	_check(status._banner_kind == "result" and status._banner_title.text == "守护者胜利",
		"The authoritative guardian victory was not presented.")
	_check(_cues == ["activity_warning", "activity_result"], "Repeated victory snapshot replayed the cue.")
	hud.show_activity_state({"phase": "freeForAll"})
	_check(not status._stage_card.visible and not status._banner.visible,
		"The settled activity remained visible during free-for-all.")

	hud.show_activity_state(INVADER_VICTORY)
	_check(status._banner_title.text == "侵略者胜利" and _cues.count("activity_result") == 2,
		"The authoritative invader victory was not presented.")
	hud.clear_player_state()
	hud.show_activity_notice({"type": "activityWarning"})
	_check(status._banner_title.text == "等待确认" and not status._banner_time.visible,
		"A warning without server timing displayed an invented countdown.")
	hud.show_activity_notice({"type": "activityStarted"})
	_check(status._banner_kind == "confirm" and status._banner_body.text == "未知进攻已开始",
		"The authoritative start message did not resolve the warning.")
	hud.clear_player_state()
	_check(not status._stage_card.visible and not status._banner.visible, "Reset left activity UI visible.")

	if _failures == 0:
		print("ACTIVITY_HUD_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
