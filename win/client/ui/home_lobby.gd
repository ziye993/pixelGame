extends CanvasLayer
class_name HomeLobby

## PixDog lobby. Planets, prices, and ownership are not synced, so those slots
## keep the designed pending copy. Character and shop previews use cover images.

signal start_requested

const BACKGROUND := preload("res://ui/home/lobby_bg.png")
const ARENA_PREVIEW := preload("res://ui/home/hero.png")
const WEAPON_RING_OUTER := preload("res://ui/home/weapon_ring_outer.svg")
const WEAPON_RING_INNER := preload("res://ui/home/weapon_ring_inner.svg")

const STAGE_SIZE := Vector2(1920, 1080)
const YELLOW := Color(0xffe334ff)
const CYAN := Color(0x39e7f5ff)
const MAGENTA := Color(0xff3cb4ff)
const WHITE := Color(0xf2f7ffff)
const MUTED := Color(0xa1b4cdff)
const LINE := Color(0x284255ff)
const PAGE := Color(0x060c18ff)

const WEAPONS: Array = [
	["knife", "刀", "近战"],
	["pistol", "手枪", "枪械"],
	["rifle", "步枪", "枪械"],
	["smg", "冲锋枪", "枪械"],
	["sniper", "狙击枪", "枪械"],
	["slug_shotgun", "独头霰弹枪", "枪械"],
	["shotgun", "霰弹枪", "枪械"],
]
const BASIC_SKINS: Array = [
	["res://ui/home/covers/普通角色(蓝)封面.png", "蓝色"],
	["res://ui/home/covers/普通角色(红)封面.png", "红色"],
	["res://ui/home/covers/普通角色(黄)封面.png", "黄色"],
]
const SPECIAL_SKINS: Array = [
	["res://ui/home/covers/07封面.png", "07", "女性角色"],
	["res://ui/home/covers/03封面.png", "03", "男性角色"],
	["res://ui/home/covers/残次品封面.png", "残次品", "女性机器人角色"],
]
const NAV_NAMES: Array = ["首页", "武器", "角色", "商店"]

var _stage: Control
var _dim: ColorRect
var _pages := {}
var _nav: Array = []
var _footer_hint: Label
var _bold: Font
var _regular: Font
var _display: Font
var _page := "home"
var _servers_open := false
var _server_mask: ColorRect
var _server_panel: Control
var _server_kind := "official"
var _server_row: Control
var _server_name: Label
var _server_population: Label
var _server_latency: Label
var _server_state: Label
var _server_return: ActionButton
var _server_head: Label
var _server_lead: Label
var _server_body: Label
var _server_picked: Label
var _enter_button: ActionButton
var _identity_title: Label
var _identity_detail: Label
var _tab_official: Panel
var _tab_third: Panel
var _tab_official_label: Label
var _tab_third_label: Label
var _tab_official_mark: ColorRect
var _tab_third_mark: ColorRect
var _weapons_open := false
var _weapon_index := 0
var _weapon_list: Control
var _weapon_toggle: Label
var _weapon_name: Label
var _weapon_category: Label
var _weapon_chip_number: Label
var _weapon_chip_name: Label
var _weapon_status: Label
var _weapon_count: Label
var _weapon_chips: Array = []
var _weapon_preview: Control
var _weapon_preview_name: Label
var _skin_index := 1
var _skin_stage: Control
var _skin_number: Label
var _skin_title: Label
var _skin_note: Label
var _skin_cover: TextureRect
var _skin_chips: Array = []
var _special_index := 0
var _shop_stage: Control
var _shop_number: Label
var _shop_title: Label
var _shop_note: Label
var _shop_cover: TextureRect
var _shop_cards: Array = []
var _tweens := {}

func build() -> void:
	name = "HOME_LOBBY"
	layer = 20
	_bold = _font(700)
	_regular = _font(400)
	_display = _font(700)
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = PAGE
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = STAGE_SIZE
	add_child(_stage)
	var picture := TextureRect.new()
	picture.texture = BACKGROUND
	picture.position = Vector2.ZERO
	picture.size = STAGE_SIZE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(picture)
	_dim = ColorRect.new()
	_dim.color = Color(PAGE.r, PAGE.g, PAGE.b, 0.82)
	_dim.size = STAGE_SIZE
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.visible = false
	_stage.add_child(_dim)
	_pages.home = _page_home()
	_pages.planet = _page_planet()
	_pages.weapons = _page_weapons()
	_pages.character = _page_character()
	_pages.shop = _page_shop()
	_build_nav()
	_build_footer()
	_build_servers()
	_paint_weapon()
	_paint_skin_chips()
	_paint_skin_copy()
	_paint_shop_cards()
	_paint_shop_copy()
	_show_page("home")
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_fit)
		_fit.call_deferred()

func _input(event: InputEvent) -> void:
	if not visible or _menu_open():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := event as InputEventKey
	if key.keycode == KEY_ESCAPE and _servers_open:
		if _server_kind != "official":
			_choose_server_tab("official")
		else:
			_set_servers(false)
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_activate()
		get_viewport().set_input_as_handled()
	elif _page == "character" and key.keycode == KEY_LEFT:
		_set_skin(_skin_index - 1)
		get_viewport().set_input_as_handled()
	elif _page == "character" and key.keycode == KEY_RIGHT:
		_set_skin(_skin_index + 1)
		get_viewport().set_input_as_handled()

func _menu_open() -> bool:
	var parent := get_parent()
	if parent == null:
		return false
	var menu := parent.get_node_or_null("PAUSE_MENU")
	return menu != null and menu.visible

func _activate() -> void:
	if _page == "home":
		_show_page("planet")
	elif _page == "planet" and not _servers_open:
		_set_servers(true)
	elif _page == "planet" and _servers_open and _server_kind == "official":
		start_requested.emit()

func _show_page(page: String) -> void:
	_page = page
	if page != "planet":
		_set_servers(false)
	for key in _pages:
		(_pages[key] as CanvasItem).visible = str(key) == page
	_dim.visible = page != "home"
	_dim.color = Color(PAGE.r, PAGE.g, PAGE.b, 0.88 if page == "shop" else 0.82)
	if _footer_hint != null:
		_footer_hint.text = ""
	_refresh_nav()

func _fit() -> void:
	var view := get_viewport().get_visible_rect().size
	if view.x < 1.0 or view.y < 1.0 or _stage == null:
		return
	var fitted := minf(view.x / STAGE_SIZE.x, view.y / STAGE_SIZE.y)
	_stage.scale = Vector2(fitted, fitted)
	_stage.position = (view - STAGE_SIZE * fitted) / 2.0

func _page_root() -> Control:
	var page := Control.new()
	page.position = Vector2(0, 112)
	page.size = Vector2(1920, 896)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(page)
	return page

