extends ColorRect

signal transfer(action: String)
signal transfer_feedback(message: String, succeeded: bool)
const ITEMS := preload("res://ui/loot_items.gd")
const MINT := Color("#65eed1")
const GOLD := Color("#ffca77")
const DIM := Color("#a3b9c3")
const ERROR := Color("#ff9c91")
const WAIT_MS := 2800
var SLOT_NAMES := {"primary":Locale.tr_key("inventory.primary.weapon.704f35"),"secondary":Locale.tr_key("inventory.senjata.sekunder.36afab"),"head":Locale.tr_key("inventory.helmet.bb6712"),"body":Locale.tr_key("shop.armor.b958ca")}
const CARRY_KEYS := ["primary", "secondary", "head", "body", "gold", "spare", "primaryAmmo", "secondaryAmmo", "slot", "mag", "reserve"]
var box_id := ""
var _contents := {}
var _inventory := {}
var _rows := VBoxContainer.new()
var _slots := GridContainer.new()
var _pack := VBoxContainer.new()
var _pack_header := PanelContainer.new()
var _status := Label.new()
var _close_button := Button.new()
var _targets := {}
var _drag := {}
var _pending := {}
var _stale_revisions := {}
var _last_sequence := 0
var _wait_until_ms := 0

func _style(bg: Color, border: Color, padding := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		s.set_content_margin(side,padding)
	return s

func _label(parent: Control, value: String, px: int, tint: Color) -> Label:
	var l := Label.new()
	l.text = value
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	parent.add_child(l)
	return l

func set_interact_key(label: String) -> void:
	_close_button.text = Locale.tr_key("loot.close.esc.b1da9f") % label

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("#07111ddc")
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Segoe UI","Yu Gothic UI","Meiryo UI","Microsoft YaHei UI","Noto Sans CJK JP"])
	theme = Theme.new()
	theme.default_font = face
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var shell := PanelContainer.new()
	var shell_style := _style(Color("#162635"),Color("#496170"),16)
	shell_style.border_width_top = 3
	shell_style.border_color = Color("#428776")
	shell.add_theme_stylebox_override("panel",shell_style)
	center.add_child(shell)
	var layout := VBoxContainer.new()
	shell.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	_label(header,Locale.tr_key("loot.battlefield.search.ccda2f"),25,Color.WHITE).size_flags_horizontal = SIZE_EXPAND_FILL
	set_interact_key("F")
	_close_button.focus_mode = FOCUS_NONE
	_close_button.pressed.connect(dismiss)
	header.add_child(_close_button)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation",16)
	layout.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 295
	cols.add_child(left)
	_section(left,Locale.tr_key("loot.abandoned.equipment.box.0ac4c0"),GOLD)
	_scroll(left,_rows,320)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 427
	cols.add_child(right)
	_section(right,Locale.tr_key("loot.my.equipment.4a9b88"),MINT)
	_slots.columns = 2
	right.add_child(_slots)
	right.add_child(_pack_header)
	_label(_pack_header,Locale.tr_key("loot.personal.backpack.drag.here.to.store.1f6753"),16,MINT)
	_bind_target(_pack_header,"pack")
	_scroll(right,_pack,142)
	_bind_target(_pack,"pack")
	_bind_target(_pack.get_parent(),"pack")
	layout.add_child(_status)
	_status.custom_minimum_size.y = 27
	_status.add_theme_font_size_override("font_size", 14)
	_idle_hint()
	hide()
	set_process(false)

func _section(parent: Control, caption: String, accent: Color) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(3,0)
	stripe.color = accent
	row.add_child(stripe)
	_label(row,caption,19,accent)

func _scroll(parent: Control, list: VBoxContainer, height: int) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)

func _idle_hint() -> void:
	_set_status(Locale.tr_key("loot.drag.to.the.equipment.slot.to.wear.or.repl.b83c06"), DIM)

func _set_status(message: String, tint: Color) -> void:
	_status.text = message
	_status.add_theme_color_override("font_color", tint)

func dismiss() -> void:
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	hide()
	box_id = ""
	_contents = {}
	_inventory = {}
	_drag = {}
	_pending = {}
	_stale_revisions = {}
	_last_sequence = 0
	_wait_until_ms = 0
	set_process(false)

func _clear(list: Container) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()

