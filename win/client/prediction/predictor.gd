extends RefCounted
class_name Predictor

const SPEED := 2.5

var _shown := Vector2.ZERO
var _pending: Array = []

func note_input(seq: int, move: Vector2, dt: float) -> void:
	_pending.append({"seq": seq, "move": move, "dt": dt})
	_shown += _step(move, dt)

func confirm(server_pos: Vector2, ack: int) -> void:
	var kept: Array = []
	for item in _pending:
		if int(item["seq"]) > ack:
			kept.append(item)
	_pending = kept
	var cursor := server_pos
	for item in _pending:
		cursor += _step(item["move"], float(item["dt"]))
	_shown = cursor

func shown() -> Vector2:
	return _shown

func pending_count() -> int:
	return _pending.size()

func _step(move: Vector2, dt: float) -> Vector2:
	var step := move
	if step.length() > 1.0:
		step = step.normalized()
	return step * SPEED * dt