func _page_home() -> Control:
	var page := _page_root()
	_bar(page, Vector2(80, 191), Vector2(48, 4), CYAN)
	_label(page, "多人在线射击", Vector2(145, 174), Vector2(220, 32), 20, CYAN, _bold)
	_label(page, "PixDog", Vector2(72, 204), Vector2(760, 190), 124, WHITE, _display)
	_label(page, "下一场交锋，\n由你选择。", Vector2(80, 386), Vector2(520, 160), 52, WHITE, _bold)
	_bar(page, Vector2(84, 568), Vector2(82, 4), MAGENTA)
	_label(page, "选择星球，寻找属于你的服务器。", Vector2(80, 600), Vector2(520, 40), 24, MUTED, _regular)
	var enter := _action(page, Vector2(80, 688), "选择星球")
	enter.pressed.connect(func() -> void: _show_page("planet"))
	_label(page, "星球选择  /  服务器选择  /  进入游戏", Vector2(84, 806), Vector2(460, 28), 16, MUTED, _regular)
	return page

func _page_planet() -> Control:
	var page := _page_root()
	var back := _flat(page, Vector2(64, 30), Vector2(176, 48))
	var back_label := _label(back, "←  返回首页", Vector2.ZERO, Vector2(176, 40), 20, MUTED, _regular)
	back.mouse_entered.connect(func() -> void: back_label.add_theme_color_override("font_color", WHITE))
	back.mouse_exited.connect(func() -> void: back_label.add_theme_color_override("font_color", MUTED))
	back.pressed.connect(func() -> void: _show_page("home"))
	_label(page, "选择星球", Vector2(64, 107), Vector2(360, 84), 56, WHITE, _bold)
	_label(page, "选定目的地，再选择服务器。", Vector2(68, 192), Vector2(420, 36), 22, MUTED, _regular)
	_label(page, "01", Vector2(66, 312), Vector2(220, 140), 92, CYAN, _bold)
	_bar(page, Vector2(70, 440), Vector2(52, 4), CYAN)
	_label(page, "霓虹涂鸦竞技场", Vector2(68, 479), Vector2(520, 56), 36, WHITE, _bold)
	_label(page, "夜幕下的体素街区战场。\n争夺水道、掩体与能量晶体。", Vector2(70, 551), Vector2(490, 72), 22, MUTED, _regular)
	var preview := _panel(page, Vector2(650, 96), Vector2(1206, 548), Color(12.0 / 255.0, 25.0 / 255.0, 41.0 / 255.0, 0.64), LINE, 1)
	preview.clip_contents = true
	var art := TextureRect.new()
	art.texture = ARENA_PREVIEW
	art.position = Vector2(0, 3)
	art.size = Vector2(1206, 439)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.modulate = Color(0.74, 0.87, 1.0, 0.86)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(art)
	var art_wash := ColorRect.new()
	art_wash.color = Color(0.015, 0.05, 0.11, 0.21)
	art_wash.position = Vector2(0, 3)
	art_wash.size = Vector2(1206, 439)
	art_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(art_wash)
	_bar(preview, Vector2.ZERO, Vector2(300, 3), CYAN)
	_label(preview, "01", Vector2(34, 38), Vector2(220, 140), 92, Color(0.80, 0.96, 1.0, 0.76), _display)
	_label(preview, "霓虹涂鸦竞技场", Vector2(34, 152), Vector2(460, 48), 30, WHITE, _bold)
	_label(preview, "城市夜战 · 体素竞技 · 颜料火力", Vector2(36, 204), Vector2(470, 34), 20, Color(0.83, 0.93, 1.0, 0.92), _regular)
	_bar(preview, Vector2(0, 442), Vector2(1206, 106), Color(7.0 / 255.0, 16.0 / 255.0, 28.0 / 255.0, 0.8))
	_label(preview, "当前选中", Vector2(28, 463), Vector2(160, 26), 16, CYAN, _bold)
	_label(preview, "霓虹涂鸦竞技场", Vector2(28, 493), Vector2(420, 40), 25, WHITE, _bold)
	_label(preview, "开放对局", Vector2(1034, 490), Vector2(150, 30), 18, CYAN, _regular)
	var view := _action(page, Vector2(68, 686), "查看服务器")
	view.pressed.connect(func() -> void: _set_servers(true))
	_planet_card(page, Vector2(650, 682), "01", "霓虹涂鸦竞技场", "已选中 · 可游玩", true)
	_planet_card(page, Vector2(1058, 682), "02", "新战场", "敬请期待", false)
	_planet_card(page, Vector2(1466, 682), "03", "新战场", "敬请期待", false)
	_label(page, "当前版本开放一张完整竞技场地图。", Vector2(654, 819), Vector2(520, 26), 16, MUTED, _regular)
	page.visible = false
	return page

func _planet_card(page: Control, at: Vector2, number: String, title: String, state: String, selected: bool) -> void:
	var bg := Color(11.0 / 255.0, 23.0 / 255.0, 38.0 / 255.0, 0.96 if selected else 0.65)
	var border := CYAN if selected else LINE
	var card := _panel(page, at, Vector2(390, 114), bg, border, 2 if selected else 1)
	card.set_meta("playable", selected)
	card.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_label(card, number, Vector2(22, 24), Vector2(70, 56), 36, CYAN if selected else MUTED, _bold)
	_label(card, title, Vector2(92, 24), Vector2(270, 36), 22, WHITE, _bold)
	_label(card, state, Vector2(94, 65), Vector2(180, 28), 16, CYAN if selected else MUTED, _regular)
	if selected:
		_bar(card, Vector2(0, 111), Vector2(390, 3), CYAN)

