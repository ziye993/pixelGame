extends PanelContainer

signal purchase_requested(item_id: String)
signal exit_requested

const ITEMS := preload("res://ui/loot_items.gd")
const COUNTERS := ["武器与弹药", "护甲", "医疗", "食品与合成"]
const ITEM_NAMES := {
	"medkit": "医疗包", "bread": "面包",
	"pistol": "手枪", "smg": "冲锋枪", "rifle": "步枪",
	"slug_shotgun": "独头霰弹枪", "shotgun": "霰弹枪", "sniper": "狙击枪",
	"head_1": "一级头盔", "head_2": "二级头盔", "head_3": "三级头盔",
	"body_1": "一级护甲", "body_2": "二级护甲", "body_3": "三级护甲",
	"craft_pie": "苹果派", "craft_wine": "果酒", "craft_baked": "烤苹果",
}
# Ingredient counts mirror the current server recipes. Offer price, effect and
# amount always come from the received catalog.
const RECIPES := {
	"pie": {"grass": 2, "apple": 1},
	"wine": {"apple": 1},
	"bakedApple": {"wood": 1, "apple": 1},
}
const INGREDIENTS := {"apple": "苹果", "grass": "草", "wood": "木头"}
const ERRORS := {
	"not_in_shop": "请先进入商店。",
	"not_near_merchant": "需要靠近对应柜台。",
	"not_enough_gold": "金币不足。",
	"not_enough_materials": "合成材料不足。",
	"need_weapon": "需要先取得对应武器。",
	"craft_full": "该物品已达携带上限。",
	"unknown_item": "该商品已不可用。",
	"unknown_weapon": "该武器已不可用。",
	"unknown_armor": "该护甲已不可用。",
	"unknown_craft": "该配方已不可用。",
	"knife_not_sold": "该武器当前不出售。",
	"buy_failed": "该商品当前无法交易。",
}
const ERROR_EFFECTS := {
	"need_weapon": "ammo",
	"not_enough_materials": "craft",
	"craft_full": "craft",
	"unknown_craft": "craft",
	"unknown_weapon": "weapon",
	"knife_not_sold": "weapon",
	"unknown_armor": "armor",
}
const PAPER := Color("#f2f7ff")
const MUTED := Color("#b3c5d5")
const MINT := Color("#63ead2")
const GOLD := Color("#ffca69")
const DANGER := Color("#ff8b94")
const SURFACE := Color("#0b1524f5")
const EDGE := Color("#426273")

var _font := SystemFont.new()
var _catalog: Array = []
var _offer_catalog := {}
var _rows := {}
var _market := {}
var _near := -1
var _scope := 0
var _pending := ""
var _pending_scope := -1
var _pending_slow := false
var _pending_timer := Timer.new()
var _feedback_timer := Timer.new()
var _feedback_title := ""
var _feedback_body := ""
var _feedback_tone := MINT
var _interact_key := "F"
var _title: Label
var _balance: Label
var _ingredients: Label
var _feedback_head: Label
var _feedback_detail: Label
var _feedback_style: StyleBoxFlat
var _scroll: ScrollContainer
var _offers: VBoxContainer