func present(id: String, contents: Dictionary, inventory: Dictionary) -> void:
	if visible and id != box_id:
		dismiss()
	var carried := {}
	for key in CARRY_KEYS + ITEMS.MATERIALS + ITEMS.FOODS:
		carried[key] = inventory.get(key)
	if visible and id == box_id and contents == _contents and carried == _inventory:
		return
	if visible and id == box_id and not _drag.is_empty():
		_drag = {}
		if get_viewport().gui_is_dragging():
			get_viewport().gui_cancel_drag()
		_set_status(Locale.tr_key("loot.items.in.the.chest.or.backpack.have.been.u.1559bd"), GOLD)
	box_id = id
	_contents = contents.duplicate(true)
	_inventory = carried.duplicate(true)
	_clear(_rows)
	_clear(_slots)
	_clear(_pack)
	_targets.clear()
	_targets["pack"] = _pack_header
	for entry in ITEMS.entries(contents):
		_source(_rows,entry,"box",int(contents.get("revision",0)))
	if _rows.get_child_count() == 0:
		_label(_rows,Locale.tr_key("loot.the.box.is.empty.c05a2b"),15,DIM)
	for key: String in SLOT_NAMES:
		var equipped := str(carried[key]) if carried[key] else ""
		var detail := str(SLOT_NAMES[key])
		if key in ["primary","secondary"] and equipped != "":
			var ammo = carried[key+"Ammo"]
			if _item_count(carried, "slot") == (1 if key == "primary" else 2):
				ammo = [carried.mag,carried.reserve]
			if ammo is Array and ammo.size() == 2:
				detail += "   %d / %d" % ammo
		var tile := _card(_slots,equipped if equipped else key,ITEMS.title(equipped) if equipped else Locale.tr_key("loot.empty.slot.469952"),detail)
		tile.custom_minimum_size.x = 207
		_bind_target(tile,key)
		_targets[key] = tile
	var spare: Dictionary = carried.spare if carried.spare is Dictionary else {}
	for entry in ITEMS.entries(spare):
		_source(_pack,entry,"spare",int(spare.get("revision",0)))
	for key in ITEMS.MATERIALS+ITEMS.FOODS+["gold"]:
		if carried[key] and int(carried[key]) > 0:
			var tile := _card(_pack,key,ITEMS.title(key),"× %d"%int(carried[key]))
			_bind_target(tile,"pack")
	if _pack.get_child_count() == 0:
		_bind_target(_card(_pack,"",Locale.tr_key("loot.backpack.is.empty.2a9c2e"),Locale.tr_key("loot.equipment.and.supplies.can.be.stored.here.ffc03a")),"pack")
	_refresh_targets()
	_refresh_source_cursors()
	show()

func sync_snapshot(contents: Variant, inventory: Dictionary, sequence := 0) -> void:
	if not visible or (sequence > 0 and sequence <= _last_sequence):
		return
	if sequence > 0:
		_last_sequence = sequence
	if not contents is Dictionary:
		# An absent box may have been emptied, expired, or left interaction range.
		# The existing protocol provides no receipt that distinguishes those cases.
		var message := Locale.tr_key("loot.the.box.is.empty.or.out.of.search.range.290d03")
		if not _pending.is_empty():
			message = Locale.tr_key("loot.the.chest.is.no.longer.available.equipment.dac41b")
		dismiss()
		transfer_feedback.emit(message, false)
		return
	if int(contents.get("revision", 0)) < int(_contents.get("revision", 0)):
		return
	_resolve_pending(contents, inventory)
	if visible:
		present(box_id, contents, inventory)

func resolve_failure(code: String) -> bool:
	if _pending.is_empty():
		return false
	var message: String = {
		"loot_changed": Locale.tr_key("loot.the.item.list.has.changed.please.select.ag.a488af"),
		"loot_unavailable": Locale.tr_key("loot.this.item.can.no.longer.be.moved.please.ch.627a00"),
	}.get(code, "")
	if code == "cannot_use" and _pending.from == "spare":
		message = Locale.tr_key("loot.this.backup.item.cannot.be.equipped.at.thi.85763c")
	if message.is_empty():
		return false
	if code in ["loot_changed", "loot_unavailable"]:
		_stale_revisions[_pending.from] = int(_pending.source.revision) - 1
	_finish_transfer(message, false)
	return true

func _process(_delta: float) -> void:
	if _wait_until_ms != 0 and Time.get_ticks_msec() >= _wait_until_ms:
		_wait_until_ms = 0
		_set_status(Locale.tr_key("loot.transfer.confirmation.not.yet.received.ple.7314cf"), GOLD)
		set_process(false)

func _crate(contents: Variant) -> Dictionary:
	var crate := {"revision": 0, "guns": [], "items": {}}
	if not contents is Dictionary:
		return crate
	crate.revision = int(contents.get("revision", 0))
	for gun: Array in contents.get("guns", []):
		if gun.size() == 3:
			crate.guns.append([str(gun[0]), int(gun[1]), int(gun[2])])
	var items: Dictionary = contents.get("items", {})
	for key in items:
		crate.items[key] = int(items[key])
	return crate

func _item_count(inventory: Dictionary, item: String) -> int:
	var amount = inventory.get(item)
	return int(amount) if amount != null else 0