func _page_weapons() -> Control:
	var page := _page_root()
	_label(page, "武器库", Vector2(64, 50), Vector2(280, 84), 56, WHITE, _bold)
	_label(page, "预览武器，不改变开局装备", Vector2(68, 137), Vector2(420, 36), 22, MUTED, _regular)
	_bar(page, Vector2(70, 197), Vector2(58, 4), CYAN)
	var stage := Control.new()
	stage.position = Vector2(64, 232)
	stage.size = Vector2(1230, 470)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(stage)
	_glow(stage, Vector2.ZERO, stage.size, Color(21.0 / 255.0, 73.0 / 255.0, 90.0 / 255.0), 0.4)
	var display := _panel(stage, Vector2(84, 10), Vector2(1060, 300), Color(0.025, 0.09, 0.14, 0.82), Color("#2c5466"), 1)
	_label(display, "实战武器预览", Vector2(27, 22), Vector2(260, 32), 18, CYAN, _bold)
	_weapon_preview_name = _label(display, "", Vector2(27, 55), Vector2(300, 46), 30, WHITE, _bold)
	_label(display, "体素武器轮廓 · 进入战场后显示对应三维模型", Vector2(27, 252), Vector2(510, 26), 16, MUTED, _regular)
	_weapon_preview = Control.new()
	_weapon_preview.position = Vector2(334, 38)
	_weapon_preview.size = Vector2(680, 205)
	_weapon_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.add_child(_weapon_preview)
	_texture(stage, WEAPON_RING_OUTER, Vector2(130, 333), Vector2(970, 102))
	_texture(stage, WEAPON_RING_INNER, Vector2(173, 345), Vector2(884, 65))
	_bar(stage, Vector2(359, 388), Vector2(508, 3), Color(CYAN.r, CYAN.g, CYAN.b, 0.7))
	_label(stage, "模型层", Vector2(8, 15), Vector2(120, 26), 16, CYAN, _regular)
	_label(stage, "二维界面不覆盖武器主体", Vector2(8, 439), Vector2(280, 26), 16, MUTED, _regular)
	var info := Control.new()
	info.position = Vector2(1386, 245)
	info.size = Vector2(466, 430)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(info)
	_bar(info, Vector2.ZERO, Vector2(56, 4), CYAN)
	_label(info, "当前预览", Vector2(0, 33), Vector2(180, 30), 18, CYAN, _bold)
	_weapon_name = _label(info, "刀", Vector2(0, 83), Vector2(460, 60), 38, WHITE, _bold)
	_weapon_category = _label(info, "近战", Vector2(0, 160), Vector2(360, 36), 22, MUTED, _regular)
	_bar(info, Vector2(0, 225), Vector2(466, 1), LINE)
	_label(info, "名称、分类与描述使用现有游戏数据，\n不增加升级、强化或额外属性系统。", Vector2(0, 260), Vector2(450, 70), 19, MUTED, _regular)
	_weapon_list = _panel(page, Vector2(64, 552), Vector2(1792, 182), Color(10.0 / 255.0, 24.0 / 255.0, 40.0 / 255.0, 0.98), LINE, 1)
	_label(_weapon_list, "武器列表", Vector2(25, 18), Vector2(280, 40), 26, WHITE, _bold)
	_label(_weapon_list, "按现有配置选择。不增加武器、升级或强化。", Vector2(25, 124), Vector2(900, 32), 18, MUTED, _regular)
	var collapse := _flat(_weapon_list, Vector2(1632, 19), Vector2(130, 48))
	var collapse_bg := ColorRect.new()
	collapse_bg.color = Color.html("#183041")
	collapse_bg.size = Vector2(130, 48)
	collapse_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	collapse.add_child(collapse_bg)
	_label(collapse, "收起  ↑", Vector2(20, 8), Vector2(100, 32), 20, CYAN, _regular)
	collapse.pressed.connect(_toggle_weapons)
	for index in WEAPONS.size():
		_weapon_chips.append(_weapon_choice(index))
	_weapon_list.visible = false
	var bar := _panel(page, Vector2(64, 746), Vector2(1792, 106), Color(9.0 / 255.0, 20.0 / 255.0, 33.0 / 255.0, 0.96), LINE, 1)
	var toggle := _panel(bar, Vector2(15, 16), Vector2(188, 72), Color.html("#13313d"), CYAN, 1)
	var toggle_hit := _flat(toggle, Vector2.ZERO, toggle.size)
	_weapon_toggle = _label(toggle, "浏览武器 ↑", Vector2(19, 19), Vector2(156, 36), 22, CYAN, _bold)
	toggle_hit.pressed.connect(_toggle_weapons)
	var current := _panel(bar, Vector2(230, 11), Vector2(490, 80), Color.html("#13303d"), CYAN, 2)
	_weapon_chip_number = _label(current, "01", Vector2(18, 16), Vector2(70, 48), 30, CYAN, _bold)
	_weapon_chip_name = _label(current, "刀", Vector2(89, 12), Vector2(370, 34), 22, WHITE, _bold)
	_weapon_status = _label(current, "正在预览", Vector2(92, 44), Vector2(160, 26), 16, CYAN, _regular)
	_label(bar, "武器列表由现有游戏配置加载", Vector2(764, 36), Vector2(420, 32), 20, MUTED, _regular)
	_weapon_count = _label(bar, "7 件", Vector2(1566, 38), Vector2(180, 30), 18, MUTED, _regular)
	page.visible = false
	return page

func _weapon_choice(index: int) -> Dictionary:
	var chip := _panel(_weapon_list, Vector2(25 + index * 214, 72), Vector2(204, 46), Color(16.0 / 255.0, 27.0 / 255.0, 44.0 / 255.0, 0.96), LINE, 1)
	var number := _label(chip, "%02d" % (index + 1), Vector2(10, 6), Vector2(46, 34), 18, MUTED, _bold)
	var title := _label(chip, str(WEAPONS[index][1]), Vector2(56, 8), Vector2(140, 30), 16, WHITE, _bold)
	var hit := _flat(chip, Vector2.ZERO, chip.size)
	_bind_weapon(hit, index)
	return {"panel": chip, "number": number, "title": title}

func _bind_weapon(button: Button, index: int) -> void:
	button.pressed.connect(func() -> void: _select_weapon(index))

func _select_weapon(index: int) -> void:
	_weapon_index = index
	_paint_weapon()

func _paint_weapon() -> void:
	if _weapon_name == null:
		return
	var item: Array = WEAPONS[_weapon_index]
	var number := "%02d" % (_weapon_index + 1)
	_weapon_name.text = str(item[1])
	_weapon_category.text = str(item[2])
	_weapon_chip_number.text = number
	_weapon_chip_name.text = str(item[1])
	_weapon_count.text = "%d 件" % WEAPONS.size()
	_paint_weapon_preview(str(item[0]), str(item[1]))
	for index in _weapon_chips.size():
		var chip: Dictionary = _weapon_chips[index]
		var on := index == _weapon_index
		var panel: Panel = chip.panel
		var box: StyleBoxFlat = panel.get_meta("box")
		box.bg_color = Color.html("#13303d") if on else Color(16.0 / 255.0, 27.0 / 255.0, 44.0 / 255.0, 0.96)
		box.border_color = CYAN if on else LINE
		box.set_border_width_all(2 if on else 1)
		panel.add_theme_stylebox_override("panel", box)
		(chip.number as Label).add_theme_color_override("font_color", CYAN if on else MUTED)