func build() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans SC", "Microsoft YaHei"])
	set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	var style := _style(SURFACE, EDGE, 12)
	style.border_width_top = 3
	style.border_color = MINT
	add_theme_stylebox_override("panel", style)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _label(header, "战场商店", 23, PAPER)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	var exit := _button(header, "离开 [P]", false)
	exit.pressed.connect(func() -> void: exit_requested.emit())

	var resources := PanelContainer.new()
	resources.add_theme_stylebox_override("panel", _style(Color("#142337"), EDGE, 6))
	column.add_child(resources)
	var resource_row := HBoxContainer.new()
	resource_row.add_theme_constant_override("separation", 5)
	resources.add_child(resource_row)
	_texture(resource_row, ITEMS.icon("gold"), Vector2(25, 18))
	_balance = _label(resource_row, "", 15, GOLD)
	_balance.size_flags_horizontal = SIZE_EXPAND_FILL
	_ingredients = _label(resource_row, "", 13, MUTED)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_offers = VBoxContainer.new()
	_offers.size_flags_horizontal = SIZE_EXPAND_FILL
	_offers.add_theme_constant_override("separation", 6)
	_scroll.add_child(_offers)

	var feedback := PanelContainer.new()
	_feedback_style = _style(Color("#111e2d"), EDGE, 7)
	_feedback_style.border_width_left = 3
	feedback.add_theme_stylebox_override("panel", _feedback_style)
	column.add_child(feedback)
	var feedback_copy := VBoxContainer.new()
	feedback_copy.add_theme_constant_override("separation", 2)
	feedback.add_child(feedback_copy)
	_feedback_head = _label(feedback_copy, "", 16, PAPER)
	_feedback_detail = _label(feedback_copy, "", 14, MUTED)
	_feedback_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_pending_timer.one_shot = true
	_pending_timer.timeout.connect(_mark_slow)
	add_child(_pending_timer)
	_feedback_timer.one_shot = true
	_feedback_timer.timeout.connect(_finish_feedback)
	add_child(_feedback_timer)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_render_feedback()
	hide()

func set_catalog(rows: Array) -> void:
	_catalog = rows
	_offer_catalog.clear()
	for offer: Dictionary in _catalog:
		_offer_catalog[str(offer.get("id", ""))] = offer
	_near = -1
	_market.clear()
	hide()
	reset_transactions()

func reset_transactions() -> void:
	_clear_pending()
	_change_scope()
	_sync_offer_actions()

func show_state(inside: bool, state: Dictionary, gold: int) -> void:
	var near := int(state["near"]) if inside and state.get("near") != null else -1
	if near < 0 or near >= COUNTERS.size():
		if _near != -1:
			_near = -1
			hide()
			_change_scope()
		return
	var changed_counter := near != _near
	if changed_counter:
		_near = near
		_change_scope()
		_rebuild()
	var market := {
		"gold": gold,
		"primary": state.get("primary", null),
		"secondary": state.get("secondary", null),
		"apple": state.get("apple", null),
		"grass": state.get("grass", null),
		"wood": state.get("wood", null),
	}
	if changed_counter or market != _market:
		_market = market
		_balance.text = "金币 %d" % gold
		_ingredients.visible = _near == 3
		_ingredients.text = "苹果 %s  草 %s  木头 %s" % [
			_ingredient_count("apple"), _ingredient_count("grass"), _ingredient_count("wood"),
		]
		_sync_offer_actions()

func toggle_counter() -> void:
	if _near < 0:
		return
	visible = not visible
	_change_scope()
	_sync_offer_actions()

func receipt(item_id: String) -> bool:
	if _pending.is_empty() or item_id != _pending:
		return false
	var visible_here := _owns_current_scope()
	var offer: Dictionary = _offer_catalog.get(item_id, {})
	var crafted := str(offer.get("effect", "")) == "craft"
	_clear_pending()
	if visible_here:
		_show_feedback("合成成功" if crafted else "购买成功", _item_name(item_id), MINT)
	_sync_offer_actions()
	return true

func receipt_notice(item_id: String) -> String:
	var offer: Dictionary = _offer_catalog.get(item_id, {})
	return "%s %s" % ["已合成" if str(offer.get("effect", "")) == "craft" else "已购买", _item_name(item_id)]

func pending_feedback_visible() -> bool:
	return not _pending.is_empty() and is_visible_in_tree() and _owns_current_scope()

func failure(code: String) -> bool:
	if _pending.is_empty() or not ERRORS.has(code):
		return false
	var offer: Dictionary = _offer_catalog.get(_pending, {})
	if ERROR_EFFECTS.has(code) and ERROR_EFFECTS[code] != offer.get("effect"):
		return false
	var visible_here := _owns_current_scope()
	var item := _item_name(_pending)
	_clear_pending()
	if visible_here:
		_show_feedback("交易未完成", "%s · %s" % [item, str(ERRORS[code])], DANGER)
	_sync_offer_actions()
	return true

