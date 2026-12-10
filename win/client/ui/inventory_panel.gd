extends Control

signal use_requested(id: String)
signal close_requested
signal select_slot_requested(slot: int)
signal weapon_slot_feedback(slot: int, state: String, detail: String)

const ART := preload("res://presentation/voxel_weapon_art.gd")
const PANEL := Vector2(866, 464)
const PAPER := Color("#e6f3f2")
const MUTED := Color("#9eb5bc")
const EDGE := Color("#354b59")
const MINT := Color("#62efd4")
const AMBER := Color("#ffca69")
const PINK := Color("#f788bb")
const DANGER := Color("#ff8b9a")
const ITEMS := preload("res://ui/loot_items.gd")
var SLOT_NAMES := [Locale.tr_key("inventory.primary.weapon.704f35"), Locale.tr_key("inventory.senjata.sekunder.36afab"), Locale.tr_key("lobby.melee.404d12")]
const SLOT_START := 290
const SLOT_PITCH := 27
const SLOT_WAIT_HINT := 0.18
const SLOT_TIMEOUT := 2.0
const SLOT_RESULT_TIME := 1.55

var data := {}
var font := SystemFont.new()
var model_view := SubViewport.new()
var mount := Node3D.new()
var model: Node3D
var weapon_id := ""
const LIST_TOP := 137
const ROW_HEIGHT := 30
var held: Array[String] = []
var spares: Array[Dictionary] = []
var scroll_row := 0
var hover := ""
var hover_slot := 0
var pending_slot := 0
var switch_timeout := Timer.new()
var _slot_ids: Array[String] = ["", "", ""]
## Slot 3: the Leader 03 hammer, or empty for every other character.
var melee_id := ""
var _equipped_slot := 3
var _slot_authority_ready := false
var _feedback_slot := 0
var _slot_state := "idle"
var _inventory_key := "Tab"
var _slot_detail := ""
var _show_waiting := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	font.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Microsoft YaHei UI", "Noto Sans CJK JP"])
	model_view.size = Vector2i(528, 208)
	model_view.transparent_bg = true
	model_view.own_world_3d = true
	add_child(model_view)
	model_view.add_child(mount)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = .83
	model_view.add_child(camera)
	camera.position = Vector3(-.45, .3, 3.5)
	camera.look_at(Vector3.ZERO)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 20, 0)
	light.light_energy = 1.35
	model_view.add_child(light)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = .85
	camera.environment = env
	mount.rotation = Vector3.ZERO
	mount.rotate_y(1.05)
	mount.rotate(Vector3.BACK, deg_to_rad(-75))
	resized.connect(queue_redraw)
	switch_timeout.one_shot = true
	add_child(switch_timeout)
	switch_timeout.timeout.connect(_advance_slot_feedback)
	mouse_exited.connect(_clear_hover)
	visibility_changed.connect(func() -> void:
		if not visible:
			_clear_hover())

func set_inventory_key(label: String) -> void:
	if label != _inventory_key:
		_inventory_key = label
		queue_redraw()

func clear_selection_feedback() -> void:
	if _slot_state == "idle" and pending_slot == 0:
		return
	_clear_pending_slot()
	_set_slot_feedback(0, "idle", "")

func _clear_pending_slot() -> void:
	pending_slot = 0
	_show_waiting = false
	switch_timeout.stop()

func _clear_hover() -> void:
	hover = ""
	hover_slot = 0
	queue_redraw()

func observe_weapon_slots(state: Dictionary) -> void:
	if not state.has("slot"):
		return
	var equipped := int(state["slot"])
	if equipped < 1 or equipped > 3:
		return
	var slots: Array[String] = [str(state.get("primary", "")), str(state.get("secondary", "")), melee_id]
	var equipped_changed := equipped != _equipped_slot
	if slots != _slot_ids or equipped_changed:
		_slot_ids = slots
		_equipped_slot = equipped
		queue_redraw()
	_slot_authority_ready = true
	if pending_slot == 0:
		if equipped_changed:
			clear_selection_feedback()
		return
	if _slot_ids[pending_slot - 1].is_empty():
		reject_weapon_slot("empty_weapon_slot")
	elif equipped == pending_slot:
		var item := _slot_ids[equipped - 1]
		_clear_pending_slot()
		_finish_slot_feedback(equipped, "confirmed", Locale.tr_key("inventory.equipped.fd9c04") % ITEMS.title(item))