func _paint_weapon_preview(weapon_id: String, display_name: String) -> void:
	if _weapon_preview == null:
		return
	for child in _weapon_preview.get_children():
		child.queue_free()
	if _weapon_preview_name != null:
		_weapon_preview_name.text = display_name
	var palettes := [
		[Color("#f7d565"), Color("#5b3d84"), Color("#20283c")],
		[Color("#ffcb55"), Color("#31ddf4"), Color("#2b2943")],
		[Color("#f243bc"), Color("#24dff0"), Color("#25283c")],
		[Color("#b541f4"), Color("#34e5e9"), Color("#25283c")],
		[Color("#f8b747"), Color("#ef4b94"), Color("#25283c")],
		[Color("#ff8c4f"), Color("#35dff3"), Color("#25283c")],
		[Color("#f6c846"), Color("#e83f9c"), Color("#25283c")],
	]
	var palette: Array = palettes[_weapon_index]
	var accent: Color = palette[0]
	var glow: Color = palette[1]
	var body: Color = palette[2]
	if weapon_id == "knife":
		_weapon_voxel(Vector2(196, 58), Vector2(258, 36), body)
		_weapon_voxel(Vector2(424, 39), Vector2(120, 74), accent)
		_weapon_voxel(Vector2(522, 52), Vector2(72, 48), glow)
		_weapon_voxel(Vector2(138, 101), Vector2(106, 44), glow)
		_weapon_voxel(Vector2(104, 119), Vector2(64, 36), accent)
		return
	var barrel := 300
	var stock := 120
	var height := 56
	if weapon_id in ["sniper", "slug_shotgun"]:
		barrel = 405
	elif weapon_id == "smg":
		barrel = 232
		stock = 72
	elif weapon_id == "shotgun":
		barrel = 350
		stock = 102
	elif weapon_id == "pistol":
		barrel = 150
		stock = 58
		height = 47
	var origin := Vector2(138, 62)
	_weapon_voxel(origin, Vector2(stock, height), body)
	_weapon_voxel(origin + Vector2(stock - 18, 7), Vector2(barrel, height - 14), body.lightened(0.18))
	_weapon_voxel(origin + Vector2(stock + 26, -11), Vector2(barrel - 34, 17), glow)
	_weapon_voxel(origin + Vector2(stock + barrel - 10, 18), Vector2(54, 25), accent)
	_weapon_voxel(origin + Vector2(stock * .54, height - 5), Vector2(58, 78), body)
	_weapon_voxel(origin + Vector2(stock * .54 + 8, height + 42), Vector2(43, 31), accent)
	_weapon_voxel(origin + Vector2(stock + 38, height - 1), Vector2(64, 41), accent)
	_weapon_voxel(origin + Vector2(stock + 52, height + 6), Vector2(35, 17), glow)
	if weapon_id in ["rifle", "sniper"]:
		_weapon_voxel(origin + Vector2(stock + 78, -43), Vector2(102, 32), body)
		_weapon_voxel(origin + Vector2(stock + 112, -52), Vector2(52, 13), glow)
	if weapon_id == "shotgun":
		_weapon_voxel(origin + Vector2(stock + 96, 52), Vector2(barrel - 96, 13), accent)

func _weapon_voxel(at: Vector2, size: Vector2, color: Color) -> void:
	var block := ColorRect.new()
	block.position = at
	block.size = size
	block.color = color
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_preview.add_child(block)
	var shine := ColorRect.new()
	shine.position = Vector2(3, 3)
	shine.size = Vector2(maxf(1.0, size.x - 6.0), minf(7.0, maxf(1.0, size.y - 6.0)))
	shine.color = Color(1.0, 1.0, 1.0, 0.16)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(shine)

func _toggle_weapons() -> void:
	_weapons_open = not _weapons_open
	_weapon_list.visible = _weapons_open
	_weapon_toggle.text = "收起武器 ↑" if _weapons_open else "切换武器 ↑"

func _page_character() -> Control:
	var page := _page_root()
	_label(page, "角色", Vector2(64, 50), Vector2(240, 84), 56, WHITE, _bold)
	_label(page, "基础人类外观", Vector2(68, 138), Vector2(280, 36), 22, MUTED, _regular)
	_bar(page, Vector2(70, 201), Vector2(58, 4), CYAN)
	_label(page, "三款外观\n一个当前选择", Vector2(68, 264), Vector2(320, 100), 32, WHITE, _bold)
	_label(page, "切换外观，不改变角色玩法。", Vector2(70, 379), Vector2(325, 64), 20, MUTED, _regular)
	_skin_stage = Control.new()
	_skin_stage.position = Vector2(520, 24)
	_skin_stage.size = Vector2(810, 707)
	_skin_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_skin_stage)
	_glow(_skin_stage, Vector2.ZERO, _skin_stage.size, Color(19.0 / 255.0, 81.0 / 255.0, 106.0 / 255.0), 0.32)
	_skin_number = _label(_skin_stage, "01", Vector2(143, 38), Vector2(560, 360), 280, Color.html("#153a4c"), _display)
	_skin_cover = _cover(_skin_stage, Vector2(40, 148), Vector2(730, 411))
	_arrow(page, Vector2(460, 351), "‹", -1)
	_arrow(page, Vector2(1320, 351), "›", 1)
	var info := Control.new()
	info.position = Vector2(1450, 299)
	info.size = Vector2(406, 300)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(info)
	_label(info, "当前外观", Vector2.ZERO, Vector2(200, 30), 18, CYAN, _bold)
	_skin_title = _label(info, str(BASIC_SKINS[0][1]), Vector2(0, 47), Vector2(400, 56), 38, WHITE, _bold)
	_skin_note = _label(info, "普通角色皮肤", Vector2(0, 115), Vector2(360, 30), 18, MUTED, _regular)
	_bar(info, Vector2(0, 177), Vector2(170, 48), Color(CYAN.r, CYAN.g, CYAN.b, 0.12))
	_label(info, "✓  已选中", Vector2(22, 185), Vector2(140, 34), 21, CYAN, _bold)
	_label(info, "普通人类角色外观", Vector2(0, 253), Vector2(280, 32), 20, MUTED, _regular)
	for index in BASIC_SKINS.size():
		_skin_chips.append(_skin_chip(page, index))
	_label(page, "使用左右箭头或下方标识切换外观", Vector2(724, 864), Vector2(420, 26), 16, MUTED, _regular)
	page.visible = false
	return page

func _arrow(page: Control, at: Vector2, glyph: String, delta: int) -> void:
	var button := _flat(page, at, Vector2(70, 88))
	var bg := ColorRect.new()
	bg.color = Color(16.0 / 255.0, 36.0 / 255.0, 50.0 / 255.0, 0.8)
	bg.size = Vector2(70, 88)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(bg)
	_label(button, glyph, Vector2(18, 8), Vector2(40, 64), 48, CYAN, _bold)
	button.pressed.connect(func() -> void: _set_skin(_skin_index + delta))

func _skin_chip(page: Control, index: int) -> Dictionary:
	var card := _panel(page, Vector2(612 + index * 218, 760), Vector2(200, 88), Color(16.0 / 255.0, 27.0 / 255.0, 44.0 / 255.0, 0.96), LINE, 1)
	var number := _label(card, "%02d" % (index + 1), Vector2(20, 16), Vector2(70, 52), 32, MUTED, _bold)
	var state := _label(card, "选择", Vector2(90, 26), Vector2(90, 36), 20, MUTED, _bold)
	var hit := _flat(card, Vector2.ZERO, card.size)
	_bind_skin(hit, index)
	return {"panel": card, "number": number, "state": state}

func _bind_skin(button: Button, index: int) -> void:
	button.pressed.connect(func() -> void: _set_skin(index))

static func identity_lines(name: String) -> PackedStringArray:
	var trimmed := name.strip_edges()
	if trimmed.is_empty():
		return PackedStringArray(["本地战场", "未提供玩家名"])
	return PackedStringArray([trimmed.substr(0, 24), "已确认"])

