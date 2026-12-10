extends PanelContainer

signal purchase_requested(item_id: String)
signal exit_requested

const ITEMS := preload("res://ui/loot_items.gd")
var COUNTERS := [Locale.tr_key("shop.weapons.and.ammunition.4e4bb5"), Locale.tr_key("shop.armor.b958ca"), Locale.tr_key("shop.medical.7e5c5a"), Locale.tr_key("shop.food.and.synthesis.00251e")]
var ITEM_NAMES := {
	"medkit": Locale.tr_key("shop.medical.kit.5eddf8"), "bread": Locale.tr_key("shop.bread.008cea"),
	"pistol": Locale.tr_key("lobby.pistol.174371"), "smg": Locale.tr_key("lobby.smg.cab3f6"), "rifle": Locale.tr_key("lobby.rifle.cd4fa5"),
	"slug_shotgun": Locale.tr_key("lobby.single.barreled.shotgun.8cbf50"), "shotgun": Locale.tr_key("lobby.shotgun.cfc081"), "sniper": Locale.tr_key("lobby.sniper.bfa20a"),
	"head_1": Locale.tr_key("shop.level.1.helmet.92b1b0"), "head_2": Locale.tr_key("shop.level.2.helmet.f638e9"), "head_3": Locale.tr_key("shop.lv.3.helmet.88b5cd"),
	"body_1": Locale.tr_key("shop.level.1.armor.3fa149"), "body_2": Locale.tr_key("shop.tier.2.armor.4a8cdd"), "body_3": Locale.tr_key("shop.level.3.armor.20cd51"),
	"craft_pie": Locale.tr_key("shop.apple.pie.1093b9"), "craft_wine": Locale.tr_key("shop.fruit.wine.c9ee84"), "craft_baked": Locale.tr_key("shop.baked.apples.3021c9"),
}
# Ingredient counts mirror the current server recipes. Offer price, effect and
# amount always come from the received catalog.
const RECIPES := {
	"pie": {"grass": 2, "apple": 1},
	"wine": {"apple": 1},
	"bakedApple": {"wood": 1, "apple": 1},
}
var INGREDIENTS := {"apple": Locale.tr_key("shop.apple.b38d96"), "grass": Locale.tr_key("shop.grass.674477"), "wood": Locale.tr_key("shop.wood.0e0262")}
var ERRORS := {
	"not_in_shop": Locale.tr_key("shop.please.enter.the.store.first.c0b6b1"),
	"not_near_merchant": Locale.tr_key("shop.you.need.to.be.near.the.corresponding.coun.7e531f"),
	"not_enough_gold": Locale.tr_key("shop.not.enough.coins.9ffa87"),
	"not_enough_materials": Locale.tr_key("shop.insufficient.materials.to.compose.222880"),
	"need_weapon": Locale.tr_key("shop.you.need.to.obtain.the.corresponding.weapo.add84d"),
	"craft_full": Locale.tr_key("shop.the.item.has.reached.the.carrying.limit.528b74"),
	"unknown_item": Locale.tr_key("shop.this.item.is.no.longer.available.8088e4"),
	"unknown_weapon": Locale.tr_key("shop.this.weapon.is.no.longer.available.56feeb"),
	"unknown_armor": Locale.tr_key("shop.this.armor.is.no.longer.available.af6dc5"),
	"unknown_craft": Locale.tr_key("shop.this.recipe.is.no.longer.available.ef2645"),
	"knife_not_sold": Locale.tr_key("shop.this.weapon.is.not.currently.for.sale.009f17"),
	"buy_failed": Locale.tr_key("shop.this.item.is.currently.unavailable.for.tra.567d89"),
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
	_font.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Microsoft YaHei UI", "Noto Sans CJK JP"])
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
	_title = _label(header, Locale.tr_key("shop.4d.shop.7846e2"), 23, PAPER)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	var exit := _button(header, Locale.tr_key("shop.exit.p.0f3d2e"), false)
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
		_balance.text = Locale.tr_key("shop.gold.coins.82b937") % gold
		_ingredients.visible = _near == 3
		_ingredients.text = Locale.tr_key("shop.apple.grass.wood.6b89cd") % [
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
		_show_feedback(Locale.tr_key("shop.success.c0366e") if crafted else Locale.tr_key("shop.successfully.bought.9345f6"), _item_name(item_id), MINT)
	_sync_offer_actions()
	return true

func receipt_notice(item_id: String) -> String:
	var offer: Dictionary = _offer_catalog.get(item_id, {})
	return "%s %s" % [Locale.tr_key("shop.fused.bd0d99") if str(offer.get("effect", "")) == "craft" else Locale.tr_key("shop.bought.efdcf0"), _item_name(item_id)]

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
		_show_feedback(Locale.tr_key("shop.transaction.incomplete.13c1ce"), "%s · %s" % [item, str(ERRORS[code])], DANGER)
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
	var title := Locale.tr_key("shop.choose.commodity.f4d8d0")
	var body := Locale.tr_key("shop.esc.collapse.counter.a10998") % _interact_key
	var tone := MUTED
	if not _pending.is_empty():
		var own_view := _owns_current_scope()
		title = Locale.tr_key("shop.transaction.confirmation.in.progress.4d0b11") if own_view else Locale.tr_key("shop.the.previous.transaction.is.still.being.co.40b7ae")
		body = Locale.tr_key("shop.waiting.for.server.acknowledgment.389fea") % _item_name(_pending) if own_view else Locale.tr_key("shop.you.can.continue.the.transaction.after.rec.20c519")
		if _pending_slow:
			body = Locale.tr_key("shop.the.server.has.not.yet.been.confirmed.you.d37bb1")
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
		_label(_offers, Locale.tr_key("shop.there.are.currently.no.products.at.this.co.a508d8"), 16, MUTED)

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
	var mark := _label(row, Locale.tr_key("shop.medicine.674268"), 17, MINT) if effect == "heal" else null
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
	var price := _label(row, Locale.tr_key("shop.gold.71acb8") % int(offer.price), 16, GOLD)
	price.custom_minimum_size.x = 52
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var buy := _button(row, Locale.tr_key("shop.compose.0bb9bb") if effect == "craft" else Locale.tr_key("shop.buy.7cf40b"), true)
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
			action.text = Locale.tr_key("shop.submitting.4cc708")
		else:
			action.text = Locale.tr_key("shop.compose.0bb9bb") if str(offer.effect) == "craft" else Locale.tr_key("shop.buy.7cf40b")
	_render_feedback()

func _unavailable_reason(offer: Dictionary) -> String:
	if _market.is_empty():
		return Locale.tr_key("shop.waiting.for.counter.synchronization.1ae0cb")
	if int(_market.gold) < int(offer.price):
		return Locale.tr_key("shop.gold.tidak.cukup.768ce2")
	var effect := str(offer.effect)
	var item := str(offer.weapon)
	if effect == "ammo" and _market.primary != null and _market.secondary != null and item not in [_market.primary, _market.secondary]:
		return Locale.tr_key("shop.corresponding.weapon.required.7fb077")
	if effect == "craft":
		var recipe: Dictionary = RECIPES.get(item, {})
		for ingredient in recipe:
			if _market.get(ingredient) != null and int(_market[ingredient]) < int(recipe[ingredient]):
				return Locale.tr_key("shop.insufficient.material.8efcd4")
	return ""

func _offer_detail(offer: Dictionary) -> String:
	var item := str(offer.weapon)
	match str(offer.effect):
		"ammo":
			return Locale.tr_key("shop.add.rounds.of.ammunition.014a89") % int(offer.amount)
		"weapon":
			return Locale.tr_key("shop.equip.weapon.d8a43f")
		"armor":
			return Locale.tr_key("shop.head.armor.0a4120") if item.begins_with("head_") else Locale.tr_key("shop.body.armor.c12ec2")
		"heal":
			return Locale.tr_key("shop.restore.hp.563248") % int(offer.amount)
		"heal_food":
			return Locale.tr_key("shop.restore.hp.get.rations.7bfbfc") % int(offer.amount)
		"craft":
			var recipe: Dictionary = RECIPES.get(item, {})
			var costs := PackedStringArray()
			for ingredient in recipe:
				costs.append("%s×%d" % [INGREDIENTS[ingredient], recipe[ingredient]])
			return "  ".join(costs) if not costs.is_empty() else Locale.tr_key("shop.recipe.items.a53db8")
	return Locale.tr_key("shop.counter.items.ffbd8d")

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
		return Locale.tr_key("shop.ammunition.540d45") % ITEM_NAMES.get(id.trim_prefix("ammo_"), id)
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