func request_weapon_slot(slot: int) -> bool:
	if not _slot_authority_ready or slot < 1 or slot > 3 or pending_slot != 0 or slot == _equipped_slot:
		return false
	if _slot_ids[slot - 1].is_empty():
		if _slot_state != "empty" or _feedback_slot != slot:
			_finish_slot_feedback(slot, "empty", Locale.tr_key("inventory.there.are.no.weapons.in.this.slot.afe74b"))
		return false
	pending_slot = slot
	_show_waiting = false
	_set_slot_feedback(slot, "pending", Locale.tr_key("inventory.switching.weapons.ece37d"))
	switch_timeout.start(SLOT_WAIT_HINT)
	select_slot_requested.emit(slot)
	return true

func reject_weapon_slot(code: String) -> void:
	if pending_slot == 0:
		return
	var rejected := pending_slot
	_clear_pending_slot()
	var detail := Locale.tr_key("inventory.this.field.is.already.empty.d40f41") if code == "empty_weapon_slot" else Locale.tr_key("inventory.unable.to.switch.to.this.field.66db1b")
	_finish_slot_feedback(rejected, "denied", detail)

func _advance_slot_feedback() -> void:
	if pending_slot == 0:
		clear_selection_feedback()
	elif not _show_waiting:
		_show_waiting = true
		queue_redraw()
		switch_timeout.start(SLOT_TIMEOUT - SLOT_WAIT_HINT)
	else:
		var expired := pending_slot
		_clear_pending_slot()
		_finish_slot_feedback(expired, "timeout", Locale.tr_key("inventory.no.confirmation.received.you.can.select.ag.4f0b90"))

func _finish_slot_feedback(slot: int, state: String, detail: String) -> void:
	_set_slot_feedback(slot, state, detail)
	switch_timeout.start(SLOT_RESULT_TIME)

func _set_slot_feedback(slot: int, state: String, detail: String) -> void:
	_feedback_slot = slot
	_slot_state = state
	_slot_detail = detail
	queue_redraw()
	weapon_slot_feedback.emit(slot, state, detail)

func present(state: Dictionary) -> void:
	observe_weapon_slots(state)
	if state != data:
		data = state.duplicate(true)
		held.clear()
		for id in ITEMS.MATERIALS + ITEMS.FOODS:
			if int(data.get(id, 0)) > 0:
				held.append(id)
		var spare: Dictionary = data.spare if data.get("spare") is Dictionary else {}
		spares = ITEMS.entries(spare)
		scroll_row = clampi(scroll_row,0,maxi(0,held.size()+spares.size()-9))
		queue_redraw()
	var id := str(data.get("weapon",""))
	if id != weapon_id or model == null:
		weapon_id = id
		if model != null:
			model.free()
		model = ART.compose(id)
		mount.add_child(model)
		model.position.y = -.17
		model_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	show()

func _zoom() -> float:
	return minf(size.x / (PANEL.x + 32), size.y / (PANEL.y + 26))

func _text(x: float, y: float, value: String, px: int, tint := PAPER) -> void:
	var zoom := _zoom()
	var origin := (size - PANEL * zoom) * .5
	var baseline := (origin + Vector2(x, y) * zoom).round()
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_string(font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(1, roundi(px * zoom)), tint)
	draw_set_transform(origin, 0, Vector2.ONE * zoom)

func _box(x: float,y: float,w: float,h: float,tint: Color) -> void:
	draw_rect(Rect2(x,y,w,h),tint)

func _icon(id: String, at: Vector2, pixel: int) -> void:
	var rows: Array = ITEMS.ICONS[id]
	var colors: Array = ITEMS.PALETTES[id]
	_pixels(rows, colors, at, pixel)

func _pixels(rows: Array, colors: Array, at: Vector2, pixel: int) -> void:
	for y in rows.size():
		for x in str(rows[y]).length():
			var shade := int(str(rows[y])[x])
			if shade > 0:
				draw_rect(Rect2(at + Vector2(x,y)*pixel,Vector2.ONE*pixel),Color(colors[shade-1]))

func _armor_slot(x: int, kind: String, title: String) -> void:
	var id := str(data.get(kind,""))
	var equipped := ITEMS.ARMOR.has(id)
	var level := int(id.right(1)) if equipped else 0
	var rows: Array = ITEMS.ARMOR[id if equipped else kind + "_2"]
	_box(x,373,143,39,Color("#20303d"))
	_box(x+3,375,38,35,Color("#192631"))
	_pixels(rows, ITEMS.ARMOR_COLORS[level], Vector2(x+8,392-rows.size()), 2)
	_text(x+48,389,title,13,MUTED)
	_text(x+48,406,(Locale.tr_key("inventory.level.0aeb2f") % level) if equipped else Locale.tr_key("inventory.belum.dipasang.7ad7a8"),14,PAPER if equipped else MUTED)