func show_identity(name: String) -> void:
	var lines := identity_lines(name)
	if _identity_title != null:
		_identity_title.text = lines[0]
	if _identity_detail != null:
		_identity_detail.text = lines[1]

func selected_skin() -> int:
	return _skin_index

func _set_skin(index: int) -> void:
	var next := posmod(index, BASIC_SKINS.size())
	if next == _skin_index:
		return
	_skin_index = next
	_paint_skin_chips()
	_fade("skin", [_skin_stage, _skin_title, _skin_note], _paint_skin_copy)

func _paint_skin_copy() -> void:
	var skin: Array = BASIC_SKINS[_skin_index]
	_skin_number.text = "%02d" % (_skin_index + 1)
	_skin_title.text = str(skin[1])
	_skin_note.text = "普通角色皮肤"
	_skin_cover.texture = load(str(skin[0]))

func _paint_skin_chips() -> void:
	for index in _skin_chips.size():
		var chip: Dictionary = _skin_chips[index]
		var on := index == _skin_index
		var panel: Panel = chip.panel
		var box: StyleBoxFlat = panel.get_meta("box")
		box.bg_color = Color(19.0 / 255.0, 51.0 / 255.0, 62.0 / 255.0, 0.96) if on else Color(16.0 / 255.0, 27.0 / 255.0, 44.0 / 255.0, 0.96)
		box.border_color = CYAN if on else LINE
		box.set_border_width_all(2 if on else 1)
		panel.add_theme_stylebox_override("panel", box)
		(chip.number as Label).add_theme_color_override("font_color", CYAN if on else MUTED)
		var state: Label = chip.state
		state.text = "已选中" if on else "选择"
		state.add_theme_color_override("font_color", WHITE if on else MUTED)

func _page_shop() -> Control:
	var page := _page_root()
	_label(page, "特殊皮肤", Vector2(64, 40), Vector2(320, 84), 56, WHITE, _bold)
	_label(page, "角色皮肤", Vector2(68, 143), Vector2(140, 34), 21, WHITE, _bold)
	_bar(page, Vector2(68, 186), Vector2(90, 3), CYAN)
	_label(page, "武器皮肤 · 预留", Vector2(230, 143), Vector2(240, 34), 20, MUTED, _regular)
	_label(page, "付费特殊外观 · 与三款基础皮肤独立", Vector2(68, 211), Vector2(460, 30), 18, MUTED, _regular)
	var activity := Control.new()
	activity.position = Vector2(64, 306)
	activity.size = Vector2(448, 370)
	activity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(activity)
	_bar(activity, Vector2.ZERO, Vector2(4, 370), MAGENTA)
	_label(activity, "计划时段 09:00–10:00", Vector2(24, 0), Vector2(420, 36), 24, YELLOW, _bold)
	_label(activity, "当前阶段未知", Vector2(24, 36), Vector2(280, 24), 16, MUTED, _regular)
	_label(activity, "星球防御战争", Vector2(24, 62), Vector2(400, 44), 30, WHITE, _bold)
	_label(activity, "持有并使用符合条件的特殊皮肤，\n可参与每日守护者身份抽取。", Vector2(24, 113), Vector2(420, 70), 20, WHITE, _regular)
	_label(activity, "活动开始时，系统从符合条件的玩家中\n抽取最多三人作为守护者。", Vector2(24, 200), Vector2(420, 64), 18, MUTED, _regular)
	_label(activity, "守护者操控怪兽进攻人类阵营与采集飞船；\n击毁飞船，则守护者阵营获胜。", Vector2(24, 288), Vector2(424, 64), 18, MUTED, _regular)
	_shop_stage = Control.new()
	_shop_stage.position = Vector2(556, 115)
	_shop_stage.size = Vector2(770, 585)
	_shop_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_shop_stage)
	_glow(_shop_stage, Vector2.ZERO, _shop_stage.size, CYAN, 0.09)
	_shop_number = _label(_shop_stage, "01", Vector2(136, 0), Vector2(520, 340), 264, Color.html("#183244"), _display)
	_shop_cover = _cover(_shop_stage, Vector2(35, 78), Vector2(700, 394))
	var price := Control.new()
	price.position = Vector2(1392, 239)
	price.size = Vector2(464, 490)
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(price)
	_shop_title = _label(price, str(SPECIAL_SKINS[0][1]), Vector2.ZERO, Vector2(450, 56), 38, WHITE, _bold)
	_shop_note = _label(price, str(SPECIAL_SKINS[0][2]), Vector2(2, 67), Vector2(420, 30), 18, MUTED, _regular)
	_label(price, "价格待定", Vector2(0, 124), Vector2(320, 56), 38, WHITE, _bold)
	_label(price, "占位内容，不代表最终定价", Vector2(2, 185), Vector2(360, 30), 18, MUTED, _regular)
	_label(price, "购买未开放", Vector2(2, 238), Vector2(280, 32), 20, CYAN, _regular)
	var buy := _action(price, Vector2(0, 287), "购买皮肤")
	buy.set_enabled(false)
	_label(price, "购买不等于直接成为守护者，\n也不保证被抽中。", Vector2(2, 405), Vector2(462, 70), 21, YELLOW, _bold)
	for index in SPECIAL_SKINS.size():
		_shop_cards.append(_shop_card(page, index))
	page.visible = false
	return page

func _shop_card(page: Control, index: int) -> Dictionary:
	var card := _panel(page, Vector2(64 + index * 604, 764), Vector2(584, 110), Color(13.0 / 255.0, 23.0 / 255.0, 40.0 / 255.0, 0.94), LINE, 1)
	var number := _label(card, "%02d" % (index + 1), Vector2(20, 22), Vector2(80, 60), 37, MUTED, _bold)
	var skin: Array = SPECIAL_SKINS[index]
	_label(card, str(skin[1]), Vector2(98, 14), Vector2(280, 36), 23, WHITE, _bold)
	_label(card, "%s · 价格待定" % str(skin[2]), Vector2(99, 62), Vector2(340, 28), 17, MUTED, _regular)
	var state := _label(card, "预览", Vector2(468, 24), Vector2(90, 30), 18, MUTED, _bold)
	var hit := _flat(card, Vector2.ZERO, card.size)
	hit.pressed.connect(func() -> void: _set_special(index))
	return {"panel": card, "number": number, "state": state}

func _set_special(index: int) -> void:
	if index == _special_index:
		return
	_special_index = index
	_paint_shop_cards()
	_fade("shop", [_shop_stage, _shop_title, _shop_note], _paint_shop_copy)

func _paint_shop_copy() -> void:
	var skin: Array = SPECIAL_SKINS[_special_index]
	_shop_number.text = "%02d" % (_special_index + 1)
	_shop_title.text = str(skin[1])
	_shop_note.text = str(skin[2])
	_shop_cover.texture = load(str(skin[0]))