func _slot_value(inventory: Dictionary, slot: String) -> Variant:
	var value = inventory.get(slot)
	var id := str(value) if value != null else ""
	if slot not in ["primary", "secondary"]:
		return id
	var ammo = inventory.get(slot + "Ammo")
	return [id, int(ammo[0]), int(ammo[1])] if ammo is Array and ammo.size() == 2 else [id, 0, 0]

func _remove_one(items: Dictionary, item: String) -> void:
	if int(items[item]) > 1:
		items[item] -= 1
	else:
		items.erase(item)

func _expected_transfer(payload: Dictionary, target: String) -> Dictionary:
	var from := str(payload.from)
	var source := _crate(_contents if from == "box" else _inventory.get("spare"))
	var key := str(payload.key)
	var destination := target
	var before: Variant
	var after: Variant
	if key.begins_with("#"):
		var index := key.trim_prefix("#").to_int()
		if index < 0 or index >= source.guns.size() or source.guns[index][0] != payload.id:
			return {}
		var gun: Array = source.guns[index]
		if target == "pack":
			destination = "spare"
			before = _crate(_inventory.get("spare"))
			after = before.duplicate(true)
			after.guns.append(gun)
			after.revision += 1
			source.guns.remove_at(index)
		else:
			before = _slot_value(_inventory, target)
			after = gun
			if before[0] == "":
				source.guns.remove_at(index)
			else:
				source.guns[index] = before
	else:
		var amount := int(source.items.get(key, 0))
		if amount <= 0 or key != payload.id:
			return {}
		if SLOT_NAMES.has(target):
			before = _slot_value(_inventory, target)
			after = key
			_remove_one(source.items, key)
			if before != "":
				source.items[before] = int(source.items.get(before, 0)) + 1
		elif ITEMS.slot(key) in ["head", "body"]:
			destination = "spare"
			before = _crate(_inventory.get("spare"))
			after = before.duplicate(true)
			after.items[key] = int(after.items.get(key, 0)) + 1
			after.revision += 1
			_remove_one(source.items, key)
		else:
			destination = "bakedApple" if key == "baked_apple" else key
			before = _item_count(_inventory, destination)
			after = mini(int(before) + amount, 2147483647 if key == "gold" else 4294967295)
			source.items.erase(key)
	source.revision += 1
	return {"from": from, "id": str(payload.id), "source": source, "destination": destination, "before": before, "after": after}

func _resolve_pending(contents: Dictionary, inventory: Dictionary) -> void:
	if _pending.is_empty():
		return
	var current := _crate(contents if _pending.from == "box" else inventory.get("spare"))
	var expected: Dictionary = _pending.source
	if current.revision < expected.revision:
		return
	var destination := str(_pending.destination)
	var title := ITEMS.title(_pending.id)
	var is_equipment := SLOT_NAMES.has(destination) or destination == "spare"
	var received: Variant
	if destination == "spare":
		received = _crate(inventory.get("spare"))
	elif SLOT_NAMES.has(destination):
		received = _slot_value(inventory, destination)
	else:
		received = _item_count(inventory, destination)
	if current != expected or received != _pending.after or received == _pending.before:
		_finish_transfer(Locale.tr_key("loot.item.list.updated.this.transfer.cannot.be.8a5366"), false)
	elif is_equipment:
		_finish_transfer((Locale.tr_key("loot.saved.bcfe2e") if destination == "spare" else Locale.tr_key("loot.equipped.9ee2ec")) + title, true)
	else:
		# Passive pickups can change fungible inventory in the same view. Report
		# the authoritative resulting count without attributing it to this drag.
		_finish_transfer(Locale.tr_key("loot.inventory.synchronized.740711") % [title, received], true, false)

func _finish_transfer(message: String, succeeded: bool, notify := true) -> void:
	_pending = {}
	_wait_until_ms = 0
	set_process(false)
	_set_status(message, MINT if succeeded else ERROR)
	_refresh_source_cursors()
	if notify:
		transfer_feedback.emit(message, succeeded)

func _card(parent: Container, id: String, title: String, detail: String) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override("panel",_style(Color("#213442"),Color("#374b58"),4))
	parent.add_child(tile)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(49,34)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	if not id.is_empty():
		icon.texture = ITEMS.icon(id)
	row.add_child(icon)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",0)
	stack.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(stack)
	_label(stack,title,15,Color("#eef7fa"))
	_label(stack,detail,12,DIM)
	return tile

func _source(parent: Container, entry: Dictionary, source: String, revision: int) -> void:
	var tile := _card(parent,entry.id,ITEMS.title(entry.id),entry.detail)
	tile.set_meta("loot_source", source)
	var payload := {"box":box_id,"from":source,"revision":revision,"key":entry.key,"id":entry.id}
	tile.set_drag_forwarding(_begin_drag.bind(payload,tile),_can_drop.bind("pack" if source == "spare" else ""),_drop.bind("pack" if source == "spare" else ""))