func _slot_rect(slot: int) -> Rect2:
	return Rect2(24, SLOT_START + (slot - 1) * SLOT_PITCH, 292, 25)

func _slot_feedback_color(state: String) -> Color:
	match state:
		"pending", "timeout": return AMBER
		"denied": return DANGER
		"confirmed": return MINT
	return MUTED

func _draw_weapon_slot(slot: int) -> void:
	var rect := _slot_rect(slot)
	var top := rect.position.y
	var item := _slot_ids[slot - 1]
	var equipped := _slot_authority_ready and slot == _equipped_slot
	var state := _slot_state if slot == _feedback_slot else "idle"
	var fill := Color("#20303d")
	var border := EDGE
	var badge := ""
	if item.is_empty():
		fill = Color("#172430")
		badge = Locale.tr_key("inventory.empty.column.0d8cf5")
	elif equipped:
		fill = Color("#25444a")
		border = MINT
		badge = Locale.tr_key("inventory.equipped.7a7f26")
	elif hover_slot == slot and pending_slot == 0:
		fill = Color("#29414c")
		badge = Locale.tr_key("inventory.switch.2f116b")
	if state in ["pending", "denied", "timeout", "confirmed"]:
		border = _slot_feedback_color(state)
		match state:
			"pending": badge = Locale.tr_key("inventory.zapping.72421a") if _show_waiting else ""
			"denied": badge = Locale.tr_key("inventory.switch.failed.9e2fdc")
			"timeout": badge = Locale.tr_key("inventory.unconfirmed.0642fa")
			"confirmed": badge = Locale.tr_key("inventory.switched.1dfbf8")
	draw_rect(rect, fill)
	draw_rect(rect, border, false, 1.0)
	if equipped or state == "pending":
		_box(24, top + 1, 3, rect.size.y - 2, border)
	_box(31, top + 4, 20, 17, Color("#182631"))
	_text(37, top + 18, str(slot), 13, border if equipped or state == "pending" else MUTED)
	_text(58, top + 18, SLOT_NAMES[slot - 1], 13, MINT if equipped else MUTED)
	_text(125, top + 18, ITEMS.title(item) if not item.is_empty() else "—", 14, MUTED if item.is_empty() else PAPER)
	if not badge.is_empty():
		var badge_color := _slot_feedback_color(state) if state != "idle" else (MINT if equipped else MUTED)
		var badge_x := 299.0 - 12.0 * badge.length()
		_text(badge_x, top + 18, badge, 12, badge_color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#071018d9"))
	draw_set_transform((size-PANEL*_zoom())*.5,0,Vector2.ONE*_zoom())
	_box(4,6,866,464,Color("#090e18"))
	_box(0,0,866,464,EDGE)
	_box(1,1,864,462,Color("#14202d"))
	_box(1,1,864,69,Color("#1e3040"))
	_box(0,0,224,4,MINT)
	_box(24,21,6,28,MINT)
	_text(44,47,Locale.tr_key("inventory.tactical.backpack.00c161"),29)
	_text(183,46,"FIELD INVENTORY",14,MINT)
	_text(664,43,Locale.tr_key("inventory.gold.61f608"),14,MUTED)
	_text(706,45,str(data.get("gold",0)),20,AMBER)
	_box(790,19,53,31,EDGE)
	_text(801,41,Locale.tr_key("inventory.off.6c14bd"),14)
	_text(24,99,Locale.tr_key("inventory.equipment.69855b"),18)
	_text(359,99,Locale.tr_key("inventory.carried.supplies.e7d38f"),18)
	_box(337,88,1,322,EDGE)
	_box(24,111,292,114,Color("#223c49"))
	for x in range(26,313,18):
		draw_line(Vector2(x,112),Vector2(x,224),Color("#2c4652"))
	for y in range(116,225,18):
		draw_line(Vector2(25,y),Vector2(315,y),Color("#2c4652"))
	if model != null:
		draw_texture_rect(model_view.get_texture(),Rect2(40,115,260,103),false)
	_text(34,130,Locale.tr_key("inventory.hand.736b78"),12,MINT)
	_text(24,253,ITEMS.title(weapon_id),22)
	_text(24,280,Locale.tr_key("inventory.magazine.ammo.6c606e"),14,MUTED)
	_text(126,281,"%d / %d" % [data.get("mag",0),data.get("reserve",0)],18,MINT)
	for slot in range(1, 4):
		_draw_weapon_slot(slot)
	_armor_slot(24,"head",Locale.tr_key("inventory.helmet.bb6712"))
	_armor_slot(173,"body",Locale.tr_key("shop.armor.b958ca"))
	_box(359,111,484,24,Color("#1c2b39"))
	_text(371,128,Locale.tr_key("inventory.item.5c2475"),13,MUTED)
	_text(544,128,Locale.tr_key("inventory.purpose.7c49c8"),13,MUTED)
	_text(672,128,Locale.tr_key("inventory.quantity.b9ae89"),13,MUTED)
	var using := str(data.get("using",""))
	var total := held.size()+spares.size()
	if total > 9:
		_text(702,99,Locale.tr_key("inventory.wheels.184179")%[scroll_row+1,mini(scroll_row+9,total),total],13,MUTED)
	if total == 0:
		_text(371,172,Locale.tr_key("inventory.there.are.no.items.in.your.backpack.yet.cd4090"),16,MUTED)
	for i in range(scroll_row,mini(total,scroll_row+9)):
		var y := LIST_TOP + (i-scroll_row) * ROW_HEIGHT
		if i >= held.size():
			var entry := spares[i-held.size()]
			_box(359,y,484,ROW_HEIGHT-2,Color("#20313e"))
			draw_texture_rect(ITEMS.icon(entry.id),Rect2(363,y,40,28),false)
			_text(412,y+20,ITEMS.title(entry.id),15)
			_text(544,y+20,Locale.tr_key("inventory.backup.equipment.5409bf"),14,MUTED)
			_text(672,y+20,entry.detail,14,AMBER)
			_text(770,y+20,Locale.tr_key("inventory.equip.1faf33"),14,MINT)
			continue
		var id := held[i]
		var food_index := ITEMS.FOODS.find(id)
		var usable := food_index >= 0 and using.is_empty()
		_box(359,y,484,ROW_HEIGHT-2,Color("#29414c") if usable and hover == id else Color("#20313e"))
		_icon(id,Vector2(373,y+5),3)
		_text(412,y+20,Locale.tr_key(str(ITEMS.TITLES[id])),15)
		var detail := Locale.tr_key("inventory.ration.dcb0a9") if id == "food" else Locale.tr_key("inventory.materials.ce6017")
		if food_index >= 0:
			detail = Locale.tr_key(str(ITEMS.EFFECT[food_index]))
		_text(544,y+20,detail,14,MUTED)
		_text(672,y+20,str(data[id]),16,AMBER)
		if food_index >= 0:
			_text(770,y+20,Locale.tr_key("inventory.in.use.18f6eb") if using == id else (Locale.tr_key("inventory.use.0e2d3a") if usable else Locale.tr_key("inventory.waiting.25d23b")),14,MINT if usable or using == id else MUTED)
	_box(1,417,864,46,Color("#1c2b39"))
	_text(24,447,Locale.tr_key("inventory.lives.ecf50f") % int(data.get("hp",0)),16,PINK)
	_text(152,447,Locale.tr_key("inventory.satiation.245108") % int(data.get("satiety",0)),16,AMBER)
	if not _slot_detail.is_empty():
		_text(329, 446, _slot_detail, 15, _slot_feedback_color(_slot_state))
	_text(680,446,Locale.tr_key("inventory.esc.collapse.backpack.0719bf") % _inventory_key,15,MUTED)

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouse):
		return
	var p: Vector2 = (event.position-(size-PANEL*_zoom())*.5)/_zoom()
	var slot := floori((p.y - SLOT_START) / SLOT_PITCH) + 1
	if slot < 1 or slot > 3 or not _slot_rect(slot).has_point(p):
		slot = 0
	var row := floori((p.y - LIST_TOP) / ROW_HEIGHT)
	var index_in_pack := row+scroll_row
	var on_row := row >= 0 and row < 9 and Rect2(359,LIST_TOP + row*ROW_HEIGHT,484,ROW_HEIGHT-2).has_point(p)
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and Rect2(359,LIST_TOP,484,270).has_point(p):
		scroll_row = clampi(scroll_row+(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1),0,maxi(0,held.size()+spares.size()-9))
		queue_redraw()
		accept_event()
		return
	var item := ""
	if on_row and index_in_pack < held.size():
		item = held[index_in_pack]
	if hover != item or hover_slot != slot:
		hover = item
		hover_slot = slot
		queue_redraw()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if Rect2(790,19,53,31).has_point(p):
			close_requested.emit()
		elif slot > 0:
			request_weapon_slot(slot)
		elif item in ITEMS.FOODS and str(data.get("using","")).is_empty():
			use_requested.emit(item)
		elif on_row and index_in_pack >= held.size() and index_in_pack < held.size()+spares.size():
			var entry := spares[index_in_pack-held.size()]
			use_requested.emit("equipSpare:%d:%s"%[int(data.spare.get("revision",0)),entry.key])
		accept_event()
