extends SceneTree

const Game = preload("res://main.gd")
const LOCAL := "combat-check"
const TARGET := "visible-opponent"
const LEAVING := "leaving-opponent"
const SHOT := "b-41"
const REMOTE_SHOT := "b-40"

class FocusedGame extends Game:
	func _world_input_has_focus() -> bool:
		return true

class RecordingLink extends DevLink:
	var reports: Array[Dictionary] = []

	func send_line(line: String) -> void:
		var message: Dictionary = JSON.parse_string(line)
		if message.get("type") == "clientImpact":
			reports.append(message)

class SilentAudio extends TemporaryAudio:
	var cues: Array[String] = []

	func play_combat(cue: String) -> void:
		cues.append(cue)

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := FocusedGame.new()
	root.add_child(game)
	game.set_process(false)
	game._lobby.hide()
	game._hud.show()
	game._player_id = LOCAL
	var link := RecordingLink.new()
	game.add_child(link)
	game._link = link
	var audio := SilentAudio.new()
	game.add_child(audio)
	game._audio = audio
	game._on_map({"width": 24, "height": 24, "tiles": "0".repeat(24 * 24)})

	_check_remote_trace(game)
	_check_local_shot_replay(game, link)
	_check_ceasefire_contact(game, link, audio)
	_check_remote_fall(game)

	game.queue_free()
	await process_frame
	if _failures == 0:
		print("COMBAT_SOURCE_CONTRACT_OK")
	quit(0 if _failures == 0 else 1)

func _check_remote_trace(game: Game) -> void:
	var remote := {"id": REMOTE_SHOT, "x": 10.5, "y": 8.5, "elevation": 0.8, "ownerId": ""}
	_snapshot(game, 1, {"full": true, "projectiles": [remote], "fallenActors": ["unknown-to-viewer"]})
	_expect(game._remote_shots.has(REMOTE_SHOT) and game._view._shots.has(REMOTE_SHOT), "A visible shot is rendered even if AOI redacts its owner.")
	_expect(not game._view._others.has("unknown-to-viewer"), "A first-packet fall ID must not create a model for an unknown actor.")
	var tracer: Node3D = game._view._shots.get(REMOTE_SHOT)
	_snapshot(game, 2)
	_expect(tracer != null and game._view._shots.get(REMOTE_SHOT) == tracer and not tracer.is_queued_for_deletion(), "An unchanged projectile omitted from a delta must retain its existing tracer.")
	_snapshot(game, 3, {"projectileLeaves": [REMOTE_SHOT]})
	_expect(not game._remote_shots.has(REMOTE_SHOT) and not game._view._shots.has(REMOTE_SHOT), "An explicit projectile leave must clear both tracking and rendering.")
	_snapshot(game, 4, {"projectiles": [remote]})
	_expect(game._view._shots.has(REMOTE_SHOT), "A visible projectile may re-enter AOI after a leave.")
	_snapshot(game, 5, {"full": true})
	_expect(not game._remote_shots.has(REMOTE_SHOT) and not game._view._shots.has(REMOTE_SHOT), "A replacement full view must clear an omitted projectile.")

func _check_local_shot_replay(game: Game, link: RecordingLink) -> void:
	var shot := {"id": SHOT, "clientLaunch": [8.5, 8.5, 12.0], "flight": [0.8, 0.0], "vx": 20.0, "vy": 0.0, "damage": 23, "attackerScale": 1.0}
	_snapshot(game, 6, {"ownedShots": [shot]})
	game._process(0.1)
	_expect(link.reports.size() == 1 and link.reports[0].get("target") == TARGET and link.reports[0].get("shot") == SHOT, "A local predicted trace must submit exactly one impact for its actual target.")
	_expect(game._view.combat_feedback().hit_mark_alpha() > 0.0, "An ordinary predicted contact must create a marker in this fixture.")
	_snapshot(game, 7)
	_snapshot(game, 8, {"ownedShots": [shot]})
	game._process(0.1)
	_expect(link.reports.size() == 1, "A resolved shot reappearing after an empty owned-shot snapshot must not submit a second impact.")
	var count_before := link.reports.size()
	var second := shot.duplicate()
	second["id"] = "b-42"
	_snapshot(game, 9, {"ownedShots": [second]})
	game._process(0.1)
	_expect(link.reports.size() == count_before + 1 and link.reports.back().get("shot") == "b-42", "A different shot from the same local attacker and to the same target must still submit its own impact.")

func _check_ceasefire_contact(game: Game, link: RecordingLink, audio: SilentAudio) -> void:
	var shot_id := "b-43"
	var shot := {"id": shot_id, "clientLaunch": [8.5, 8.5, 12.0], "flight": [0.8, 0.0], "vx": 20.0, "vy": 0.0, "damage": 23, "attackerScale": 1.0}
	var feel = game._view.combat_feedback()
	feel.clear_combat_feedback()
	audio.cues.clear()
	var count_before := link.reports.size()
	_snapshot(game, 10, {"ownedShots": [shot]})
	game._process(0.01)
	_expect(game._combat.points().has(shot_id) and link.reports.size() == count_before, "The test round must be in flight before ceasefire begins.")
	_snapshot(game, 11, {"ownedShots": [shot], "activity": {"phase": "globalCeasefire"}})
	game._process(0.1)
	_expect(link.reports.size() == count_before + 1 and link.reports.back().get("shot") == shot_id and link.reports.back().get("target") == TARGET, "Ceasefire presentation must leave the impact report and predicted target intact.")
	_expect(feel.hit_mark_alpha() == 0.0 and feel._numbers.is_empty() and not audio.cues.has("hit") and not audio.cues.has("heavy_hit"), "A known ceasefire must suppress the local hit marker, damage number and hit cue.")

func _check_remote_fall(game: Game) -> void:
	game._view.combat_feedback().clear_combat_feedback()
	var downed: Node3D = game._view._others.get(TARGET)
	var gone: Node3D = game._view._others.get(LEAVING)
	_snapshot(game, 12, {"actorLeaves": [TARGET, LEAVING], "fallenActors": [TARGET]})
	_expect(downed != null and downed.get_parent() == game._view and not downed.is_queued_for_deletion() and not game._view._others.has(TARGET), "A known actor confirmed fallen must transition from its existing visible model into its death animation.")
	_expect(gone != null and gone.is_queued_for_deletion() and not game._view._others.has(LEAVING), "An ordinary actor leave must retire that model without playing a fall.")
	_expect(game._view.combat_feedback().hit_mark_alpha() == 0.0, "A remote fall or AOI leave must not create a local hit marker.")

func _snapshot(game: Game, seq: int, fields := {}) -> void:
	var packet := {
		"type": "vision",
		"tick": seq,
		"eventSeq": seq,
		"viewSeq": seq,
		"viewerId": LOCAL,
		"viewerHp": 100,
		"viewerPhase": "Alive",
		"viewerWeapon": "rifle",
		"viewerMoveScale": 1.0,
		"actors": [],
		"ownedShots": [],
	}
	packet.merge(fields, true)
	if bool(packet.get("full", false)):
		packet.actors = [
			{"id": LOCAL, "hp": 100, "x": 8.5, "y": 8.5},
			{"id": TARGET, "hp": 100, "x": 9.5, "y": 8.5},
			{"id": LEAVING, "hp": 100, "x": 12.5, "y": 9.5},
		]
	game._on_vision(packet)

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
