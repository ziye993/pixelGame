extends SceneTree

const Queue = preload("res://ui/action_notice_queue.gd")
const INFO := Queue.Priority.INFO
const ACTION_REQUIRED := Queue.Priority.ACTION_REQUIRED

var _failures := 0

func _init() -> void:
	Locale.set_locale("en-US")
	_check_storm()
	_check_capacity()
	_check_replacement()
	_check_expiry_and_reset()
	if _failures == 0:
		print("ACTION_NOTICE_QUEUE_OK")
	quit(0 if _failures == 0 else 1)

func _check_storm() -> void:
	var queue := Queue.new()
	queue.push("Out of ammo", &"weapon", ACTION_REQUIRED, false, 0)
	for index in range(1, 20):
		var now := index * 250
		if index == 1:
			queue.push("Equipment box closed", &"loot", ACTION_REQUIRED, false, now)
			queue.push("Purchase complete", &"shop", INFO, false, now)
		queue.push("Out of ammo", &"weapon", ACTION_REQUIRED, false, now)
		var visible := _texts(queue, now)
		if now < 2500:
			_expect(visible == ["Out of ammo", "Equipment box closed"], "Duplicate errors or success must not displace actionable errors at %dms." % now)
		elif now < 2750:
			_expect(visible == ["Equipment box closed", "Purchase complete"], "A queued notice should surface when the first error times out.")
		elif now < 3700:
			_expect(visible == ["Purchase complete"], "The pending success gets its full 1200ms on screen.")
		else:
			_expect(visible.is_empty(), "The continuous duplicate stream must not revive an expired notice.")
	queue.push("Out of ammo", &"weapon", ACTION_REQUIRED, false, 5500)
	_expect(_texts(queue, 5500) == ["Out of ammo"], "A separate attempt after a quiet period should be acknowledged.")

func _check_capacity() -> void:
	var queue := Queue.new()
	for index in range(20):
		queue.push("Info %d" % index, &"status", INFO, false, 100)
	_expect(queue._entries.size() == Queue.QUEUE_LIMIT, "Unique bursts must stay within bounded storage.")
	_expect(queue._last_seen.size() == Queue.REPEAT_LIMIT, "Recent keys must stay bounded under unique bursts.")
	_expect(_texts(queue, 100) == ["Info 0", "Info 1"], "Equal priorities should keep a stable FIFO order.")
	queue.push("Retry", &"network", ACTION_REQUIRED, false, 200)
	queue.push("Reload", &"weapon", ACTION_REQUIRED, false, 210)
	_expect(queue._entries.size() == Queue.QUEUE_LIMIT, "Preemption must still honor pending capacity.")
	_expect(_texts(queue, 210) == ["Retry", "Reload"], "Actionable errors must take precedence even at capacity.")
	_expect(queue.visible_entries(210)[0].priority == ACTION_REQUIRED, "The view must receive priority metadata.")

func _check_replacement() -> void:
	var queue := Queue.new()
	queue.push("Terminal Not Available", &"loot", ACTION_REQUIRED, false, 0)
	queue.push("Terminal Not Available", &"shop", ACTION_REQUIRED, true, 10)
	_expect(_texts(queue, 10) == ["Terminal Not Available", "Terminal Not Available"], "Equal text from unrelated actions must retain both categories.")
	queue.push("Entered the store", &"shop", INFO, true, 100)
	_expect(_texts(queue, 100) == ["Terminal Not Available", "Entered the store"], "A later outcome may supersede its own action without replacing an unrelated error.")
	queue.push("Returned to the battlefield", &"shop", INFO, true, 120)
	queue.push("Entered the store", &"shop", INFO, true, 140)
	_expect(_texts(queue, 140) == ["Terminal Not Available", "Entered the store"], "Distinct rapid transitions must show the latest state even when an earlier transition used identical text.")
	queue.push("Pending retries", &"weapon", INFO, false, 200)
	queue.push("Pending retries", &"weapon", ACTION_REQUIRED, false, 220)
	_expect(_texts(queue, 220) == ["Terminal Not Available", "Pending retries"], "Escalating a pending notice must let it preempt a visible success.")
	queue.push("Distance (too far away)", &"loot", ACTION_REQUIRED, false, 230)
	_expect(_texts(queue, 2500) == ["Pending retries", "Distance (too far away)"], "A different reason for the same action must survive unless explicitly superseded.")

func _check_expiry_and_reset() -> void:
	var queue := Queue.new()
	queue.push("  ", &"state", INFO, false, 0)
	_expect(_texts(queue, 0).is_empty(), "Whitespace must not create a visible entry.")
	queue.push("Info", &"state", INFO, false, 0)
	_expect(_texts(queue, 1199) == ["Info"], "Information must remain visible until its 1200ms deadline.")
	_expect(_texts(queue, 1200).is_empty(), "Information must disappear at its 1200ms deadline.")
	queue.push("One", &"state", ACTION_REQUIRED, false, 1200)
	queue.push("Two", &"state", ACTION_REQUIRED, false, 1200)
	queue.push("Stale", &"state", INFO, false, 1200)
	_expect(_texts(queue, 4200).is_empty(), "An unsurfaced expired notice must not appear after a presentation gap.")
	queue.push("One", &"state", ACTION_REQUIRED, false, 4210)
	queue.push("Two", &"state", ACTION_REQUIRED, false, 4220)
	queue.push("Pending", &"state", INFO, false, 4230)
	queue.reset()
	_expect(_texts(queue, 4231).is_empty(), "Reset must clear visible and pending entries.")
	queue.push("One", &"state", ACTION_REQUIRED, false, 4231)
	_expect(_texts(queue, 4231) == ["One"], "Reset must also clear the deduplication history between sessions.")

func _texts(queue: Queue, now_ms: int) -> Array[String]:
	var messages: Array[String] = []
	for entry in queue.visible_entries(now_ms):
		messages.append(entry.text)
	return messages

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