func _request(id: String) -> void:
	if not visible or not _pending.is_empty() or not _rows.has(id):
		return
	var buy: Button = _rows[id].buy
	if buy.disabled:
		return
	_feedback_timer.stop()
	_feedback_title = ""
	_feedback_body = ""
	_pending = id
	_pending_scope = _scope
	_pending_timer.start(2.0)
	_sync_offer_actions()
	purchase_requested.emit(id)

func _owns_current_scope() -> bool:
	return visible and _pending_scope == _scope

func _change_scope() -> void:
	_scope += 1
	_finish_feedback()

func _clear_pending() -> void:
	_pending = ""
	_pending_scope = -1
	_pending_slow = false
	_pending_timer.stop()

func _mark_slow() -> void:
	_pending_slow = true
	_render_feedback()

func _show_feedback(title: String, body: String, tone: Color) -> void:
	_feedback_title = title
	_feedback_body = body
	_feedback_tone = tone
	_feedback_timer.start(2.6)

func _finish_feedback() -> void:
	_feedback_title = ""
	_feedback_body = ""
	_feedback_timer.stop()
	_render_feedback()

func set_interact_key(label: String) -> void:
	_interact_key = label
	if _feedback_head != null:
		_render_feedback()

func _render_feedback() -> void:
	var title := "选择商品"
	var body := "%s / Esc 收起柜台" % _interact_key
	var tone := MUTED
	if not _pending.is_empty():
		var own_view := _owns_current_scope()
		title = "交易确认中" if own_view else "上一笔交易仍在确认"
		body = "%s · 等待服务器回执" % _item_name(_pending) if own_view else "收到回执后可继续交易"
		if _pending_slow:
			body = "服务器尚未确认，收到回执后可继续"
		tone = GOLD
	elif not _feedback_title.is_empty():
		title = _feedback_title
		body = _feedback_body
		tone = _feedback_tone
	_feedback_style.border_color = tone
	_feedback_head.text = title
	_feedback_head.add_theme_color_override("font_color", tone)
	_feedback_detail.text = body

func _rebuild() -> void:
	for child in _offers.get_children():
		_offers.remove_child(child)
		child.queue_free()
	_rows.clear()
	_scroll.scroll_vertical = 0
	_title.text = COUNTERS[_near]
	for offer: Dictionary in _catalog:
		if int(offer.get("merchant", -1)) == _near:
			_add_offer(offer)
	if _rows.is_empty():
		_label(_offers, "此柜台暂无商品", 16, MUTED)