func _paint_shop_cards() -> void:
	for index in _shop_cards.size():
		var card: Dictionary = _shop_cards[index]
		var on := index == _special_index
		var panel: Panel = card.panel
		var box: StyleBoxFlat = panel.get_meta("box")
		box.bg_color = Color(18.0 / 255.0, 49.0 / 255.0, 61.0 / 255.0, 0.94) if on else Color(13.0 / 255.0, 23.0 / 255.0, 40.0 / 255.0, 0.94)
		box.border_color = CYAN if on else LINE
		box.set_border_width_all(2 if on else 1)
		panel.add_theme_stylebox_override("panel", box)
		(card.number as Label).add_theme_color_override("font_color", CYAN if on else MUTED)
		var state: Label = card.state
		state.text = "正在预览" if on else "预览"
		state.add_theme_color_override("font_color", CYAN if on else MUTED)

func _build_nav() -> void:
	var nav := Control.new()
	nav.position = Vector2.ZERO
	nav.size = Vector2(1920, 112)
	nav.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.add_child(nav)
	var bg := ColorRect.new()
	bg.color = Color(5.0 / 255.0, 10.0 / 255.0, 20.0 / 255.0, 0.91)
	bg.size = nav.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(bg)
	_bar(nav, Vector2(48, 110), Vector2(1824, 1), LINE)
	_bar(nav, Vector2(48, 33), Vector2(15, 15), CYAN)
	_bar(nav, Vector2(67, 51), Vector2(15, 15), MAGENTA)
	_bar(nav, Vector2(48, 51), Vector2(15, 15), YELLOW)
	_label(nav, "PixDog", Vector2(102, 20), Vector2(220, 60), 42, WHITE, _display)
	for index in NAV_NAMES.size():
		var item := Control.new()
		item.position = Vector2(624 + index * 142, 0)
		item.size = Vector2(132, 110)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nav.add_child(item)
		var wash := ColorRect.new()
		wash.color = Color(CYAN.r, CYAN.g, CYAN.b, 0.05)
		wash.size = item.size
		wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wash.visible = false
		item.add_child(wash)
		var mark := ColorRect.new()
		mark.color = CYAN
		mark.position = Vector2(16, 107)
		mark.size = Vector2(100, 3)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.visible = false
		item.add_child(mark)
		var label := _label(item, str(NAV_NAMES[index]), Vector2(36, 39), Vector2(80, 36), 24, MUTED, _regular)
		var hit := _flat(item, Vector2.ZERO, item.size)
		_bind_nav(hit, index)
		_nav.append({"wash": wash, "mark": mark, "label": label})
	_identity_title = _label(nav, "", Vector2(1585, 27), Vector2(220, 30), 20, WHITE, _bold)
	_identity_detail = _label(nav, "", Vector2(1585, 60), Vector2(220, 24), 16, MUTED, _regular)
	show_identity("")
	var badge := ColorRect.new()
	badge.color = Color(CYAN.r, CYAN.g, CYAN.b, 0.14)
	badge.position = Vector2(1817, 31)
	badge.size = Vector2(42, 42)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(badge)
	_label(badge, "—", Vector2(10, 4), Vector2(28, 34), 24, CYAN, _regular)

func _bind_nav(button: Button, index: int) -> void:
	button.pressed.connect(func() -> void: _show_page(["home", "weapons", "character", "shop"][index]))

func _refresh_nav() -> void:
	var selected := 0
	if _page == "weapons":
		selected = 1
	elif _page == "character":
		selected = 2
	elif _page == "shop":
		selected = 3
	for index in _nav.size():
		var item: Dictionary = _nav[index]
		var on := index == selected
		(item.wash as CanvasItem).visible = on
		(item.mark as CanvasItem).visible = on
		var label: Label = item.label
		label.add_theme_font_override("font", _bold if on else _regular)
		label.add_theme_color_override("font_color", WHITE if on else MUTED)

func _build_footer() -> void:
	var footer := Control.new()
	footer.position = Vector2(48, 1012)
	footer.size = Vector2(1824, 36)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(footer)
	_bar(footer, Vector2.ZERO, Vector2(1824, 1), LINE)
	_footer_hint = _label(footer, "选择星球，进入你的下一场交锋。", Vector2(0, 10), Vector2(520, 24), 16, MUTED, _regular)
	_label(footer, "PixDog", Vector2(1742, 7), Vector2(82, 28), 18, MUTED, _bold)

func _build_servers() -> void:
	_server_mask = ColorRect.new()
	_server_mask.color = Color(1.0 / 255.0, 5.0 / 255.0, 13.0 / 255.0, 0.66)
	_server_mask.size = STAGE_SIZE
	_server_mask.mouse_filter = Control.MOUSE_FILTER_STOP
	_server_mask.visible = false
	_server_mask.gui_input.connect(_mask_input)
	_stage.add_child(_server_mask)
	_server_panel = _panel(_stage, Vector2(320, 160), Vector2(1280, 760), Color(10.0 / 255.0, 20.0 / 255.0, 35.0 / 255.0, 0.98), LINE, 1)
	_server_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_server_panel.visible = false
	_bar(_server_panel, Vector2.ZERO, Vector2(180, 4), CYAN)
	_label(_server_panel, "选择服务器", Vector2(43, 29), Vector2(360, 52), 38, WHITE, _bold)
	_label(_server_panel, "星球名称待同步", Vector2(45, 90), Vector2(420, 32), 20, MUTED, _regular)
	var close := _flat(_server_panel, Vector2(1163, 27), Vector2(72, 56))
	var close_bg := ColorRect.new()
	close_bg.color = Color.html("#142235")
	close_bg.size = Vector2(72, 56)
	close_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close.add_child(close_bg)
	_label(close, "×", Vector2(22, 4), Vector2(36, 46), 34, WHITE, _regular)
	close.pressed.connect(func() -> void: _set_servers(false))
	_tab_official = _panel(_server_panel, Vector2(43, 144), Vector2(336, 64), Color.html("#163544"), Color(0, 0, 0, 0), 0)
	_tab_official_mark = _bar(_tab_official, Vector2(0, 61), Vector2(336, 3), CYAN)
	_tab_official_label = _label(_tab_official, "官方星球服务器", Vector2(28, 15), Vector2(280, 36), 22, WHITE, _bold)
	var official_hit := _flat(_tab_official, Vector2.ZERO, _tab_official.size)
	official_hit.pressed.connect(func() -> void: _choose_server_tab("official"))
	_tab_third = _panel(_server_panel, Vector2(395, 144), Vector2(336, 64), Color.html("#101e30"), Color(0, 0, 0, 0), 0)
	_tab_third_mark = _bar(_tab_third, Vector2(0, 61), Vector2(336, 3), CYAN)
	_tab_third_mark.visible = false
	_tab_third_label = _label(_tab_third, "第三方星球服务器", Vector2(28, 15), Vector2(290, 36), 22, MUTED, _bold)
	var third_hit := _flat(_tab_third, Vector2.ZERO, _tab_third.size)
	third_hit.pressed.connect(func() -> void: _choose_server_tab("third"))
	_server_head = _label(_server_panel, "由游戏官方提供 · 选择服务器后进入游戏", Vector2(45, 234), Vector2(760, 30), 18, MUTED, _regular)
	_server_row = _panel(_server_panel, Vector2(43, 295), Vector2(1192, 120), Color.html("#12313e"), CYAN, 2)
	_bar(_server_row, Vector2(20, 27), Vector2(5, 62), CYAN)
	_server_name = _label(_server_row, "", Vector2(50, 17), Vector2(430, 40), 26, WHITE, _bold)
	_label(_server_row, "官方星球服务器", Vector2(52, 66), Vector2(280, 30), 18, CYAN, _regular)
	_label(_server_row, "在线人数", Vector2(527, 18), Vector2(140, 26), 16, MUTED, _regular)
	_server_population = _label(_server_row, "未知", Vector2(527, 54), Vector2(160, 34), 22, WHITE, _bold)
	_label(_server_row, "网络延迟", Vector2(744, 18), Vector2(140, 26), 16, MUTED, _regular)
	_server_latency = _label(_server_row, "未知", Vector2(744, 54), Vector2(140, 34), 22, WHITE, _bold)
	_label(_server_row, "服务器状态", Vector2(959, 18), Vector2(160, 26), 16, MUTED, _regular)
	_server_state = _label(_server_row, "可进入", Vector2(959, 54), Vector2(180, 34), 21, CYAN, _regular)
	_server_lead = _label(_server_panel, "", Vector2(47, 455), Vector2(1040, 36), 24, CYAN, _bold)
	_server_body = _label(_server_panel, "", Vector2(47, 509), Vector2(1040, 70), 19, MUTED, _regular)
	_bar(_server_panel, Vector2(43, 618), Vector2(1192, 1), LINE)
	_server_picked = _label(_server_panel, "", Vector2(47, 653), Vector2(720, 32), 19, MUTED, _regular)
	_enter_button = _action(_server_panel, Vector2(805, 639), "进入服务器")
	_enter_button.pressed.connect(func() -> void: start_requested.emit())
	_server_return = _action(_server_panel, Vector2(47, 639), "返回官方服务器")
	_server_return.focus_mode = Control.FOCUS_ALL
	_server_return.pressed.connect(func() -> void: _choose_server_tab("official"))
	_paint_servers()

