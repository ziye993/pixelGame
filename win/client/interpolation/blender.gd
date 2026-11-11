extends RefCounted
class_name Blender

var _samples: Array = []

func push(now_ms: int, point: Vector3) -> void:
	_samples.append({"t": now_ms, "p": point})
	while _samples.size() > 8:
		_samples.pop_front()

func at(now_ms: int, delay_ms: int) -> Vector3:
	if _samples.is_empty():
		return Vector3.ZERO
	if _samples.size() == 1:
		return _samples[0]["p"]
	var newest: int = _samples.back()["t"]
	if now_ms - newest > 500:
		return _samples.back()["p"]
	var when := now_ms - delay_ms
	if when <= int(_samples[0]["t"]):
		return _samples[0]["p"]
	if when >= newest:
		return _samples.back()["p"]
	for index in range(1, _samples.size()):
		var left: Dictionary = _samples[index - 1]
		var right: Dictionary = _samples[index]
		var t0: int = left["t"]
		var t1: int = right["t"]
		if when >= t0 and when <= t1 and t1 > t0:
			var alpha := float(when - t0) / float(t1 - t0)
			var a: Vector3 = left["p"]
			var b: Vector3 = right["p"]
			return a.lerp(b, alpha)
	return _samples.back()["p"]

static func blend(previous: Vector3, server_point: Vector3, alpha: float) -> Vector3:
	return previous.lerp(server_point, clampf(alpha, 0.0, 1.0))