func _begin_drag(_at: Vector2,payload: Dictionary,tile: Control) -> Variant:
	if not _source_available(payload):
		return null
	_drag = payload
	var preview := PanelContainer.new()
	preview.add_theme_stylebox_override("panel",_style(Color("#183e45"),MINT))
	_label(preview,ITEMS.title(payload.id),16,Color.WHITE)
	tile.set_drag_preview(preview)
	_refresh_targets()
	_set_status(Locale.tr_key("loot.dragging.c11a44") + ITEMS.title(payload.id), MINT)
	return payload

func _bind_target(tile: Control, target: String) -> void:
	tile.set_drag_forwarding(Callable(),_can_drop.bind(target),_drop.bind(target))

func _source_available(payload: Variant) -> bool:
	if not payload is Dictionary or payload.get("box", "") != box_id or not visible or not _pending.is_empty():
		return false
	var from := str(payload.get("from", ""))
	if from not in ["box", "spare"] or not payload.has("id") or not payload.has("key"):
		return false
	var revision := _source_revision(from)
	return revision > int(_stale_revisions.get(from, -1)) and int(payload.get("revision", -1)) == revision

func _source_revision(from: String) -> int:
	var spare = _inventory.get("spare")
	var source: Dictionary = _contents if from == "box" else (spare if spare is Dictionary else {})
	return int(source.get("revision", 0))

func _valid(payload: Variant, target: String) -> bool:
	if not _source_available(payload):
		return false
	if target == "pack":
		return payload.from == "box"
	return SLOT_NAMES.has(target) and target == ITEMS.slot(payload.id)

func _refresh_source_cursors() -> void:
	for tile: Control in _rows.get_children() + _pack.get_children():
		var from := str(tile.get_meta("loot_source", ""))
		if not from.is_empty():
			var stale := _source_revision(from) <= int(_stale_revisions.get(from, -1))
			var locked := not _pending.is_empty() or stale
			tile.modulate = Color(0.83, 0.86, 0.91) if locked else Color.WHITE
			tile.mouse_default_cursor_shape = CURSOR_WAIT if locked else CURSOR_DRAG

func _refresh_targets() -> void:
	for target in _targets:
		var valid := not _drag.is_empty() and _valid(_drag,target)
		_targets[target].add_theme_stylebox_override("panel",_style(Color("#254740") if valid else Color("#213442"),MINT if valid else Color("#374b58"),4))
	if not visible:
		_idle_hint()

func _can_drop(_at: Vector2,payload: Variant,target: String) -> bool:
	if not _pending.is_empty():
		return false
	var valid := _valid(payload,target)
	if valid:
		var old = _inventory.get(target)
		if target == "pack":
			_set_status(Locale.tr_key("loot.release.and.put.in.backpack.7ab14c") + ITEMS.title(payload.id), MINT)
		elif old:
			_set_status(Locale.tr_key("loot.substituted.ad9509") + ITEMS.title(str(old)) + Locale.tr_key("loot.transfer.of.old.equipment.12a9c8") + (Locale.tr_key("loot.box.41a163") if payload.from == "box" else Locale.tr_key("loot.backpack.ff3d08")), MINT)
		else:
			_set_status(Locale.tr_key("loot.release.equipment.ea5c82") + ITEMS.title(payload.id), MINT)
	elif payload is Dictionary and payload.has("id"):
		_set_status(Locale.tr_key("loot.cannot.be.placed.here.aef2ff") + ITEMS.title(payload.id), ERROR)
	return valid

func _drop(at: Vector2,payload: Variant,target: String) -> void:
	if not _can_drop(at,payload,target):
		return
	_pending = _expected_transfer(payload, target)
	if _pending.is_empty():
		_set_status(Locale.tr_key("loot.the.item.list.has.changed.please.select.ag.a488af"), ERROR)
		return
	_drag = {}
	_refresh_targets()
	_refresh_source_cursors()
	_wait_until_ms = Time.get_ticks_msec() + WAIT_MS
	_set_status(Locale.tr_key("loot.waiting.for.server.confirmation.618d1a") + ITEMS.title(payload.id), GOLD)
	set_process(true)
	if payload.from == "spare":
		transfer.emit("equipSpare:%d:%s"%[payload.revision,payload.key])
	else:
		transfer.emit("loot:%s:%d:%s%s"%[box_id,payload.revision,"stow/" if target == "pack" else "",payload.key])

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and not _drag.is_empty():
		_drag = {}
		_refresh_targets()
		_idle_hint()