func _choose_server_tab(kind: String) -> void:
	_server_kind = kind
	_paint_servers()

func _paint_servers() -> void:
	var official := _server_kind == "official"
	var endpoint := _endpoint()
	_server_body.add_theme_color_override("font_color", MUTED)
	_style_tab(_tab_official, _tab_official_label, _tab_official_mark, official)
	_style_tab(_tab_third, _tab_third_label, _tab_third_mark, not official)
	_server_row.visible = official
	_server_name.text = str(endpoint.name)
	if official:
		_server_head.text = "由游戏官方提供 · 选择服务器后进入游戏"
		_server_lead.text = "已选中条目 · 可以进入"
		_server_body.text = "将连接 %s ，世界 %s。\n在线人数和延迟还没有服务端数据。" % [str(endpoint.name), str(endpoint.world)]
		_server_picked.text = "已选中：%s" % str(endpoint.name)
		_server_population.text = "未知"
		_server_latency.text = "未知"
		_server_state.text = "可进入"
		_server_return.visible = false
		_enter_button.set_enabled(true)
	else:
		_server_head.text = "第三方服务器尚未接入"
		_server_lead.text = "没有可进入的服务器"
		_server_body.text = "没有可连接的第三方服务器。\n未接入的列表不能进入游戏。"
		_server_picked.text = "未选中服务器"
		_server_return.visible = true
		_enter_button.set_enabled(false)
		_server_return.grab_focus()

func show_entry_error(message: String) -> void:
	if _servers_open:
		_server_body.text = message
		_server_body.add_theme_color_override("font_color", Color("#ffca69"))

func _style_tab(panel: Panel, label: Label, mark: ColorRect, on: bool) -> void:
	var box: StyleBoxFlat = panel.get_meta("box")
	box.bg_color = Color.html("#163544") if on else Color.html("#101e30")
	panel.add_theme_stylebox_override("panel", box)
	label.add_theme_color_override("font_color", WHITE if on else MUTED)
	mark.visible = on

func _mask_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_set_servers(false)

func _set_servers(open: bool) -> void:
	_servers_open = open
	if _server_mask == null:
		return
	_server_mask.visible = open
	_server_panel.visible = open
	if open:
		_paint_servers()

func _endpoint() -> Dictionary:
	var port := OS.get_environment("PIXELGAME_DEV_PORT")
	if port == "":
		port = "17660"
	var host := OS.get_environment("PIXELGAME_DEV_ADDR")
	if host == "":
		host = "127.0.0.1"
	var world := OS.get_environment("PIXELGAME_WORLD")
	if world == "":
		world = "map_20260731_121503"
	return {"host": host, "port": port, "world": world, "name": "%s:%s" % [host, port]}

func _fade(key: String, nodes: Array, apply: Callable) -> void:
	if _tweens.has(key) and _tweens[key] != null:
		(_tweens[key] as Tween).kill()
	for node in nodes:
		(node as CanvasItem).modulate.a = 1.0
	var tween := create_tween()
	_tweens[key] = tween
	tween.tween_method(_set_alpha.bind(nodes), 1.0, 0.0, 0.09)
	tween.tween_callback(apply)
	tween.tween_method(_set_alpha.bind(nodes), 0.0, 1.0, 0.09)

func _set_alpha(alpha: float, nodes: Array) -> void:
	for node in nodes:
		if is_instance_valid(node):
			(node as CanvasItem).modulate.a = alpha

func _font(weight: int) -> Font:
	var latin := SystemFont.new()
	latin.font_names = PackedStringArray(["Chakra Petch", "Bahnschrift", "Segoe UI"])
	latin.font_weight = weight
	var cjk := SystemFont.new()
	cjk.font_names = PackedStringArray(["Noto Sans SC", "Microsoft YaHei", "Microsoft YaHei UI"])
	cjk.font_weight = weight
	var chain: Array[Font] = [cjk]
	latin.fallbacks = chain
	return latin