func _add_offer(offer: Dictionary) -> void:
	var id := str(offer.id)
	var effect := str(offer.effect)
	var item := str(offer.weapon)
	var card := PanelContainer.new()
	card.custom_minimum_size.y = 60
	card.add_theme_stylebox_override("panel", _style(Color("#162437"), Color("#2e4355"), 7))
	_offers.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	card.add_child(row)
	var mark := _label(row, "医", 17, MINT) if effect == "heal" else null
	if mark != null:
		mark.custom_minimum_size.x = 36
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		_texture(row, ITEMS.icon("food" if effect == "heal_food" else item), Vector2(36, 36))
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.size_flags_vertical = SIZE_SHRINK_CENTER
	copy.add_theme_constant_override("separation", 2)
	row.add_child(copy)
	_label(copy, _item_name(id), 16, PAPER).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var detail := _label(copy, "", 13, MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var price := _label(row, "%d 金" % int(offer.price), 16, GOLD)
	price.custom_minimum_size.x = 52
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var buy := _button(row, "合成" if effect == "craft" else "购买", true)
	buy.custom_minimum_size.x = 62
	buy.size_flags_vertical = SIZE_SHRINK_CENTER
	buy.pressed.connect(_request.bind(id))
	_rows[id] = {"buy": buy, "detail": detail}

func _sync_offer_actions() -> void:
	for id in _rows:
		var offer: Dictionary = _offer_catalog[id]
		var action: Button = _rows[id].buy
		var detail: Label = _rows[id].detail
		var reason := _unavailable_reason(offer)
		var description := _offer_detail(offer)
		detail.text = "%s · %s" % [description, reason] if not reason.is_empty() else description
		detail.add_theme_color_override("font_color", GOLD if not reason.is_empty() else MUTED)
		action.tooltip_text = reason
		action.disabled = not reason.is_empty() or not _pending.is_empty()
		action.mouse_default_cursor_shape = CURSOR_ARROW if action.disabled else CURSOR_POINTING_HAND
		if id == _pending and _owns_current_scope():
			action.text = "提交中"
		else:
			action.text = "合成" if str(offer.effect) == "craft" else "购买"
	_render_feedback()

func _unavailable_reason(offer: Dictionary) -> String:
	if _market.is_empty():
		return "等待柜台同步"
	if int(_market.gold) < int(offer.price):
		return "金币不足"
	var effect := str(offer.effect)
	var item := str(offer.weapon)
	if effect == "ammo" and _market.primary != null and _market.secondary != null and item not in [_market.primary, _market.secondary]:
		return "需要对应武器"
	if effect == "craft":
		var recipe: Dictionary = RECIPES.get(item, {})
		for ingredient in recipe:
			if _market.get(ingredient) != null and int(_market[ingredient]) < int(recipe[ingredient]):
				return "材料不足"
	return ""

func _offer_detail(offer: Dictionary) -> String:
	var item := str(offer.weapon)
	match str(offer.effect):
		"ammo":
			return "增加 %d 发备弹" % int(offer.amount)
		"weapon":
			return "装备武器"
		"armor":
			return "头部护甲" if item.begins_with("head_") else "身体护甲"
		"heal":
			return "恢复 %d 生命" % int(offer.amount)
		"heal_food":
			return "恢复 %d 生命 · 获得口粮" % int(offer.amount)
		"craft":
			var recipe: Dictionary = RECIPES.get(item, {})
			var costs := PackedStringArray()
			for ingredient in recipe:
				costs.append("%s×%d" % [INGREDIENTS[ingredient], recipe[ingredient]])
			return "  ".join(costs) if not costs.is_empty() else "配方商品"
	return "柜台商品"

func _ingredient_count(id: String) -> String:
	return str(_market[id]) if _market.get(id) != null else "—"

func _fit() -> void:
	var screen := get_viewport().get_visible_rect().size
	var margin := 16.0
	var width := minf(404.0, screen.x - margin * 2.0)
	var height := minf(488.0, maxf(285.0, screen.y - 174.0))
	offset_left = -width - margin
	offset_right = -margin
	offset_top = -height * 0.5
	offset_bottom = height * 0.5

func _item_name(id: String) -> String:
	if id.begins_with("ammo_"):
		return "%s弹药" % ITEM_NAMES.get(id.trim_prefix("ammo_"), id)
	return str(ITEM_NAMES.get(id.trim_prefix("buy_"), id))

func _style(fill: Color, border: Color, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, padding)
	return box

func _label(parent: Control, value: String, pixels: int, tone: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", tone)
	parent.add_child(label)
	return label

func _texture(parent: Control, image: Texture2D, icon_size: Vector2) -> void:
	var icon := TextureRect.new()
	icon.texture = image
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = icon_size
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	parent.add_child(icon)

func _button(parent: Control, title: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 36
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", MINT if primary else PAPER)
	button.add_theme_color_override("font_hover_color", Color("#ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("#f2f7ff"))
	button.add_theme_color_override("font_disabled_color", Color("#92a7ba"))
	button.add_theme_stylebox_override("normal", _style(Color("#193640") if primary else Color("#1b2c3f"), EDGE, 4))
	button.add_theme_stylebox_override("hover", _style(Color("#214754"), MINT, 4))
	button.add_theme_stylebox_override("pressed", _style(Color("#10242d"), MINT, 4))
	button.add_theme_stylebox_override("disabled", _style(Color("#1a2936"), Color("#314657"), 4))
	var focus := _style(Color.TRANSPARENT, PAPER, 2)
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	parent.add_child(button)
	return button