func _label(parent: Control, text: String, at: Vector2, size: Vector2, px: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.size = size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _bar(parent: Control, at: Vector2, size: Vector2, color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.position = at
	rect.size = size
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

func _panel(parent: Control, at: Vector2, size: Vector2, bg: Color, border: Color, width: int) -> Panel:
	var panel := Panel.new()
	panel.position = at
	panel.size = size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_border_width_all(width)
	box.border_color = border
	panel.add_theme_stylebox_override("panel", box)
	panel.set_meta("box", box)
	parent.add_child(panel)
	return panel

func _flat(parent: Control, at: Vector2, size: Vector2) -> Button:
	var button := Button.new()
	button.position = at
	button.size = size
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.set_border_width_all(2)
	focus.border_color = Color("#63ead2")
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", focus)
	parent.add_child(button)
	return button

func _action(parent: Control, at: Vector2, words: String) -> ActionButton:
	var button := ActionButton.new()
	button.position = at
	button.setup(words, _bold)
	parent.add_child(button)
	return button

func _cover(parent: Control, at: Vector2, size: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.position = at
	rect.size = size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

func _texture(parent: Control, texture: Texture2D, at: Vector2, size: Vector2) -> void:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.position = at
	rect.size = size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)

func _glow(parent: Control, at: Vector2, size: Vector2, rgb: Color, alpha: float) -> void:
	var rect := ColorRect.new()
	rect.position = at
	rect.size = size
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nuniform vec4 glow : source_color;\nvoid fragment() {\n\tvec2 p = (UV - vec2(0.5)) * vec2(2.0, 1.15);\n\tfloat t = clamp(length(p), 0.0, 1.0);\n\tCOLOR = vec4(glow.rgb, glow.a * (1.0 - t));\n}\n"
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("glow", Color(rgb.r, rgb.g, rgb.b, alpha))
	rect.material = material
	parent.add_child(rect)

class ActionButton extends Button:
	var fill: Panel
	var accent: ColorRect
	var cut: ColorRect
	var caption: Label
	var arrow: Label
	var box: StyleBoxFlat
	var over := false
	var down := false
	var blend: Tween
	var from_color := Color.WHITE
	var to_color := Color.WHITE
	var from_y := 0.0
	var to_y := 0.0
	var from_h := 92.0
	var to_h := 92.0

	func setup(words: String, font: Font) -> void:
		custom_minimum_size = Vector2(430, 92)
		size = Vector2(430, 92)
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		clip_contents = false
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		fill = Panel.new()
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.size = Vector2(430, 92)
		box = StyleBoxFlat.new()
		box.bg_color = Color.html("#ffe334")
		box.shadow_color = Color(1.0, 227.0 / 255.0, 52.0 / 255.0, 0.3)
		box.shadow_size = 0
		fill.add_theme_stylebox_override("panel", box)
		add_child(fill)
		accent = ColorRect.new()
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		accent.size = Vector2(4, 92)
		accent.color = Color.html("#fff7b3")
		add_child(accent)
		cut = ColorRect.new()
		cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cut.position = Vector2(412, 0)
		cut.size = Vector2(18, 10)
		cut.color = Color.html("#09101f")
		add_child(cut)
		caption = Label.new()
		caption.text = words
		caption.position = Vector2(30, 23)
		caption.size = Vector2(310, 44)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		caption.add_theme_font_override("font", font)
		caption.add_theme_font_size_override("font_size", 30)
		caption.add_theme_color_override("font_color", Color.html("#111722"))
		add_child(caption)
		arrow = Label.new()
		arrow.text = "→"
		arrow.position = Vector2(362, 21)
		arrow.size = Vector2(48, 46)
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.add_theme_font_override("font", font)
		arrow.add_theme_font_size_override("font_size", 32)
		arrow.add_theme_color_override("font_color", Color.html("#111722"))
		add_child(arrow)
		mouse_entered.connect(_entered)
		mouse_exited.connect(_exited)
		button_down.connect(_pressed_down)
		button_up.connect(_pressed_up)
		_paint(0.0)

	func set_enabled(on: bool) -> void:
		disabled = not on
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on else Control.CURSOR_ARROW
		_paint(0.12 if is_inside_tree() else 0.0)

	func _entered() -> void:
		over = true
		if not disabled:
			_paint(0.12)

	func _exited() -> void:
		over = false
		down = false
		if not disabled:
			_paint(0.12)

	func _pressed_down() -> void:
		down = true
		if not disabled:
			_paint(0.08)

	func _pressed_up() -> void:
		down = false
		if not disabled:
			_paint(0.08)

	func _look() -> Dictionary:
		if disabled:
			return {"color": Color.html("#273346"), "y": 0.0, "h": 92.0, "accent": Color.html("#273346"), "shadow": 0, "text": Color.html("#8393a9"), "accent_on": false, "text_y": 23.0, "arrow_y": 21.0}
		if down:
			return {"color": Color.html("#d4b914"), "y": 4.0, "h": 88.0, "accent": Color.html("#fff7b3"), "shadow": 0, "text": Color.html("#111722"), "accent_on": true, "text_y": 27.0, "arrow_y": 25.0}
		if over:
			return {"color": Color.html("#fff18a"), "y": 0.0, "h": 92.0, "accent": Color.html("#39e7f5"), "shadow": 11, "text": Color.html("#111722"), "accent_on": true, "text_y": 23.0, "arrow_y": 21.0}
		return {"color": Color.html("#ffe334"), "y": 0.0, "h": 92.0, "accent": Color.html("#fff7b3"), "shadow": 0, "text": Color.html("#111722"), "accent_on": true, "text_y": 23.0, "arrow_y": 21.0}

	func _paint(duration: float) -> void:
		var look := _look()
		caption.add_theme_color_override("font_color", look.text)
		arrow.add_theme_color_override("font_color", look.text)
		caption.position.y = float(look.text_y)
		arrow.position.y = float(look.arrow_y)
		accent.visible = bool(look.accent_on)
		cut.visible = bool(look.accent_on)
		accent.color = look.accent
		box.shadow_size = int(look.shadow)
		fill.add_theme_stylebox_override("panel", box)
		if duration <= 0.0 or not is_inside_tree():
			box.bg_color = look.color
			fill.position.y = float(look.y)
			fill.size.y = float(look.h)
			fill.add_theme_stylebox_override("panel", box)
			return
		from_color = box.bg_color
		to_color = look.color
		from_y = fill.position.y
		to_y = float(look.y)
		from_h = fill.size.y
		to_h = float(look.h)
		if blend != null:
			blend.kill()
		blend = create_tween()
		blend.tween_method(_blend, 0.0, 1.0, duration)

	func _blend(t: float) -> void:
		box.bg_color = from_color.lerp(to_color, t)
		fill.position.y = lerpf(from_y, to_y, t)
		fill.size.y = lerpf(from_h, to_h, t)
		fill.add_theme_stylebox_override("panel", box)

class DashedFrame extends Control:
	var line := Color.html("#2c5466")

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var bounds := Rect2(Vector2.ZERO, size)
		_edge(bounds.position, Vector2(bounds.end.x, bounds.position.y))
		_edge(Vector2(bounds.end.x, bounds.position.y), bounds.end)
		_edge(bounds.end, Vector2(bounds.position.x, bounds.end.y))
		_edge(Vector2(bounds.position.x, bounds.end.y), bounds.position)

	func _edge(a: Vector2, b: Vector2) -> void:
		var length := a.distance_to(b)
		if length <= 0.0:
			return
		var dir := (b - a) / length
		var travel := 0.0
		var drawing := true
		while travel < length:
			var step := 8.0 if drawing else 6.0
			var next := minf(travel + step, length)
			if drawing:
				draw_line(a + dir * travel, a + dir * next, line, 1.0, true)
			travel = next
			drawing = not drawing

