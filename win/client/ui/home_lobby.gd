extends CanvasLayer
class_name HomeLobby

## PixDog lobby: "paint the world" neon-graffiti look with a left nav rail, a
## top player bar, chamfered neon panels and animated transitions between every
## screen. Planets, prices, and ownership are not synced, so those slots keep the
## designed pending copy. Character and shop previews use cover images.
## Presentation only: the lobby still just emits start_requested and reports
## selected_skin(); it never touches match logic.
##
## Home is a live scene (ui/lobby_world.gd) with its own soundscape
## (ui/lobby_ambience.gd), and the chrome keeps idling while the player waits:
## border lights run, splats breathe, art drifts, the ticker scrolls.

signal start_requested

const LobbyWorld = preload("res://ui/lobby_world.gd")
const LobbyAmbience = preload("res://ui/lobby_ambience.gd")
const HERO_SIZE := Vector2(1160, 864)

const BACKGROUND := preload("res://ui/home/lobby_bg.png")
const ARENA_PREVIEW := preload("res://ui/home/hero.png")
const WEAPON_RING_OUTER := preload("res://ui/home/weapon_ring_outer.svg")
const WEAPON_RING_INNER := preload("res://ui/home/weapon_ring_inner.svg")
const CHARACTER_CARD_ART := preload("res://ui/home/covers/character_blue_cover.png")
const SHOP_CARD_ART := preload("res://ui/home/covers/cover_07.png")

const STAGE_SIZE := Vector2(1920, 1080)
const CONTENT_AT := Vector2(264, 120)
const CONTENT_SIZE := Vector2(1616, 864)
const CYAN := Color("#00e5ff")
const PURPLE := Color("#9b5bff")
const YELLOW := Color("#ffd600")
const RED := Color("#ff4d4d")
const MAGENTA := Color("#ff3cb4")
const WHITE := Color("#f2f7ff")
const MUTED := Color("#93a4c3")
const LINE := Color("#26385c")
const INK := Color("#1a1f2b")
const PAGE := Color("#060a16")
const PANEL := Color(0.043, 0.067, 0.13, 0.9)
const PANEL_SOFT := Color(0.06, 0.09, 0.17, 0.78)
const PAGE_ORDER := ["home", "planet", "weapons", "character", "shop"]
const NAV_PAGES := ["home", "weapons", "character", "shop"]
const NAV_ICONS := ["home", "weapon", "character", "shop"]

const ART_SHADER := """shader_type canvas_item;
uniform vec2 rect_size = vec2(100.0, 100.0);
uniform float cut = 0.0;
uniform float fade_left = 0.0;
uniform vec4 shade : source_color = vec4(0.0);
uniform float shade_to = 0.0;
uniform float shade_bottom = 0.0;
uniform float zoom = 1.0;
uniform vec2 pan = vec2(0.0);
varying vec2 local;
void vertex() { local = VERTEX; }
void fragment() {
	vec2 q = rect_size - local;
	if (local.x + local.y < cut || q.x + q.y < cut) { discard; }
	vec4 c = texture(TEXTURE, (UV - 0.5) / zoom + 0.5 + pan) * COLOR;
	float u = local.x / rect_size.x;
	float v = local.y / rect_size.y;
	if (fade_left > 0.0) { c.a *= smoothstep(0.0, fade_left, u); }
	float s = 0.0;
	if (shade_to > 0.0) { s = max(s, 1.0 - smoothstep(0.0, shade_to, u)); }
	if (shade_bottom > 0.0) { s = max(s, smoothstep(1.0 - shade_bottom, 1.0, v)); }
	c.rgb = mix(c.rgb, shade.rgb, shade.a * s);
	COLOR = c;
}
"""

var WEAPONS: Array = [
	["pistol", Locale.tr_key("lobby.pistol.174371"), Locale.tr_key("lobby.firearm.7c786d")],
	["rifle", Locale.tr_key("lobby.rifle.cd4fa5"), Locale.tr_key("lobby.firearm.7c786d")],
	["smg", Locale.tr_key("lobby.smg.cab3f6"), Locale.tr_key("lobby.firearm.7c786d")],
	["sniper", Locale.tr_key("lobby.sniper.bfa20a"), Locale.tr_key("lobby.firearm.7c786d")],
	["slug_shotgun", Locale.tr_key("lobby.single.barreled.shotgun.8cbf50"), Locale.tr_key("lobby.firearm.7c786d")],
	["shotgun", Locale.tr_key("lobby.shotgun.cfc081"), Locale.tr_key("lobby.firearm.7c786d")],
]
var BASIC_SKINS: Array = [
	["res://ui/home/covers/character_blue_cover.png", Locale.tr_key("lobby.blue.43f255")],
	["res://ui/home/covers/character_red_cover.png", Locale.tr_key("lobby.red.4e68d4")],
	["res://ui/home/covers/character_yellow_cover.png", Locale.tr_key("lobby.yellow.c33860")],
]
var SPECIAL_SKINS: Array = [
	["res://ui/home/covers/cover_07.png", "07", Locale.tr_key("lobby.female.character.2b811e")],
	["res://ui/home/covers/cover_03.png", "03", Locale.tr_key("lobby.male.character.1c0239")],
	["res://ui/home/covers/defective_cover.png", Locale.tr_key("lobby.defective.product.s.89ebb4"), Locale.tr_key("lobby.female.robot.character.100a53")],
]
var NAV_NAMES: Array = [Locale.tr_key("lobby.home.ff93ad"), Locale.tr_key("lobby.weapon.6f0f16"), Locale.tr_key("lobby.character.6b2669"), Locale.tr_key("lobby.woo44commerce.83eff4")]
const WEAPON_PALETTES := [
	[Color("#ffcb55"), Color("#31ddf4"), Color("#2b2943")],
	[Color("#f243bc"), Color("#24dff0"), Color("#25283c")],
	[Color("#b541f4"), Color("#34e5e9"), Color("#25283c")],
	[Color("#f8b747"), Color("#ef4b94"), Color("#25283c")],
	[Color("#ff8c4f"), Color("#35dff3"), Color("#25283c")],
	[Color("#f6c846"), Color("#e83f9c"), Color("#25283c")],
]

var _stage: Control
var _dim: ColorRect
var _backdrop_art: TextureRect
var _streak: Control
var _top: Control
var _side: Control
var _footer: Control
var _nav_indicator: Control
var _pages := {}
var _nav: Array = []
var _footer_hint: Label
var _bold: Font
var _regular: Font
var _display: Font
var _art_shader: Shader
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
var _identity_initial: Label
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
var _weapon_stage: Control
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
var _starting := false
var _curtain_layer: CanvasLayer
var _curtain: Curtain
var _world: LobbyWorld
var _ambience: LobbyAmbience
var _clock := 0.0
var _breathers: Array = []
var _drifters: Array = []
var _squares: Array = []
var _tagline: Node2D
var _ticker: Control
var _ticker_span := 0.0
var _nav_shine: Control
var _footer_shine: Control
var _home_gun: Control
var _avatar: AvatarBadge

func build() -> void:
	name = "HOME_LOBBY"
	layer = 20
	_bold = _font(700)
	_regular = _font(400)
	_display = _font(700, true)
	_art_shader = Shader.new()
	_art_shader.code = ART_SHADER
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = PAGE
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = STAGE_SIZE
	add_child(_stage)
	_build_backdrop()
	_build_world()
	_pages.home = _page_home()
	_pages.planet = _page_planet()
	_pages.weapons = _page_weapons()
	_pages.character = _page_character()
	_pages.shop = _page_shop()
	_build_top()
	_build_nav()
	_build_footer()
	_build_servers()
	_paint_weapon()
	_paint_skin_chips()
	_paint_skin_copy()
	_paint_shop_cards()
	_paint_shop_copy()
	for key in _pages:
		(_pages[key] as CanvasItem).visible = false
	_show_page("home")
	_play_intro()
	visibility_changed.connect(_on_visibility_changed)
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_fit)
		_fit.call_deferred()

func _input(event: InputEvent) -> void:
	if not visible or _menu_open():
		return
	if event is InputEventMouseMotion and _world != null and _page == "home":
		var view := get_viewport().get_visible_rect().size
		if view.x > 0.0 and view.y > 0.0:
			_world.set_pointer((event as InputEventMouseMotion).position / view * 2.0 - Vector2.ONE)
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
		_request_start()

# ---------------------------------------------------------------- transitions

func _show_page(page: String) -> void:
	var previous := _page
	_page = page
	if page != "planet":
		_set_servers(false)
	var direction := 1.0 if PAGE_ORDER.find(page) >= PAGE_ORDER.find(previous) else -1.0
	for key in _pages:
		var node: Control = _pages[key]
		if str(key) == page:
			_enter_page(str(key), node, direction)
		elif str(key) == previous and node.visible:
			_leave_page(str(key), node, direction)
		else:
			_kill_tween("page_" + str(key))
			node.visible = false
			node.position = CONTENT_AT
			node.modulate.a = 1.0
	var dim_alpha := 0.0 if page == "home" else (0.78 if page == "shop" else 0.7)
	_tween_to("dim", _dim, "color:a", dim_alpha, 0.4)
	if _backdrop_art != null:
		_tween_to("backdrop", _backdrop_art, "scale", Vector2.ONE * (1.0 if page == "home" else 1.06), 0.9)
	if previous != page:
		_sweep_streak(direction)
	if _footer_hint != null:
		_footer_hint.text = "" if page != "planet" else Locale.tr_key("lobby.select.a.planet.to.enter.your.next.battle.3994d5")
	_refresh_nav()
	_sync_scene()

## The live scene runs (and is heard) only while Home is on screen; elsewhere in
## the lobby a quiet wind bed stays, and nothing plays once a match starts.
func _sync_scene() -> void:
	var shown := visible
	if _world != null:
		_world.set_active(shown and _page == "home")
	if _ambience != null:
		_ambience.set_mode(0 if not shown else (2 if _page == "home" else 1))

func _enter_page(key: String, node: Control, direction: float) -> void:
	_kill_tween("page_" + key)
	node.visible = true
	node.position = CONTENT_AT + Vector2(64.0 * direction, 0.0)
	node.modulate.a = 0.0
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "position", CONTENT_AT, 0.44)
	tween.tween_property(node, "modulate:a", 1.0, 0.3)
	var order := 0
	for child in node.get_children():
		if not (child is CanvasItem):
			continue
		var item := child as CanvasItem
		if not item.has_meta("rest"):
			item.set_meta("rest", item.get("position"))
		var rest: Vector2 = item.get_meta("rest")
		item.set("position", rest + Vector2(0.0, 24.0))
		item.modulate.a = 0.0
		var delay := minf(float(order), 12.0) * 0.028
		tween.tween_property(item, "position", rest, 0.42).set_delay(delay)
		tween.tween_property(item, "modulate:a", 1.0, 0.3).set_delay(delay)
		order += 1
	_tweens["page_" + key] = tween

func _leave_page(key: String, node: Control, direction: float) -> void:
	_kill_tween("page_" + key)
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(node, "position", CONTENT_AT + Vector2(-44.0 * direction, 0.0), 0.18)
	tween.tween_property(node, "modulate:a", 0.0, 0.16)
	tween.chain().tween_callback(_park_page.bind(node))
	_tweens["page_" + key] = tween

func _park_page(node: Control) -> void:
	node.visible = false
	node.position = CONTENT_AT
	node.modulate.a = 1.0

func _sweep_streak(direction: float) -> void:
	if _streak == null:
		return
	_kill_tween("streak")
	var from_x := -900.0 if direction > 0.0 else STAGE_SIZE.x + 200.0
	var to_x := STAGE_SIZE.x + 200.0 if direction > 0.0 else -900.0
	_streak.position.x = from_x
	_streak.modulate.a = 0.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_streak, "position:x", to_x, 0.7).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(_streak, "modulate:a", 0.75, 0.14)
	tween.tween_property(_streak, "modulate:a", 0.0, 0.42).set_delay(0.26)
	_tweens["streak"] = tween

func _play_intro() -> void:
	if _top == null:
		return
	_kill_tween("intro")
	_top.position.y = -100.0
	_side.position.x = -240.0
	_footer.position.y = STAGE_SIZE.y + 10.0
	_stage.modulate.a = 0.0
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_stage, "modulate:a", 1.0, 0.35)
	tween.tween_property(_top, "position:y", 0.0, 0.5).set_delay(0.05)
	tween.tween_property(_side, "position:x", 0.0, 0.55).set_delay(0.1)
	tween.tween_property(_footer, "position:y", 992.0, 0.5).set_delay(0.12)
	_tweens["intro"] = tween
	var current: Control = _pages.get(_page)
	if current != null:
		_enter_page(_page, current, 1.0)

func _on_visibility_changed() -> void:
	if visible:
		_starting = false
		_play_intro()
	elif _starting and _curtain != null:
		_reveal_game()
	_sync_scene()

## Covers the lobby with a paint wipe, then asks main to enter. If entry is
## refused (the lobby stays visible), the wipe draws back; otherwise the wipe
## keeps going on its own layer and uncovers the match.
func _request_start() -> void:
	if _starting:
		return
	_starting = true
	_ensure_curtain()
	_kill_tween("curtain")
	_curtain.leave = 0.0
	_curtain.cover = 0.0
	_curtain.visible = true
	var tween := create_tween()
	tween.tween_property(_curtain, "cover", 1.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(_finish_start)
	_tweens["curtain"] = tween

func _finish_start() -> void:
	start_requested.emit()
	if visible:
		_starting = false
		_kill_tween("curtain")
		var tween := create_tween()
		tween.tween_interval(0.08)
		tween.tween_property(_curtain, "cover", 0.0, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_callback(_hide_curtain)
		_tweens["curtain"] = tween

func _reveal_game() -> void:
	_kill_tween("curtain")
	var tween := create_tween()
	tween.tween_interval(0.12)
	tween.tween_property(_curtain, "leave", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(_hide_curtain)
	_tweens["curtain"] = tween

func _hide_curtain() -> void:
	if _curtain != null:
		_curtain.visible = false
		_curtain.cover = 0.0
		_curtain.leave = 0.0

func _ensure_curtain() -> void:
	if _curtain_layer != null and is_instance_valid(_curtain_layer):
		return
	_curtain_layer = CanvasLayer.new()
	_curtain_layer.name = "LOBBY_CURTAIN"
	_curtain_layer.layer = 40
	var host: Node = get_parent() if get_parent() != null else self
	host.add_child(_curtain_layer)
	_curtain = Curtain.new()
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.font = _display
	_curtain.caption = Locale.tr_key("lobby.ui.deploying")
	_curtain.visible = false
	_curtain_layer.add_child(_curtain)

func _exit_tree() -> void:
	if _curtain_layer != null and is_instance_valid(_curtain_layer):
		_curtain_layer.queue_free()

func _kill_tween(key: String) -> void:
	if _tweens.has(key) and _tweens[key] != null and (_tweens[key] as Tween).is_valid():
		(_tweens[key] as Tween).kill()
	_tweens.erase(key)

func _tween_to(key: String, node: Object, property: String, value: Variant, seconds: float) -> void:
	_kill_tween(key)
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, property, value, seconds)
	_tweens[key] = tween

func _fit() -> void:
	var view := get_viewport().get_visible_rect().size
	if view.x < 1.0 or view.y < 1.0 or _stage == null:
		return
	var fitted := minf(view.x / STAGE_SIZE.x, view.y / STAGE_SIZE.y)
	_stage.scale = Vector2(fitted, fitted)
	_stage.position = (view - STAGE_SIZE * fitted) / 2.0

# ------------------------------------------------------------------- chrome

func _build_backdrop() -> void:
	_backdrop_art = TextureRect.new()
	_backdrop_art.texture = BACKGROUND
	_backdrop_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop_art.size = STAGE_SIZE
	_backdrop_art.pivot_offset = STAGE_SIZE / 2.0
	_backdrop_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop_art.modulate = Color(0.42, 0.42, 0.58, 1.0)
	_backdrop_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_backdrop_art)
	_gradient(_stage, Vector2.ZERO, STAGE_SIZE, [Color(PAGE, 0.86), Color(PAGE, 0.55), Color(PAGE, 0.8)], true, [0.0, 0.55, 1.0])
	_radial(_stage, Vector2(-420, 420), Vector2(1200, 900), PURPLE, 0.28)
	_radial(_stage, Vector2(1180, -380), Vector2(1100, 800), CYAN, 0.16)
	_dim = ColorRect.new()
	_dim.color = Color(PAGE.r, PAGE.g, PAGE.b, 0.0)
	_dim.size = STAGE_SIZE
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_dim)
	var motes := Motes.new()
	motes.size = STAGE_SIZE
	motes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(motes)
	motes.setup(46, [CYAN, PURPLE, YELLOW, MAGENTA])
	_streak = Streak.new()
	_streak.size = Vector2(760, STAGE_SIZE.y)
	_streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streak.modulate.a = 0.0
	_stage.add_child(_streak)

func _build_world() -> void:
	_ambience = LobbyAmbience.new()
	add_child(_ambience)
	_ambience.build()
	_world = LobbyWorld.new()
	add_child(_world)
	_world.build(Vector2i(HERO_SIZE), _display)
	_world.shot_fired.connect(_ambience.shot)
	_world.drone_hit.connect(_ambience.hit)
	_world.drone_fired.connect(_ambience.breath)
	_world.bolt_landed.connect(_ambience.impact)
	_world.meteor_passed.connect(_ambience.meteor)
	_world.footstep.connect(_ambience.step)

# ---------------------------------------------------------------- idle life

## Continuous, low-key motion so the lobby never sits still: splats breathe,
## art drifts, the top squares pulse, the tagline flickers like neon, light
## runs along the nav highlight and footer, and the ticker scrolls.
func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	var t := _clock
	for item in _breathers:
		var node := item[0] as Control
		if is_instance_valid(node) and node.is_visible_in_tree():
			node.scale = Vector2.ONE * (1.0 + 0.035 * sin(t * 0.9 + float(item[1])))
	for item in _drifters:
		var material := item[0] as ShaderMaterial
		var phase := float(item[1])
		material.set_shader_parameter("zoom", 1.04 + 0.035 * sin(t * 0.13 + phase))
		material.set_shader_parameter("pan", Vector2(sin(t * 0.09 + phase), cos(t * 0.07 + phase * 1.3)) * 0.008)
	for index in _squares.size():
		(_squares[index] as CanvasItem).modulate.a = 0.45 + 0.55 * maxf(0.0, sin(t * 2.2 - index * 0.9))
	if _tagline != null:
		var cycle := fmod(t, 7.3)
		_tagline.modulate.a = 0.35 if cycle < 0.34 and fmod(cycle * 29.0, 1.0) < 0.5 else 0.95
	if _ticker != null and _ticker_span > 0.0:
		_ticker.position.x = -fmod(t * 42.0, _ticker_span)
	if _nav_shine != null:
		_nav_shine.position.x = fmod(t * 140.0, 900.0) - 80.0
	if _footer_shine != null:
		_footer_shine.position.x = fmod(t * 300.0, 2600.0) - 340.0
	if _home_gun != null:
		_home_gun.position.y = 64.0 + sin(t * 1.4) * 6.0
		_home_gun.rotation = sin(t * 0.9) * 0.025
	if _weapon_preview != null and _weapon_preview.is_visible_in_tree():
		_weapon_preview.position.y = 110.0 + sin(t * 1.2) * 8.0
	if _avatar != null:
		_avatar.spin = t * 0.6
		_avatar.queue_redraw()

func _build_top() -> void:
	_top = Control.new()
	_top.size = Vector2(1920, 100)
	_top.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.add_child(_top)
	_gradient(_top, Vector2.ZERO, Vector2(1920, 100), [Color(PAGE, 0.97), Color(PAGE, 0.9)], false)
	_bar(_top, Vector2(0, 99), Vector2(1920, 1), LINE)
	_bar(_top, Vector2(0, 98), Vector2(232, 2), YELLOW)
	_bar(_top, Vector2(232, 98), Vector2(260, 2), Color(CYAN, 0.8))
	_splat(_top, Vector2(14, 4), Vector2(210, 92), PURPLE, 0.8, 11)
	_splat(_top, Vector2(150, 30), Vector2(90, 60), CYAN, 0.6, 5)
	_title(_top, "PixDog", Vector2(40, 10), 58, YELLOW, PURPLE, Vector2(4, 4))
	var badge := AvatarBadge.new()
	_avatar = badge
	badge.position = Vector2(268, 20)
	badge.size = Vector2(60, 60)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(badge)
	_identity_initial = _label(badge, "P", Vector2(0, 8), Vector2(60, 40), 26, WHITE, _bold)
	_identity_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_identity_title = _label(_top, "", Vector2(344, 20), Vector2(320, 32), 22, WHITE, _bold)
	_identity_detail = _label(_top, "", Vector2(344, 56), Vector2(320, 24), 16, CYAN, _regular)
	show_identity("")
	_tag(_top, Vector2(680, 34), Locale.tr_key("lobby.ui.player"), CYAN, INK)
	_tagline = _title(_top, Locale.tr_key("lobby.ui.tagline"), Vector2(1478, 24), 34, CYAN, PURPLE, Vector2(3, 3))
	_tagline.modulate.a = 0.95
	_squares = [
		_bar(_top, Vector2(1840, 34), Vector2(14, 14), CYAN),
		_bar(_top, Vector2(1858, 34), Vector2(14, 14), MAGENTA),
		_bar(_top, Vector2(1858, 52), Vector2(14, 14), PURPLE),
		_bar(_top, Vector2(1840, 52), Vector2(14, 14), YELLOW),
	]

func _build_nav() -> void:
	_side = Control.new()
	_side.position = Vector2.ZERO
	_side.size = Vector2(232, 1080)
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_side)
	var rail := Control.new()
	rail.position = Vector2(0, 100)
	rail.size = Vector2(232, 892)
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	_side.add_child(rail)
	_gradient(rail, Vector2.ZERO, rail.size, [Color(PAGE, 0.94), Color(PAGE, 0.82)], true)
	_bar(rail, Vector2(231, 0), Vector2(1, 892), LINE)
	_bar(rail, Vector2(231, 40), Vector2(2, 120), Color(CYAN, 0.7))
	_nav_indicator = Control.new()
	_nav_indicator.position = Vector2(0, 48)
	_nav_indicator.size = Vector2(232, 64)
	_nav_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(_nav_indicator)
	_gradient(_nav_indicator, Vector2(0, 0), Vector2(232, 64), [Color(CYAN, 0.42), Color(CYAN, 0.1), Color(CYAN, 0.0)], true, [0.0, 0.6, 1.0])
	_bar(_nav_indicator, Vector2(0, 0), Vector2(5, 64), CYAN)
	_bar(_nav_indicator, Vector2(0, 63), Vector2(170, 1), Color(CYAN, 0.6))
	_nav_indicator.clip_contents = true
	_nav_shine = _gradient(_nav_indicator, Vector2(-80, 0), Vector2(70, 64), [Color(WHITE, 0.0), Color(WHITE, 0.16), Color(WHITE, 0.0)], true)
	for index in NAV_NAMES.size():
		var item := Control.new()
		item.position = Vector2(0, 48 + index * 76)
		item.size = Vector2(232, 64)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rail.add_child(item)
		var wash := ColorRect.new()
		wash.color = Color(WHITE, 0.04)
		wash.size = item.size
		wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wash.visible = false
		item.add_child(wash)
		var icon := NavIcon.new()
		icon.kind = NAV_ICONS[index]
		icon.position = Vector2(34, 18)
		icon.size = Vector2(28, 28)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(icon)
		var mark := ColorRect.new()
		mark.color = CYAN
		mark.position = Vector2(206, 28)
		mark.size = Vector2(8, 8)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.visible = false
		item.add_child(mark)
		var label := _label(item, str(NAV_NAMES[index]), Vector2(78, 15), Vector2(128, 34), 22, MUTED, _regular)
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var hit := _flat(item, Vector2.ZERO, item.size)
		_bind_nav(hit, index)
		hit.mouse_entered.connect(_nav_hover.bind(index, true))
		hit.mouse_exited.connect(_nav_hover.bind(index, false))
		_nav.append({"wash": wash, "mark": mark, "label": label, "icon": icon})
	_bar(rail, Vector2(30, 760), Vector2(172, 1), LINE)
	_splat(rail, Vector2(24, 774), Vector2(180, 90), PURPLE, 0.35, 23)
	_title(rail, "PixDog", Vector2(36, 790), 30, Color(WHITE, 0.85), PURPLE, Vector2(2, 2))
	var rail_tag := _label(rail, Locale.tr_key("lobby.multiplayer.online.shooter.aa4fa1"), Vector2(36, 836), Vector2(180, 22), 13, MUTED, _regular)
	rail_tag.clip_text = true
	rail_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rail_tag.size = Vector2(180, 22)

func _bind_nav(button: Button, index: int) -> void:
	button.pressed.connect(func() -> void: _show_page(NAV_PAGES[index]))

func _nav_hover(index: int, over: bool) -> void:
	var item: Dictionary = _nav[index]
	(item.wash as CanvasItem).visible = over
	_refresh_nav()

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
		var hovered := (item.wash as CanvasItem).visible
		(item.mark as CanvasItem).visible = on
		var label: Label = item.label
		label.add_theme_font_override("font", _bold if on else _regular)
		label.add_theme_color_override("font_color", WHITE if on or hovered else MUTED)
		var icon: NavIcon = item.icon
		icon.tint = CYAN if on else (WHITE if hovered else MUTED)
		icon.queue_redraw()
	if _nav_indicator != null:
		_tween_to("nav", _nav_indicator, "position:y", 48.0 + selected * 76.0, 0.32)

func _build_footer() -> void:
	_footer = Control.new()
	_footer.position = Vector2(0, 992)
	_footer.size = Vector2(1920, 88)
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_footer)
	_gradient(_footer, Vector2.ZERO, _footer.size, [Color(PAGE, 0.0), Color(PAGE, 0.95)], false, [0.0, 0.45])
	_bar(_footer, Vector2(264, 30), Vector2(1616, 1), LINE)
	_footer_hint = _label(_footer, "", Vector2(264, 44), Vector2(900, 26), 16, MUTED, _regular)
	_label(_footer, "PixDog", Vector2(1790, 42), Vector2(90, 28), 18, MUTED, _bold)
	_bar(_footer, Vector2(0, 84), Vector2(640, 4), CYAN)
	_bar(_footer, Vector2(640, 84), Vector2(640, 4), PURPLE)
	_bar(_footer, Vector2(1280, 84), Vector2(640, 4), YELLOW)
	_footer.clip_contents = true
	_footer_shine = _gradient(_footer, Vector2(-340, 83), Vector2(320, 5), [Color(WHITE, 0.0), Color(WHITE, 0.85), Color(WHITE, 0.0)], true)

# -------------------------------------------------------------------- pages

func _page_root() -> Control:
	var page := Control.new()
	page.position = CONTENT_AT
	page.size = CONTENT_SIZE
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(page)
	return page

func _page_home() -> Control:
	var page := _page_root()
	var hero := _cut_panel(page, Vector2(0, 0), HERO_SIZE, PANEL, Color(CYAN, 0.55), CYAN, 26.0)
	hero.glow = 0.5
	# The frame is a window onto the live planet scene (after the concept
	# sketch); the copy sits low on the left so the scene stays in view.
	var scene: Texture2D = _world.get_texture() if _world != null else BACKGROUND
	var art := _art(hero, scene, Vector2.ZERO, hero.size, 26.0, false)
	_shade(art, Color(PAGE, 0.9), 0.4, 0.34)
	_gradient(hero, Vector2(26, 0), Vector2(1108, 120), [Color(PAGE, 0.55), Color(PAGE, 0.0)], false)
	_bar(hero, Vector2(48, 50), Vector2(48, 4), CYAN)
	_label(hero, Locale.tr_key("lobby.multiplayer.online.shooter.aa4fa1"), Vector2(110, 34), Vector2(420, 32), 20, CYAN, _bold)
	_splat(hero, Vector2(10, 470), Vector2(520, 190), PURPLE, 0.2, 3)
	var headline := _label(hero, Locale.tr_key("lobby.the.next.showdown.is.up.to.you.0e5e93"), Vector2(56, 488), Vector2(560, 112), 42, WHITE, _bold, true)
	_shadowed(headline, Color(0, 0, 0, 0.75), Vector2(3, 3))
	_bar(hero, Vector2(58, 608), Vector2(82, 5), MAGENTA)
	_label(hero, Locale.tr_key("lobby.choose.a.planet.and.find.your.server.7cc957"), Vector2(56, 622), Vector2(600, 34), 21, Color(WHITE, 0.85), _regular)
	var enter := _action(hero, Vector2(56, 676), Locale.tr_key("lobby.select.planet.ed811c"), Vector2(410, 88))
	enter.pressed.connect(func() -> void: _show_page("planet"))
	_bar(hero, Vector2(26, 790), Vector2(1108, 1), Color(CYAN, 0.25))
	_tag(hero, Vector2(40, 806), Locale.tr_key("lobby.ui.system"), YELLOW, INK)
	var window := Control.new()
	window.position = Vector2(170, 806)
	window.size = Vector2(950, 36)
	window.clip_contents = true
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(window)
	_ticker = Control.new()
	_ticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(_ticker)
	var line := Locale.tr_key("lobby.planet.selection.server.selection.enter.ga.2c70c7") + "      ///      "
	_ticker_span = _regular.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	for copy in 3:
		_label(_ticker, line, Vector2(_ticker_span * copy, 4), Vector2(_ticker_span + 4.0, 28), 17, Color(WHITE, 0.75), _regular)
	var cards := [
		["weapons", Locale.tr_key("lobby.weapon.6f0f16"), Locale.tr_key("lobby.ui.card.weapons"), null, CYAN],
		["character", Locale.tr_key("lobby.character.6b2669"), Locale.tr_key("lobby.ui.card.characters"), CHARACTER_CARD_ART, PURPLE],
		["shop", Locale.tr_key("lobby.special.skin.d335de"), Locale.tr_key("lobby.ui.card.shop"), SHOP_CARD_ART, YELLOW],
	]
	for index in cards.size():
		_home_card(page, Vector2(1190, index * 296), Vector2(426, 272), cards[index])
	return page

func _home_card(page: Control, at: Vector2, size: Vector2, spec: Array) -> void:
	var accent: Color = spec[4]
	var card := _cut_panel(page, at, size, PANEL, Color(accent, 0.6), accent, 20.0)
	if spec[3] != null:
		var art := _art(card, spec[3], Vector2(110, 0), Vector2(size.x - 110, size.y), 20.0)
		art.material.set_shader_parameter("fade_left", 0.55)
	else:
		_radial(card, Vector2(120, 10), Vector2(320, 240), accent, 0.35)
		var gun := Control.new()
		gun.position = Vector2(96, 64)
		gun.scale = Vector2(0.44, 0.44)
		gun.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(gun)
		_build_weapon(gun, "rifle", 1)
		_home_gun = gun
	_gradient(card, Vector2(0, size.y - 120), Vector2(size.x, 120), [Color(PAGE, 0.0), Color(PAGE, 0.9)], false)
	_splat(card, Vector2(10, size.y - 130), Vector2(260, 110), accent, 0.3, 17 + int(at.y))
	_title(card, str(spec[1]), Vector2(28, size.y - 104), 40, WHITE, accent, Vector2(3, 3))
	_label(card, str(spec[2]), Vector2(30, size.y - 46), Vector2(240, 24), 16, accent, _bold)
	_label(card, "›", Vector2(size.x - 64, size.y - 76), Vector2(40, 60), 48, accent, _bold)
	var hit := _flat(card, Vector2.ZERO, size)
	hit.pressed.connect(func() -> void: _show_page(str(spec[0])))
	_hover_glow(hit, card, "card_%d" % int(at.y))

func _page_planet() -> Control:
	var page := _page_root()
	var back := _flat(page, Vector2(0, 0), Vector2(64, 64))
	var back_bg := _cut_panel(back, Vector2.ZERO, Vector2(64, 64), PANEL_SOFT, LINE, Color(0, 0, 0, 0), 12.0)
	back.tooltip_text = Locale.tr_key("lobby.text.19b753")
	var back_label := _label(back_bg, "←", Vector2(0, 10), Vector2(64, 40), 26, MUTED, _bold)
	back_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.mouse_entered.connect(func() -> void:
		back_label.add_theme_color_override("font_color", CYAN)
		back_bg.border = CYAN
		back_bg.queue_redraw())
	back.mouse_exited.connect(func() -> void:
		back_label.add_theme_color_override("font_color", MUTED)
		back_bg.border = LINE
		back_bg.queue_redraw())
	back.pressed.connect(func() -> void: _show_page("home"))
	_title(page, Locale.tr_key("lobby.select.planet.ed811c"), Vector2(92, -6), 56, WHITE, PURPLE, Vector2(4, 4))
	_label(page, Locale.tr_key("lobby.select.a.destination.then.choose.a.server.8e90ec"), Vector2(96, 70), Vector2(620, 32), 20, MUTED, _regular)
	var preview := _cut_panel(page, Vector2(0, 124), Vector2(1100, 520), PANEL, Color(CYAN, 0.6), CYAN, 24.0)
	preview.glow = 0.45
	var art := _art(preview, ARENA_PREVIEW, Vector2.ZERO, preview.size, 24.0)
	_shade(art, Color(PAGE, 0.86), 0.45, 0.28)
	_splat(preview, Vector2(10, 20), Vector2(420, 220), PURPLE, 0.45, 41)
	_title(preview, "01", Vector2(34, 18), 110, Color(CYAN, 0.9), PURPLE, Vector2(5, 5))
	_title(preview, Locale.tr_key("lobby.neon.graffiti.arena.621986"), Vector2(36, 158), 38, WHITE, PURPLE, Vector2(3, 3))
	_label(preview, Locale.tr_key("lobby.urban.night.battle.voxel.arena.paint.firep.9c7552"), Vector2(38, 220), Vector2(500, 30), 18, Color(0.83, 0.93, 1.0, 0.92), _regular)
	_bar(preview, Vector2(0, 430), Vector2(1100, 1), Color(CYAN, 0.3))
	_label(preview, Locale.tr_key("lobby.current.picking.e4636e"), Vector2(30, 444), Vector2(240, 24), 15, CYAN, _bold)
	_label(preview, Locale.tr_key("lobby.neon.graffiti.arena.621986"), Vector2(30, 468), Vector2(520, 36), 24, WHITE, _bold)
	_tag(preview, Vector2(900, 462), Locale.tr_key("lobby.open.game.a5c666"), CYAN, INK)
	var info := _cut_panel(page, Vector2(1130, 124), Vector2(486, 520), PANEL, LINE, PURPLE, 22.0)
	_title(info, "01", Vector2(30, 18), 92, CYAN, PURPLE, Vector2(4, 4))
	_bar(info, Vector2(34, 140), Vector2(56, 4), CYAN)
	_label(info, Locale.tr_key("lobby.neon.graffiti.arena.621986"), Vector2(32, 164), Vector2(430, 48), 32, WHITE, _bold)
	_para(info, Locale.tr_key("lobby.the.voxel.block.battlefield.under.the.cove.03f355"), Vector2(34, 222), Vector2(420, 120), 19, MUTED)
	var view := _action(info, Vector2(30, 398), Locale.tr_key("lobby.view.server.c91167"), Vector2(426, 88))
	view.pressed.connect(func() -> void: _set_servers(true))
	_planet_card(page, Vector2(0, 670), "01", Locale.tr_key("lobby.neon.graffiti.arena.621986"), Locale.tr_key("lobby.selected.playable.f01709"), true)
	_planet_card(page, Vector2(550, 670), "02", Locale.tr_key("lobby.new.battlefield.50af15"), Locale.tr_key("lobby.coming.soon.814cf8"), false)
	_planet_card(page, Vector2(1100, 670), "03", Locale.tr_key("lobby.new.battlefield.50af15"), Locale.tr_key("lobby.coming.soon.814cf8"), false)
	_label(page, Locale.tr_key("lobby.the.current.version.features.a.complete.ar.3173c7"), Vector2(4, 808), Vector2(800, 26), 16, MUTED, _regular)
	return page

func _planet_card(page: Control, at: Vector2, number: String, title: String, state: String, selected: bool) -> void:
	var card := _cut_panel(page, at, Vector2(516, 116), PANEL if selected else Color(PANEL_SOFT, 0.6), CYAN if selected else LINE, CYAN if selected else Color(0, 0, 0, 0), 18.0)
	card.border_width = 2.0 if selected else 1.0
	card.set_meta("playable", selected)
	card.mouse_default_cursor_shape = Control.CURSOR_ARROW
	if selected:
		var thumb := _art(card, ARENA_PREVIEW, Vector2(300, 0), Vector2(216, 116), 18.0)
		thumb.material.set_shader_parameter("fade_left", 0.7)
	else:
		_dashed(card, Vector2(330, 22), Vector2(160, 72))
		_label(card, "?", Vector2(390, 30), Vector2(40, 50), 40, Color(MUTED, 0.5), _bold)
	_title(card, number, Vector2(22, 18), 48, CYAN if selected else Color(MUTED, 0.7), PURPLE if selected else INK, Vector2(3, 3))
	_label(card, title, Vector2(100, 24), Vector2(260, 36), 22, WHITE if selected else Color(WHITE, 0.6), _bold)
	_label(card, state, Vector2(102, 64), Vector2(220, 28), 16, CYAN if selected else MUTED, _regular)
	if selected:
		var hit := _flat(card, Vector2.ZERO, card.size)
		hit.pressed.connect(func() -> void: _set_servers(true))
		_hover_glow(hit, card, "planet_card")

func _page_weapons() -> Control:
	var page := _page_root()
	_title(page, Locale.tr_key("lobby.weapon.aafbb5"), Vector2(0, -6), 56, WHITE, CYAN, Vector2(4, 4))
	_label(page, Locale.tr_key("lobby.preview.weapons.without.changing.starting.e24d78"), Vector2(4, 70), Vector2(700, 32), 20, MUTED, _regular)
	_weapon_stage = _cut_panel(page, Vector2(0, 124), Vector2(1110, 520), PANEL, Color(CYAN, 0.5), CYAN, 24.0)
	_weapon_stage.glow = 0.35
	var display := _weapon_stage
	_radial(display, Vector2(140, 20), Vector2(840, 460), PURPLE, 0.3)
	_splat(display, Vector2(220, 90), Vector2(660, 300), PURPLE, 0.32, 61)
	_splat(display, Vector2(640, 160), Vector2(300, 170), YELLOW, 0.22, 62)
	_label(display, Locale.tr_key("lobby.battle.weapon.preview.bcfdd9"), Vector2(30, 24), Vector2(400, 28), 17, CYAN, _bold)
	_weapon_preview_name = _label(display, "", Vector2(30, 52), Vector2(500, 46), 32, WHITE, _bold)
	_texture(display, WEAPON_RING_OUTER, Vector2(110, 350), Vector2(890, 96))
	_texture(display, WEAPON_RING_INNER, Vector2(150, 362), Vector2(810, 60))
	_bar(display, Vector2(320, 400), Vector2(470, 3), Color(CYAN, 0.7))
	_weapon_preview = Control.new()
	_weapon_preview.position = Vector2(150, 110)
	_weapon_preview.scale = Vector2(1.18, 1.18)
	_weapon_preview.size = Vector2(720, 220)
	_weapon_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.add_child(_weapon_preview)
	_label(display, Locale.tr_key("lobby.model.layer.51cc73"), Vector2(940, 26), Vector2(140, 24), 15, Color(CYAN, 0.8), _regular)
	_label(display, Locale.tr_key("lobby.voxel.weapon.outline.displays.the.correspo.adf4d1"), Vector2(30, 470), Vector2(900, 24), 15, MUTED, _regular)
	var info := _cut_panel(page, Vector2(1140, 124), Vector2(476, 520), PANEL, LINE, YELLOW, 22.0)
	_label(info, Locale.tr_key("lobby.currently.previewing.f86659"), Vector2(30, 28), Vector2(300, 26), 17, CYAN, _bold)
	_weapon_name = _label(info, Locale.tr_key("lobby.blade.c8f6dd"), Vector2(30, 62), Vector2(420, 56), 42, WHITE, _bold)
	_shadowed(_weapon_name, Color(PURPLE, 0.9), Vector2(3, 3))
	var pill := _cut_panel(info, Vector2(30, 134), Vector2(170, 40), YELLOW, YELLOW, Color(0, 0, 0, 0), 10.0)
	_weapon_category = _label(pill, Locale.tr_key("lobby.melee.404d12"), Vector2(0, 6), Vector2(170, 28), 18, INK, _bold)
	_weapon_category.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar(info, Vector2(30, 204), Vector2(416, 1), LINE)
	_para(info, Locale.tr_key("lobby.the.names.categories.and.descriptions.use.829d52"), Vector2(30, 226), Vector2(416, 150), 18, MUTED)
	_bar(info, Vector2(30, 416), Vector2(416, 1), LINE)
	_para(info, Locale.tr_key("lobby.the.2d.interface.does.not.cover.the.main.b.65fd7d"), Vector2(30, 436), Vector2(416, 60), 16, Color(MUTED, 0.8))
	var bar := _cut_panel(page, Vector2(0, 674), Vector2(1616, 112), PANEL, LINE, Color(0, 0, 0, 0), 18.0)
	var toggle := _cut_panel(bar, Vector2(16, 16), Vector2(250, 80), Color(CYAN, 0.12), CYAN, Color(0, 0, 0, 0), 14.0)
	var toggle_hit := _flat(toggle, Vector2.ZERO, toggle.size)
	_weapon_toggle = _label(toggle, Locale.tr_key("lobby.browse.weapons.5beffa"), Vector2(0, 22), Vector2(250, 36), 22, CYAN, _bold)
	_weapon_toggle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toggle_hit.pressed.connect(_toggle_weapons)
	_hover_glow(toggle_hit, toggle, "weapon_toggle")
	var current := _cut_panel(bar, Vector2(290, 12), Vector2(520, 88), Color(CYAN, 0.08), CYAN, CYAN, 14.0)
	current.border_width = 2.0
	_weapon_chip_number = _label(current, "01", Vector2(22, 18), Vector2(70, 48), 34, CYAN, _bold)
	_weapon_chip_name = _label(current, Locale.tr_key("lobby.blade.c8f6dd"), Vector2(98, 14), Vector2(400, 34), 22, WHITE, _bold)
	_weapon_status = _label(current, Locale.tr_key("lobby.previewing.73e46a"), Vector2(100, 48), Vector2(200, 26), 16, CYAN, _regular)
	_label(bar, Locale.tr_key("lobby.the.weapon.list.is.loaded.from.the.current.85b227"), Vector2(846, 40), Vector2(600, 30), 18, MUTED, _regular)
	_weapon_count = _label(bar, Locale.tr_key("lobby.7.items.a45dc1"), Vector2(1470, 40), Vector2(130, 30), 18, MUTED, _regular)
	_weapon_list = _cut_panel(page, Vector2(0, 424), Vector2(1616, 236), Color(0.03, 0.05, 0.1, 0.97), CYAN, CYAN, 20.0)
	_weapon_list.glow = 0.6
	_label(_weapon_list, Locale.tr_key("lobby.weapon.list.0edadb"), Vector2(28, 18), Vector2(400, 36), 26, WHITE, _bold)
	_label(_weapon_list, Locale.tr_key("lobby.select.according.to.the.current.configurat.77c133"), Vector2(28, 196), Vector2(1200, 28), 16, MUTED, _regular)
	var collapse := _flat(_weapon_list, Vector2(1440, 16), Vector2(150, 46))
	var collapse_bg := _cut_panel(collapse, Vector2.ZERO, Vector2(150, 46), Color(CYAN, 0.12), Color(CYAN, 0.6), Color(0, 0, 0, 0), 10.0)
	var collapse_label := _label(collapse_bg, Locale.tr_key("lobby.collapse.549864"), Vector2(0, 8), Vector2(150, 30), 19, CYAN, _bold)
	collapse_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	collapse.pressed.connect(_toggle_weapons)
	for index in WEAPONS.size():
		_weapon_chips.append(_weapon_choice(index))
	_weapon_list.visible = false
	return page

func _weapon_choice(index: int) -> Dictionary:
	var chip := _cut_panel(_weapon_list, Vector2(28 + index * 260, 70), Vector2(244, 112), PANEL_SOFT, LINE, Color(0, 0, 0, 0), 14.0)
	var gun := Control.new()
	gun.position = Vector2(52, 44)
	gun.scale = Vector2(0.24, 0.24)
	gun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(gun)
	_build_weapon(gun, str(WEAPONS[index][0]), index)
	var number := _label(chip, "%02d" % (index + 1), Vector2(14, 8), Vector2(46, 30), 18, MUTED, _bold)
	var title := _label(chip, str(WEAPONS[index][1]), Vector2(56, 8), Vector2(180, 28), 16, WHITE, _bold)
	var hit := _flat(chip, Vector2.ZERO, chip.size)
	_bind_weapon(hit, index)
	_hover_glow(hit, chip, "weapon_chip_%d" % index)
	return {"panel": chip, "number": number, "title": title}

func _bind_weapon(button: Button, index: int) -> void:
	button.pressed.connect(func() -> void: _select_weapon(index))

func _select_weapon(index: int) -> void:
	if index == _weapon_index:
		return
	_weapon_index = index
	_paint_weapon_chips()
	_fade("weapon", [_weapon_preview, _weapon_preview_name, _weapon_name, _weapon_category], _paint_weapon)

func _paint_weapon() -> void:
	if _weapon_name == null:
		return
	var item: Array = WEAPONS[_weapon_index]
	var number := "%02d" % (_weapon_index + 1)
	_weapon_name.text = str(item[1])
	_weapon_category.text = str(item[2])
	_weapon_chip_number.text = number
	_weapon_chip_name.text = str(item[1])
	_weapon_count.text = Locale.tr_key("lobby.items.fb0aa9") % WEAPONS.size()
	_paint_weapon_preview(str(item[0]), str(item[1]))
	_paint_weapon_chips()

func _paint_weapon_chips() -> void:
	for index in _weapon_chips.size():
		var chip: Dictionary = _weapon_chips[index]
		var on := index == _weapon_index
		var panel: CutPanel = chip.panel
		panel.fill = Color(CYAN, 0.14) if on else PANEL_SOFT
		panel.border = CYAN if on else LINE
		panel.accent = CYAN if on else Color(0, 0, 0, 0)
		panel.border_width = 2.0 if on else 1.0
		panel.queue_redraw()
		(chip.number as Label).add_theme_color_override("font_color", CYAN if on else MUTED)

func _paint_weapon_preview(weapon_id: String, display_name: String) -> void:
	if _weapon_preview == null:
		return
	for child in _weapon_preview.get_children():
		child.queue_free()
	if _weapon_preview_name != null:
		_weapon_preview_name.text = display_name
	_build_weapon(_weapon_preview, weapon_id, _weapon_index)

## Flat voxel silhouette of a weapon family, shared by the preview, chips and cards.
func _build_weapon(target: Control, weapon_id: String, palette_index: int) -> void:
	var palette: Array = WEAPON_PALETTES[posmod(palette_index, WEAPON_PALETTES.size())]
	var accent: Color = palette[0]
	var glow: Color = palette[1]
	var body: Color = palette[2]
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
	_weapon_voxel(target, origin, Vector2(stock, height), body)
	_weapon_voxel(target, origin + Vector2(stock - 18, 7), Vector2(barrel, height - 14), body.lightened(0.18))
	_weapon_voxel(target, origin + Vector2(stock + 26, -11), Vector2(barrel - 34, 17), glow)
	_weapon_voxel(target, origin + Vector2(stock + barrel - 10, 18), Vector2(54, 25), accent)
	_weapon_voxel(target, origin + Vector2(stock * .54, height - 5), Vector2(58, 78), body)
	_weapon_voxel(target, origin + Vector2(stock * .54 + 8, height + 42), Vector2(43, 31), accent)
	_weapon_voxel(target, origin + Vector2(stock + 38, height - 1), Vector2(64, 41), accent)
	_weapon_voxel(target, origin + Vector2(stock + 52, height + 6), Vector2(35, 17), glow)
	if weapon_id in ["rifle", "sniper"]:
		_weapon_voxel(target, origin + Vector2(stock + 78, -43), Vector2(102, 32), body)
		_weapon_voxel(target, origin + Vector2(stock + 112, -52), Vector2(52, 13), glow)
	if weapon_id == "shotgun":
		_weapon_voxel(target, origin + Vector2(stock + 96, 52), Vector2(barrel - 96, 13), accent)

func _weapon_voxel(target: Control, at: Vector2, size: Vector2, color: Color) -> void:
	var block := ColorRect.new()
	block.position = at
	block.size = size
	block.color = color
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.add_child(block)
	var shine := ColorRect.new()
	shine.position = Vector2(3, 3)
	shine.size = Vector2(maxf(1.0, size.x - 6.0), minf(7.0, maxf(1.0, size.y - 6.0)))
	shine.color = Color(1.0, 1.0, 1.0, 0.16)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(shine)
	var edge := ColorRect.new()
	edge.position = Vector2(0, size.y - minf(4.0, size.y * 0.25))
	edge.size = Vector2(size.x, minf(4.0, size.y * 0.25))
	edge.color = Color(0, 0, 0, 0.25)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(edge)

func _toggle_weapons() -> void:
	_weapons_open = not _weapons_open
	_weapon_toggle.text = Locale.tr_key("lobby.put.away.your.weapons.b318e1") if _weapons_open else Locale.tr_key("lobby.switch.weapon.6c15e1")
	_kill_tween("weapon_list")
	if not _weapon_list.has_meta("rest"):
		_weapon_list.set_meta("rest", _weapon_list.position)
	var rest: Vector2 = _weapon_list.get_meta("rest")
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC)
	if _weapons_open:
		_weapon_list.visible = true
		_weapon_list.position = rest + Vector2(0, 40)
		_weapon_list.modulate.a = 0.0
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(_weapon_list, "position", rest, 0.3)
		tween.tween_property(_weapon_list, "modulate:a", 1.0, 0.22)
	else:
		tween.set_ease(Tween.EASE_IN)
		tween.tween_property(_weapon_list, "position", rest + Vector2(0, 40), 0.18)
		tween.tween_property(_weapon_list, "modulate:a", 0.0, 0.16)
		tween.chain().tween_callback(func() -> void:
			_weapon_list.visible = false
			_weapon_list.position = rest)
	_tweens["weapon_list"] = tween

func _page_character() -> Control:
	var page := _page_root()
	_title(page, Locale.tr_key("lobby.character.6b2669"), Vector2(0, -6), 56, WHITE, PURPLE, Vector2(4, 4))
	_label(page, Locale.tr_key("lobby.basic.human.appearance.4d0ae8"), Vector2(4, 70), Vector2(400, 32), 20, MUTED, _regular)
	_bar(page, Vector2(6, 124), Vector2(58, 4), CYAN)
	_label(page, Locale.tr_key("lobby.three.styles.one.current.selection.7a94b5"), Vector2(4, 170), Vector2(320, 100), 30, WHITE, _bold)
	_para(page, Locale.tr_key("lobby.switch.appearance.without.changing.the.cha.f29b22"), Vector2(6, 284), Vector2(290, 90), 18, MUTED)
	_skin_stage = Control.new()
	_skin_stage.position = Vector2(400, 96)
	_skin_stage.size = Vector2(800, 600)
	_skin_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_skin_stage)
	_radial(_skin_stage, Vector2(-80, -40), Vector2(960, 680), PURPLE, 0.4)
	_splat(_skin_stage, Vector2(-40, 20), Vector2(520, 300), PURPLE, 0.55, 71)
	_splat(_skin_stage, Vector2(420, 300), Vector2(420, 260), CYAN, 0.4, 72)
	_skin_number = _label(_skin_stage, "01", Vector2(120, -40), Vector2(560, 360), 300, Color(PURPLE, 0.28), _display)
	var frame := _cut_panel(_skin_stage, Vector2(30, 110), Vector2(740, 420), PANEL, PURPLE, YELLOW, 26.0)
	frame.border_width = 2.0
	frame.glow = 0.7
	_skin_cover = _art(frame, null, Vector2(4, 4), Vector2(732, 412), 24.0)
	_arrow(page, Vector2(330, 360), "‹", -1)
	_arrow(page, Vector2(1206, 360), "›", 1)
	var info := _cut_panel(page, Vector2(1300, 190), Vector2(316, 420), PANEL, LINE, PURPLE, 20.0)
	_label(info, Locale.tr_key("lobby.current.appearance.64b3c6"), Vector2(26, 26), Vector2(260, 26), 17, CYAN, _bold)
	_skin_title = _label(info, str(BASIC_SKINS[0][1]), Vector2(26, 60), Vector2(270, 56), 42, WHITE, _bold)
	_shadowed(_skin_title, Color(PURPLE, 0.9), Vector2(3, 3))
	_skin_note = _label(info, Locale.tr_key("lobby.regular.character.skin.a25520"), Vector2(26, 128), Vector2(270, 28), 17, MUTED, _regular)
	var checked := _cut_panel(info, Vector2(26, 184), Vector2(170, 46), Color(CYAN, 0.14), CYAN, Color(0, 0, 0, 0), 10.0)
	var checked_label := _label(checked, Locale.tr_key("lobby.checked.e0238e"), Vector2(0, 8), Vector2(170, 30), 20, CYAN, _bold)
	checked_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_para(info, Locale.tr_key("lobby.appearance.of.ordinary.human.characters.638486"), Vector2(26, 260), Vector2(270, 80), 18, MUTED)
	for index in BASIC_SKINS.size():
		_skin_chips.append(_skin_chip(page, index))
	var tip := _label(page, Locale.tr_key("lobby.use.the.left.and.right.arrows.or.the.icons.2119d1"), Vector2(400, 830), Vector2(800, 26), 16, MUTED, _regular)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return page

func _arrow(page: Control, at: Vector2, glyph: String, delta: int) -> void:
	var button := _flat(page, at, Vector2(64, 96))
	var bg := _cut_panel(button, Vector2.ZERO, Vector2(64, 96), PANEL, Color(CYAN, 0.6), Color(0, 0, 0, 0), 14.0)
	var label := _label(bg, glyph, Vector2(0, 14), Vector2(64, 64), 52, CYAN, _bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.pressed.connect(func() -> void: _set_skin(_skin_index + delta))
	_hover_glow(button, bg, "arrow_%d" % delta)

func _skin_chip(page: Control, index: int) -> Dictionary:
	var card := _cut_panel(page, Vector2(400 + index * 280, 728), Vector2(240, 88), PANEL_SOFT, LINE, Color(0, 0, 0, 0), 16.0)
	var swatch: Color = [Color("#3aa0ff"), RED, YELLOW][index]
	_bar(card, Vector2(0, 84), Vector2(240, 4), Color(swatch, 0.8))
	var number := _label(card, "%02d" % (index + 1), Vector2(22, 18), Vector2(70, 52), 34, MUTED, _bold)
	var state := _label(card, Locale.tr_key("lobby.choose.70b208"), Vector2(98, 28), Vector2(130, 36), 20, MUTED, _bold)
	var hit := _flat(card, Vector2.ZERO, card.size)
	_bind_skin(hit, index)
	_hover_glow(hit, card, "skin_chip_%d" % index)
	return {"panel": card, "number": number, "state": state}

func _bind_skin(button: Button, index: int) -> void:
	button.pressed.connect(func() -> void: _set_skin(index))

static func identity_lines(name: String) -> PackedStringArray:
	var trimmed := name.strip_edges()
	if trimmed.is_empty():
		return PackedStringArray([Locale.tr_key("lobby.local.battlefield.37740d"), Locale.tr_key("lobby.player.name.not.provided.b0e704")])
	return PackedStringArray([trimmed.substr(0, 24), Locale.tr_key("lobby.confirmed.d9fea6")])

func show_identity(name: String) -> void:
	var lines := identity_lines(name)
	if _identity_title != null:
		_identity_title.text = lines[0]
	if _identity_detail != null:
		_identity_detail.text = lines[1]
	if _identity_initial != null:
		var trimmed := name.strip_edges()
		_identity_initial.text = trimmed.substr(0, 1).to_upper() if not trimmed.is_empty() else "P"

## The character the game starts with: Leader 03 (skin 4), whose animations
## are being refined, unless a soldier skin was picked here.
const DEFAULT_GAME_SKIN := 4
var _skin_chosen := false
func selected_skin() -> int:
	return _skin_index if _skin_chosen else DEFAULT_GAME_SKIN

func _set_skin(index: int) -> void:
	var next := posmod(index, BASIC_SKINS.size())
	_skin_chosen = true
	if next == _skin_index:
		return
	_skin_index = next
	_paint_skin_chips()
	_fade("skin", [_skin_stage, _skin_title, _skin_note], _paint_skin_copy)

func _paint_skin_copy() -> void:
	var skin: Array = BASIC_SKINS[_skin_index]
	_skin_number.text = "%02d" % (_skin_index + 1)
	_skin_title.text = str(skin[1])
	_skin_note.text = Locale.tr_key("lobby.regular.character.skin.a25520")
	_skin_cover.texture = load(str(skin[0]))

func _paint_skin_chips() -> void:
	for index in _skin_chips.size():
		var chip: Dictionary = _skin_chips[index]
		var on := index == _skin_index
		var panel: CutPanel = chip.panel
		panel.fill = Color(PURPLE, 0.22) if on else PANEL_SOFT
		panel.border = PURPLE if on else LINE
		panel.accent = YELLOW if on else Color(0, 0, 0, 0)
		panel.border_width = 2.0 if on else 1.0
		panel.queue_redraw()
		(chip.number as Label).add_theme_color_override("font_color", YELLOW if on else MUTED)
		var state: Label = chip.state
		state.text = Locale.tr_key("lobby.checked.0a3020") if on else Locale.tr_key("lobby.choose.70b208")
		state.add_theme_color_override("font_color", WHITE if on else MUTED)

func _page_shop() -> Control:
	var page := _page_root()
	_title(page, Locale.tr_key("lobby.special.skin.d335de"), Vector2(0, -6), 56, WHITE, YELLOW, Vector2(4, 4))
	var tab := _cut_panel(page, Vector2(0, 82), Vector2(200, 46), Color(CYAN, 0.16), CYAN, Color(0, 0, 0, 0), 10.0)
	var tab_label := _label(tab, Locale.tr_key("lobby.skin.karakter.1ec608"), Vector2(0, 8), Vector2(200, 30), 19, WHITE, _bold)
	tab_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var reserved := _cut_panel(page, Vector2(214, 82), Vector2(280, 46), Color(PANEL_SOFT, 0.5), LINE, Color(0, 0, 0, 0), 10.0)
	var reserved_label := _label(reserved, Locale.tr_key("lobby.weapon.skin.reserved.3a74c1"), Vector2(0, 9), Vector2(280, 30), 17, MUTED, _regular)
	reserved_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(page, Locale.tr_key("lobby.paid.special.appearance.independent.from.t.8e9867"), Vector2(4, 146), Vector2(700, 28), 17, MUTED, _regular)
	var activity := _cut_panel(page, Vector2(0, 196), Vector2(440, 620), PANEL, Color(MAGENTA, 0.55), MAGENTA, 20.0)
	_radial(activity, Vector2(-120, -100), Vector2(560, 420), MAGENTA, 0.22)
	_label(activity, Locale.tr_key("lobby.09.00.am.10.00.am.8c8a00"), Vector2(26, 24), Vector2(400, 34), 24, YELLOW, _bold)
	_label(activity, Locale.tr_key("lobby.current.stage.unknown.cb6449"), Vector2(26, 60), Vector2(380, 24), 16, MUTED, _regular)
	_label(activity, Locale.tr_key("lobby.planet.defense.war.2275f6"), Vector2(26, 92), Vector2(400, 44), 30, WHITE, _bold)
	_bar(activity, Vector2(26, 144), Vector2(60, 4), MAGENTA)
	_para(activity, Locale.tr_key("lobby.own.and.use.eligible.special.skins.you.can.cb0a87"), Vector2(26, 166), Vector2(390, 110), 18, WHITE)
	_para(activity, Locale.tr_key("lobby.at.the.start.of.the.event.the.system.will.b9c7c7"), Vector2(26, 296), Vector2(390, 100), 17, MUTED)
	_para(activity, Locale.tr_key("lobby.the.guardians.control.the.monsters.to.atta.8be09f"), Vector2(26, 414), Vector2(390, 180), 17, MUTED)
	_shop_stage = Control.new()
	_shop_stage.position = Vector2(470, 160)
	_shop_stage.size = Vector2(680, 470)
	_shop_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_shop_stage)
	_radial(_shop_stage, Vector2(-60, -60), Vector2(800, 560), YELLOW, 0.14)
	_splat(_shop_stage, Vector2(380, -10), Vector2(320, 200), YELLOW, 0.45, 81)
	_splat(_shop_stage, Vector2(-30, 290), Vector2(360, 200), PURPLE, 0.5, 82)
	_shop_number = _label(_shop_stage, "01", Vector2(110, -50), Vector2(520, 340), 280, Color(YELLOW, 0.14), _display)
	var frame := _cut_panel(_shop_stage, Vector2(10, 60), Vector2(660, 372), PANEL, YELLOW, PURPLE, 24.0)
	frame.border_width = 2.0
	frame.glow = 0.6
	_shop_cover = _art(frame, null, Vector2(4, 4), Vector2(652, 364), 22.0)
	var price := _cut_panel(page, Vector2(1180, 196), Vector2(436, 466), PANEL, LINE, YELLOW, 20.0)
	_shop_title = _label(price, str(SPECIAL_SKINS[0][1]), Vector2(26, 22), Vector2(390, 56), 40, WHITE, _bold)
	_shadowed(_shop_title, Color(PURPLE, 0.9), Vector2(3, 3))
	_shop_note = _label(price, str(SPECIAL_SKINS[0][2]), Vector2(28, 84), Vector2(390, 28), 17, MUTED, _regular)
	_bar(price, Vector2(26, 126), Vector2(384, 1), LINE)
	_label(price, Locale.tr_key("lobby.price.to.be.determined.e37656"), Vector2(26, 142), Vector2(390, 48), 32, YELLOW, _bold)
	_para(price, Locale.tr_key("lobby.placeholder.content.does.not.represent.the.aef128"), Vector2(28, 192), Vector2(390, 48), 15, MUTED)
	_label(price, Locale.tr_key("lobby.purchase.not.available.d804dd"), Vector2(28, 246), Vector2(390, 28), 18, CYAN, _regular)
	var buy := _action(price, Vector2(26, 284), Locale.tr_key("lobby.buy.skin.c1a79d"), Vector2(384, 80))
	buy.set_enabled(false)
	_para(price, Locale.tr_key("lobby.purchasing.does.not.mean.automatically.bec.1bf998"), Vector2(28, 378), Vector2(390, 64), 15, Color(YELLOW, 0.9))
	for index in SPECIAL_SKINS.size():
		_shop_cards.append(_shop_card(page, index))
	return page

func _shop_card(page: Control, index: int) -> Dictionary:
	var card := _cut_panel(page, Vector2(470 + index * 386, 674), Vector2(370, 142), PANEL_SOFT, LINE, Color(0, 0, 0, 0), 16.0)
	var skin: Array = SPECIAL_SKINS[index]
	_art(card, load(str(skin[0])), Vector2(12, 14), Vector2(150, 84), 10.0)
	var number := _label(card, "%02d" % (index + 1), Vector2(176, 10), Vector2(60, 40), 28, MUTED, _bold)
	_label(card, str(skin[1]), Vector2(176, 46), Vector2(186, 30), 20, WHITE, _bold)
	_label(card, Locale.tr_key("lobby.price.to.be.determined.fe271e") % str(skin[2]), Vector2(14, 108), Vector2(346, 24), 14, MUTED, _regular)
	var state := _label(card, Locale.tr_key("lobby.prev.de61aa"), Vector2(250, 16), Vector2(110, 28), 16, MUTED, _bold)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hit := _flat(card, Vector2.ZERO, card.size)
	hit.pressed.connect(func() -> void: _set_special(index))
	_hover_glow(hit, card, "shop_card_%d" % index)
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
		var panel: CutPanel = card.panel
		panel.fill = Color(YELLOW, 0.1) if on else PANEL_SOFT
		panel.border = YELLOW if on else LINE
		panel.accent = PURPLE if on else Color(0, 0, 0, 0)
		panel.border_width = 2.0 if on else 1.0
		panel.queue_redraw()
		(card.number as Label).add_theme_color_override("font_color", YELLOW if on else MUTED)
		var state: Label = card.state
		state.text = Locale.tr_key("lobby.previewing.73e46a") if on else Locale.tr_key("lobby.prev.de61aa")
		state.add_theme_color_override("font_color", YELLOW if on else MUTED)

# ------------------------------------------------------------------ servers

func _build_servers() -> void:
	_server_mask = ColorRect.new()
	_server_mask.color = Color(1.0 / 255.0, 4.0 / 255.0, 12.0 / 255.0, 0.74)
	_server_mask.size = STAGE_SIZE
	_server_mask.mouse_filter = Control.MOUSE_FILTER_STOP
	_server_mask.visible = false
	_server_mask.gui_input.connect(_mask_input)
	_stage.add_child(_server_mask)
	var panel := _cut_panel(_stage, Vector2(320, 160), Vector2(1280, 760), Color(0.035, 0.055, 0.11, 0.98), Color(CYAN, 0.7), CYAN, 30.0)
	panel.glow = 0.9
	panel.border_width = 2.0
	_server_panel = panel
	_server_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_server_panel.pivot_offset = _server_panel.size / 2.0
	_server_panel.visible = false
	_radial(_server_panel, Vector2(-200, -200), Vector2(900, 600), PURPLE, 0.25)
	_splat(_server_panel, Vector2(24, 12), Vector2(360, 84), PURPLE, 0.38, 91)
	_title(_server_panel, Locale.tr_key("lobby.select.server.fe756a"), Vector2(43, 22), 44, WHITE, PURPLE, Vector2(3, 3))
	_label(_server_panel, Locale.tr_key("lobby.planet.name.to.be.synced.ade708"), Vector2(45, 92), Vector2(420, 30), 18, MUTED, _regular)
	var close := _flat(_server_panel, Vector2(1166, 28), Vector2(64, 56))
	var close_bg := _cut_panel(close, Vector2.ZERO, Vector2(64, 56), PANEL_SOFT, LINE, Color(0, 0, 0, 0), 12.0)
	var close_label := _label(close_bg, "×", Vector2(0, 2), Vector2(64, 46), 36, WHITE, _regular)
	close_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.pressed.connect(func() -> void: _set_servers(false))
	_hover_glow(close, close_bg, "server_close")
	_tab_official = _cut_panel(_server_panel, Vector2(43, 144), Vector2(336, 64), Color(CYAN, 0.16), Color(0, 0, 0, 0), Color(0, 0, 0, 0), 14.0)
	_tab_official_mark = _bar(_tab_official, Vector2(14, 61), Vector2(322, 3), CYAN)
	_tab_official_label = _label(_tab_official, Locale.tr_key("lobby.official.planet.server.c8ff91"), Vector2(28, 15), Vector2(290, 36), 22, WHITE, _bold)
	var official_hit := _flat(_tab_official, Vector2.ZERO, _tab_official.size)
	official_hit.pressed.connect(func() -> void: _choose_server_tab("official"))
	_tab_third = _cut_panel(_server_panel, Vector2(395, 144), Vector2(336, 64), PANEL_SOFT, Color(0, 0, 0, 0), Color(0, 0, 0, 0), 14.0)
	_tab_third_mark = _bar(_tab_third, Vector2(14, 61), Vector2(322, 3), CYAN)
	_tab_third_mark.visible = false
	_tab_third_label = _label(_tab_third, Locale.tr_key("lobby.third.party.planet.server.d0bd1f"), Vector2(28, 15), Vector2(290, 36), 22, MUTED, _bold)
	var third_hit := _flat(_tab_third, Vector2.ZERO, _tab_third.size)
	third_hit.pressed.connect(func() -> void: _choose_server_tab("third"))
	_server_head = _label(_server_panel, Locale.tr_key("lobby.provided.by.the.game.s.official.team.enter.0a4fdb"), Vector2(45, 234), Vector2(1000, 30), 18, MUTED, _regular)
	var row := _cut_panel(_server_panel, Vector2(43, 290), Vector2(1194, 124), Color(CYAN, 0.1), CYAN, YELLOW, 18.0)
	row.border_width = 2.0
	_server_row = row
	_bar(_server_row, Vector2(22, 30), Vector2(5, 64), CYAN)
	_server_name = _label(_server_row, "", Vector2(50, 20), Vector2(430, 40), 28, WHITE, _bold)
	_label(_server_row, Locale.tr_key("lobby.official.planet.server.c8ff91"), Vector2(52, 68), Vector2(280, 30), 18, CYAN, _regular)
	_para(_server_row, Locale.tr_key("lobby.the.server.has.no.online.population.config.1f0244"), Vector2(500, 8), Vector2(220, 44), 14, MUTED)
	_server_population = _label(_server_row, Locale.tr_key("lobby.unknown.d9c32a"), Vector2(500, 56), Vector2(200, 34), 22, WHITE, _bold)
	_label(_server_row, Locale.tr_key("lobby.network.latency.c8041b"), Vector2(744, 20), Vector2(180, 26), 15, MUTED, _regular)
	_server_latency = _label(_server_row, Locale.tr_key("lobby.unknown.d9c32a"), Vector2(744, 56), Vector2(160, 34), 22, WHITE, _bold)
	_label(_server_row, Locale.tr_key("lobby.server.status.0a9622"), Vector2(959, 20), Vector2(200, 26), 15, MUTED, _regular)
	_server_state = _label(_server_row, Locale.tr_key("lobby.accessible.aab1ac"), Vector2(959, 56), Vector2(200, 34), 21, CYAN, _bold)
	_server_lead = _label(_server_panel, "", Vector2(47, 448), Vector2(1100, 36), 24, CYAN, _bold)
	_server_body = _label(_server_panel, "", Vector2(47, 498), Vector2(1100, 80), 19, MUTED, _regular)
	_bar(_server_panel, Vector2(43, 616), Vector2(1194, 1), LINE)
	_server_picked = _label(_server_panel, "", Vector2(47, 656), Vector2(700, 32), 19, MUTED, _regular)
	_enter_button = _action(_server_panel, Vector2(805, 636), Locale.tr_key("lobby.enter.server.e621d5"))
	_enter_button.pressed.connect(_request_start)
	_server_return = _action(_server_panel, Vector2(47, 636), Locale.tr_key("lobby.return.to.the.official.server.075a27"))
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
		_server_head.text = Locale.tr_key("lobby.provided.by.the.game.s.official.team.enter.0a4fdb")
		_server_lead.text = Locale.tr_key("lobby.selected.items.access.granted.979cd9")
		_server_body.text = Locale.tr_key("lobby.will.connect.world.there.is.no.server.data.f6c61f") % [str(endpoint.name), str(endpoint.world)]
		_server_picked.text = Locale.tr_key("lobby.selected.7af924") % str(endpoint.name)
		_server_population.text = Locale.tr_key("lobby.unknown.d9c32a")
		_server_latency.text = Locale.tr_key("lobby.unknown.d9c32a")
		_server_state.text = Locale.tr_key("lobby.accessible.aab1ac")
		_server_return.visible = false
		_enter_button.set_enabled(true)
	else:
		_server_head.text = Locale.tr_key("lobby.third.party.server.has.not.been.connected.69bfea")
		_server_lead.text = Locale.tr_key("lobby.no.accessible.servers.794099")
		_server_body.text = Locale.tr_key("lobby.there.are.no.third.party.servers.available.9920fb")
		_server_picked.text = Locale.tr_key("lobby.server.not.selected.78d2aa")
		_server_return.visible = true
		_enter_button.set_enabled(false)
		_server_return.grab_focus()

func show_entry_error(message: String) -> void:
	if _servers_open:
		_server_body.text = message
		_server_body.add_theme_color_override("font_color", Color("#ffca69"))

func _style_tab(panel: Panel, label: Label, mark: ColorRect, on: bool) -> void:
	var cut := panel as CutPanel
	cut.fill = Color(CYAN, 0.16) if on else PANEL_SOFT
	cut.queue_redraw()
	label.add_theme_color_override("font_color", WHITE if on else MUTED)
	mark.visible = on

func _mask_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_set_servers(false)

func _set_servers(open: bool) -> void:
	var was_open := _servers_open
	_servers_open = open
	if _server_mask == null:
		return
	if open:
		_paint_servers()
	if open == was_open and open == _server_panel.visible:
		return
	_kill_tween("servers")
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC)
	if open:
		_server_mask.visible = true
		_server_panel.visible = true
		_server_mask.modulate.a = 0.0
		_server_panel.modulate.a = 0.0
		_server_panel.scale = Vector2(0.94, 0.94)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(_server_mask, "modulate:a", 1.0, 0.22)
		tween.tween_property(_server_panel, "modulate:a", 1.0, 0.24)
		tween.tween_property(_server_panel, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK)
	else:
		tween.set_ease(Tween.EASE_IN)
		tween.tween_property(_server_mask, "modulate:a", 0.0, 0.18)
		tween.tween_property(_server_panel, "modulate:a", 0.0, 0.16)
		tween.tween_property(_server_panel, "scale", Vector2(0.96, 0.96), 0.16)
		tween.chain().tween_callback(_park_servers)
	_tweens["servers"] = tween

func _park_servers() -> void:
	if _servers_open:
		return
	_server_mask.visible = false
	_server_panel.visible = false
	_server_panel.scale = Vector2.ONE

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
	_kill_tween(key)
	for node in nodes:
		(node as CanvasItem).modulate.a = 1.0
	var tween := create_tween()
	_tweens[key] = tween
	tween.tween_method(_set_alpha.bind(nodes), 1.0, 0.0, 0.1)
	tween.tween_callback(apply)
	tween.tween_method(_set_alpha.bind(nodes), 0.0, 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _set_alpha(alpha: float, nodes: Array) -> void:
	for node in nodes:
		if is_instance_valid(node):
			(node as CanvasItem).modulate.a = alpha

# ------------------------------------------------------------------ helpers

func _font(weight: int, display := false) -> Font:
	var latin := SystemFont.new()
	latin.font_names = PackedStringArray(["Impact", "Bahnschrift", "Segoe UI"]) if display else PackedStringArray(["Chakra Petch", "Bahnschrift", "Segoe UI"])
	latin.font_weight = weight
	var cjk := SystemFont.new()
	cjk.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Noto Sans CJK JP", "Microsoft YaHei UI"])
	cjk.font_weight = weight
	var chain: Array[Font] = [cjk]
	latin.fallbacks = chain
	return latin

func _label(parent: Node, text: String, at: Vector2, size: Vector2, px: int, color: Color, font: Font, wrap := false) -> Label:
	var label := Label.new()
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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

func _para(parent: Control, text: String, at: Vector2, size: Vector2, px: int, color: Color) -> Label:
	var label := _label(parent, text, at, size, px, color, _regular, true)
	label.add_theme_constant_override("line_spacing", 4)
	return label

func _shadowed(label: Label, color: Color, offset: Vector2) -> void:
	label.add_theme_color_override("font_shadow_color", color)
	label.add_theme_constant_override("shadow_offset_x", int(offset.x))
	label.add_theme_constant_override("shadow_offset_y", int(offset.y))

## Graffiti-style heading: slanted, outlined, with a hard offset colour shadow.
func _title(parent: Control, text: String, at: Vector2, px: int, color: Color, shadow: Color, offset: Vector2, outline := 0) -> Node2D:
	var holder := Node2D.new()
	holder.position = at
	holder.skew = 0.2
	parent.add_child(holder)
	var label := _label(holder, text, Vector2.ZERO, Vector2.ZERO, px, color, _display)
	_shadowed(label, shadow, offset)
	if outline > 0:
		label.add_theme_color_override("font_outline_color", INK)
		label.add_theme_constant_override("outline_size", outline)
	return holder

func _tag(parent: Control, at: Vector2, text: String, bg: Color, ink: Color) -> CutPanel:
	var width := maxf(90.0, _bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 32.0)
	var tag := _cut_panel(parent, at, Vector2(width, 30), bg, bg, Color(0, 0, 0, 0), 8.0)
	var label := _label(tag, text, Vector2(0, 4), Vector2(width, 24), 15, ink, _bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return tag

func _bar(parent: Control, at: Vector2, size: Vector2, color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.position = at
	rect.size = size
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

func _cut_panel(parent: Control, at: Vector2, size: Vector2, fill: Color, border: Color, accent: Color, cut: float) -> CutPanel:
	var panel := CutPanel.new()
	panel.position = at
	panel.size = size
	panel.fill = fill
	panel.border = border
	panel.accent = accent
	panel.cut = cut
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.flow_offset = fmod(at.x * 0.0013 + at.y * 0.0021 + size.x * 0.0007, 1.0)
	parent.add_child(panel)
	return panel

func _hover_glow(hit: Button, panel: CutPanel, key: String) -> void:
	var rest := panel.glow
	hit.mouse_entered.connect(func() -> void: _tween_to("hover_" + key, panel, "glow", maxf(rest, 0.0) + 0.9, 0.18))
	hit.mouse_exited.connect(func() -> void: _tween_to("hover_" + key, panel, "glow", rest, 0.25))

## Chamfered art. With drift on, the picture slowly pans and zooms inside its
## frame (driven from _process) so still art never looks frozen.
func _art(parent: Control, texture: Texture2D, at: Vector2, size: Vector2, cut: float, drift := true) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.position = at
	rect.size = size
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = _art_shader
	material.set_shader_parameter("rect_size", size)
	material.set_shader_parameter("cut", cut)
	rect.material = material
	parent.add_child(rect)
	if drift:
		_drifters.append([material, float(_drifters.size()) * 1.7])
	return rect

func _shade(art: TextureRect, color: Color, left: float, bottom: float) -> void:
	var material := art.material as ShaderMaterial
	material.set_shader_parameter("shade", color)
	material.set_shader_parameter("shade_to", left)
	material.set_shader_parameter("shade_bottom", bottom)

func _texture(parent: Control, texture: Texture2D, at: Vector2, size: Vector2) -> void:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.position = at
	rect.size = size
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)

func _gradient(parent: Control, at: Vector2, size: Vector2, colors: Array, horizontal: bool, offsets: Array = []) -> TextureRect:
	var gradient := Gradient.new()
	var stops := PackedFloat32Array()
	if offsets.is_empty():
		for index in colors.size():
			stops.append(float(index) / float(maxi(1, colors.size() - 1)))
	else:
		for value in offsets:
			stops.append(float(value))
	gradient.offsets = stops
	gradient.colors = PackedColorArray(colors)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.position = at
	rect.size = size
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

func _radial(parent: Control, at: Vector2, size: Vector2, color: Color, alpha: float) -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([Color(color, alpha), Color(color, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.position = at
	rect.size = size
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)

func _splat(parent: Control, at: Vector2, size: Vector2, color: Color, alpha: float, seed_value: int) -> void:
	var splat := Splat.new()
	splat.position = at
	splat.size = size
	splat.tint = Color(color, alpha)
	splat.seed_value = seed_value
	splat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splat.pivot_offset = size * 0.5
	parent.add_child(splat)
	_breathers.append([splat, float(seed_value) * 0.83])

func _dashed(parent: Control, at: Vector2, size: Vector2) -> void:
	var frame := DashedFrame.new()
	frame.position = at
	frame.size = size
	parent.add_child(frame)

func _glow(parent: Control, at: Vector2, size: Vector2, rgb: Color, alpha: float) -> void:
	_radial(parent, at, size, rgb, alpha)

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

func _action(parent: Control, at: Vector2, words: String, size := Vector2(430, 92)) -> ActionButton:
	var button := ActionButton.new()
	button.position = at
	button.setup(words, _display, size)
	parent.add_child(button)
	return button

func _cover(parent: Control, at: Vector2, size: Vector2) -> TextureRect:
	return _art(parent, null, at, size, 0.0)

# ------------------------------------------------------------ inner classes

## Slanted paint-stroke call-to-action: yellow parallelogram with a hard
## shadow, a glow on hover, and a press-in on click.
class ActionButton extends Button:
	const SLANT := 22.0
	var caption: Label
	var fill_color := Color("#ffd600")
	var glow := 0.0
	var press := 0.0
	var over := false
	var down := false
	var blend: Tween

	func setup(words: String, font: Font, at_size := Vector2(430, 92)) -> void:
		custom_minimum_size = at_size
		size = at_size
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		clip_contents = false
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		caption = Label.new()
		caption.text = words
		caption.position = Vector2(SLANT + 18.0, 0)
		caption.size = Vector2(at_size.x - SLANT * 2.0 - 70.0, at_size.y)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.clip_text = true
		caption.add_theme_font_override("font", font)
		caption.add_theme_font_size_override("font_size", int(at_size.y * 0.36))
		caption.add_theme_color_override("font_color", Color("#141824"))
		add_child(caption)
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
			_paint(0.14)

	func _exited() -> void:
		over = false
		down = false
		if not disabled:
			_paint(0.18)

	func _pressed_down() -> void:
		down = true
		if not disabled:
			_paint(0.06)

	func _pressed_up() -> void:
		down = false
		if not disabled:
			_paint(0.1)

	func _look() -> Dictionary:
		if disabled:
			return {"color": Color("#2a3448"), "glow": 0.0, "press": 0.0, "text": Color("#7f8ea6")}
		if down:
			return {"color": Color("#e6bf00"), "glow": 0.4, "press": 1.0, "text": Color("#141824")}
		if over:
			return {"color": Color("#ffe84d"), "glow": 1.0, "press": 0.0, "text": Color("#141824")}
		return {"color": Color("#ffd600"), "glow": 0.0, "press": 0.0, "text": Color("#141824")}

	func _paint(duration: float) -> void:
		var look := _look()
		caption.add_theme_color_override("font_color", look.text)
		if blend != null:
			blend.kill()
		if duration <= 0.0 or not is_inside_tree():
			fill_color = look.color
			glow = look.glow
			press = look.press
			queue_redraw()
			return
		blend = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		blend.tween_method(_set_fill, fill_color, look.color, duration)
		blend.tween_method(_set_glow, glow, float(look.glow), duration)
		blend.tween_method(_set_press, press, float(look.press), duration)

	func _set_fill(value: Color) -> void:
		fill_color = value
		queue_redraw()

	func _set_glow(value: float) -> void:
		glow = value
		queue_redraw()

	func _set_press(value: float) -> void:
		press = value
		caption.position.y = press * 4.0
		queue_redraw()

	func _shape(offset: Vector2, grow: float) -> PackedVector2Array:
		var w := size.x
		var h := size.y
		return PackedVector2Array([
			offset + Vector2(SLANT - grow, -grow),
			offset + Vector2(w + grow, -grow),
			offset + Vector2(w - SLANT + grow, h + grow),
			offset + Vector2(-grow, h + grow),
		])

	## Idle life while enabled: a soft breathing halo, a light sweep across the
	## face every few seconds, and the chevrons nudging toward the action.
	var idle := 0.0

	func _process(delta: float) -> void:
		if disabled or not is_visible_in_tree():
			return
		idle += delta
		queue_redraw()

	func _draw() -> void:
		var lift := Vector2(0, press * 4.0)
		var halo := glow if disabled else maxf(glow, 0.22 + 0.16 * sin(idle * 2.3))
		if halo > 0.01:
			for i in 4:
				draw_colored_polygon(_shape(lift, 3.0 + i * 4.0), Color(1.0, 0.84, 0.0, 0.09 * halo))
		if not disabled:
			draw_colored_polygon(_shape(Vector2(6, 6) * (1.0 - press), 0.0), Color("#9b5bff"))
		draw_colored_polygon(_shape(lift, 0.0), fill_color)
		if not disabled:
			var w := size.x
			var sweep := fmod(idle, 3.6) / 0.75
			if sweep < 1.0:
				var x := lerpf(-60.0, w, sweep)
				var band := PackedVector2Array([lift + Vector2(x + SLANT, 0), lift + Vector2(x + SLANT + 34.0, 0), lift + Vector2(x + 34.0, size.y), lift + Vector2(x, size.y)])
				for piece in Geometry2D.intersect_polygons(band, _shape(lift, 0.0)):
					draw_colored_polygon(piece, Color(1, 1, 1, 0.42))
			draw_colored_polygon(PackedVector2Array([lift + Vector2(SLANT + 2, 2), lift + Vector2(w - 2, 2), lift + Vector2(w - 3.6, 8), lift + Vector2(SLANT + 0.4, 8)]), Color(1, 1, 1, 0.35))
			var tip := lift + Vector2(w - SLANT - 46, size.y * 0.5)
			var ink := Color("#141824")
			var nudge := maxf(0.0, sin(idle * 3.4)) * 4.0
			for i in 2:
				var x := tip.x + i * 14.0 + maxf(glow * 6.0, nudge)
				draw_polyline(PackedVector2Array([Vector2(x, tip.y - 11), Vector2(x + 10, tip.y), Vector2(x, tip.y + 11)]), ink, 4.0, true)
		else:
			draw_polyline(_closed(_shape(lift, 0.0)), Color("#3b4760"), 1.5, true)

	func _closed(points: PackedVector2Array) -> PackedVector2Array:
		var out := points.duplicate()
		out.append(points[0])
		return out

## Panel with chamfered corners, a neon border, optional outer glow and
## corner brackets. Extends Panel so existing panel checks still find it.
class CutPanel extends Panel:
	var fill := Color(0.05, 0.08, 0.14, 0.9)
	var border := Color("#26385c")
	var border_width := 1.5
	var accent := Color(0, 0, 0, 0)
	var cut := 16.0
	var glow := 0.0:
		set(value):
			glow = value
			queue_redraw()
	## Panels with corner brackets carry a small light that runs round the border.
	var flow_offset := 0.0
	var _flow_clock := 0.0

	func _init() -> void:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		if accent.a <= 0.0 or not is_visible_in_tree():
			return
		_flow_clock += delta
		queue_redraw()

	func _slice(points: PackedVector2Array, start: float, length: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		var walked := 0.0
		var stop := start + length
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			var span := a.distance_to(b)
			var lo := walked
			var hi := walked + span
			walked = hi
			if hi < start or lo > stop or span <= 0.0:
				continue
			var from := maxf(start, lo)
			var to := minf(stop, hi)
			if out.is_empty():
				out.append(a.lerp(b, (from - lo) / span))
			out.append(a.lerp(b, (to - lo) / span))
		return out

	func _draw_flow() -> void:
		var ring := _shape(0.0)
		ring.append(ring[0])
		var total := 0.0
		for i in ring.size() - 1:
			total += ring[i].distance_to(ring[i + 1])
		if total <= 0.0:
			return
		var head := fmod(_flow_clock / 9.0 + flow_offset, 1.0) * total
		var trail := minf(150.0, total * 0.12)
		var start := head - trail
		var parts: Array = []
		if start >= 0.0:
			parts.append(_slice(ring, start, trail))
		else:
			parts.append(_slice(ring, 0.0, head))
			parts.append(_slice(ring, total + start, -start))
		for part in parts:
			if (part as PackedVector2Array).size() >= 2:
				draw_polyline(part, Color(accent, 0.22), 7.0, true)
				draw_polyline(part, Color(1, 1, 1, 0.75).lerp(accent, 0.45), 2.5, true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _shape(g: float) -> PackedVector2Array:
		var w := size.x
		var h := size.y
		var c := minf(cut, minf(w, h) * 0.5)
		var d := g * 0.414
		return PackedVector2Array([
			Vector2(c - d, -g), Vector2(w + g, -g), Vector2(w + g, h - c + d),
			Vector2(w - c + d, h + g), Vector2(-g, h + g), Vector2(-g, c - d),
		])

	func _draw() -> void:
		var glow_color := accent if accent.a > 0.0 else border
		if glow > 0.01 and glow_color.a > 0.0:
			for i in 4:
				var ring := _shape(2.0 + i * 3.5)
				ring.append(ring[0])
				draw_polyline(ring, Color(glow_color, (0.22 - i * 0.05) * glow), 3.5, true)
		var points := _shape(0.0)
		draw_colored_polygon(points, fill)
		var top := Color(1, 1, 1, 0.045)
		draw_line(Vector2(cut + 2, 1.5), Vector2(size.x - 2, 1.5), top, 1.0)
		if border.a > 0.0:
			var outline := points.duplicate()
			outline.append(points[0])
			draw_polyline(outline, border, border_width, true)
		if accent.a > 0.0:
			var c := minf(cut, minf(size.x, size.y) * 0.5)
			draw_line(Vector2(0, c), Vector2(c, 0), accent, 3.0, true)
			draw_line(Vector2(c, 0), Vector2(c + 56, 0), accent, 3.0)
			draw_line(Vector2(0, c), Vector2(0, c + 30), accent, 3.0)
			var w := size.x
			var h := size.y
			draw_line(Vector2(w, h - c), Vector2(w - c, h), accent, 3.0, true)
			draw_line(Vector2(w - c, h), Vector2(w - c - 56, h), accent, 3.0)
			draw_line(Vector2(w, h - c), Vector2(w, h - c - 30), accent, 3.0)
			_draw_flow()

## Seeded paint splat: a blob, satellite drops and a couple of drips.
class Splat extends Control:
	var tint := Color(1, 1, 1, 0.5)
	var seed_value := 1

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var h := maxf(1.0, size.y)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(size.x / h, 1.0))
		var center := Vector2(h * 0.5, h * 0.5)
		var radius := h * 0.3
		draw_circle(center, radius, tint)
		for i in 9:
			var angle := rng.randf() * TAU
			var dir := Vector2(cos(angle), sin(angle))
			draw_circle(center + dir * radius * rng.randf_range(0.55, 0.95), radius * rng.randf_range(0.3, 0.55), tint)
		for i in 14:
			var angle := rng.randf() * TAU
			var dir := Vector2(cos(angle), sin(angle))
			draw_circle(center + dir * radius * rng.randf_range(1.15, 1.65), radius * rng.randf_range(0.04, 0.13), tint)
		for i in 3:
			var x := center.x + rng.randf_range(-0.7, 0.7) * radius
			var length := radius * rng.randf_range(0.6, 1.4)
			var width := radius * rng.randf_range(0.06, 0.12)
			draw_rect(Rect2(x - width * 0.5, center.y, width, radius * 0.4 + length), tint)
			draw_circle(Vector2(x, center.y + radius * 0.4 + length), width * 0.85, tint)

## Slow drifting voxel motes for the backdrop.
class Motes extends Control:
	var dots: Array = []
	var clock := 0.0

	func setup(count: int, colors: Array) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 4242
		for i in count:
			dots.append({
				"p": Vector2(rng.randf() * size.x, rng.randf() * size.y),
				"speed": rng.randf_range(8.0, 26.0),
				"size": rng.randf_range(3.0, 8.0),
				"color": colors[i % colors.size()],
				"phase": rng.randf() * TAU,
			})

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		clock += delta
		queue_redraw()

	func _draw() -> void:
		for dot in dots:
			var p: Vector2 = dot.p
			var y := fposmod(p.y - clock * float(dot.speed), size.y + 40.0) - 20.0
			var x := p.x + sin(clock * 0.5 + float(dot.phase)) * 14.0
			var a := 0.18 + 0.22 * (0.5 + 0.5 * sin(clock * 1.3 + float(dot.phase)))
			var s: float = dot.size
			draw_rect(Rect2(x, y, s, s), Color(dot.color, a))

## Diagonal paint streak that sweeps behind content on page changes.
class Streak extends Control:
	func _draw() -> void:
		var h := size.y
		var k := h * 0.32
		_band(0.0, 150.0, k, h, Color("#9b5bff", 0.32))
		_band(170.0, 200.0, k, h, Color("#00e5ff", 0.4))
		_band(220.0, 236.0, k, h, Color("#ffd600", 0.38))

	func _band(x0: float, x1: float, k: float, h: float, color: Color) -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(x0 + k, 0), Vector2(x1 + k, 0), Vector2(x1, h), Vector2(x0, h)]), color)

## Full-screen paint wipe used when deploying from the lobby into a match.
class Curtain extends Control:
	var font: Font
	var caption := ""
	var cover := 0.0:
		set(value):
			cover = value
			queue_redraw()
	var leave := 0.0:
		set(value):
			leave = value
			queue_redraw()

	func _band(x0: float, x1: float, k: float, h: float, color: Color) -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(x0 + k, 0), Vector2(x1 + k, 0), Vector2(x1, h), Vector2(x0, h)]), color)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := h * 0.35
		var ink := Color("#0b0f1c")
		if leave <= 0.0:
			var edge := lerpf(-k - 240.0, w + 40.0, cover)
			_band(-k - 400.0, edge, k, h, ink)
			_band(edge, edge + 44.0, k, h, Color("#00e5ff"))
			_band(edge + 44.0, edge + 190.0, k, h, Color("#9b5bff"))
		else:
			var start := lerpf(-k - 10.0, w + k + 240.0, leave)
			_band(start, w + k + 400.0, k, h, ink)
			_band(start - 44.0, start, k, h, Color("#ffd600"))
			_band(start - 190.0, start - 44.0, k, h, Color("#9b5bff"))
		if font != null and caption != "":
			var a := clampf((cover - 0.7) / 0.3, 0.0, 1.0) * clampf(1.0 - leave * 2.5, 0.0, 1.0)
			if a > 0.0:
				var px := 56
				var text_size := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
				var at := Vector2((w - text_size.x) * 0.5, h * 0.5 + text_size.y * 0.3)
				draw_string(font, at + Vector2(5, 5), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("#9b5bff", a))
				draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("#ffd600", a))
				draw_rect(Rect2(w * 0.5 - 60.0, at.y + 24.0, 120.0 * a, 5.0), Color("#00e5ff", a))

class NavIcon extends Control:
	var kind := "home"
	var tint := Color.WHITE

	func _draw() -> void:
		var s := size.x
		var wid := 2.5
		match kind:
			"home":
				draw_polyline(PackedVector2Array([Vector2(2, s * 0.48), Vector2(s * 0.5, 3), Vector2(s - 2, s * 0.48)]), tint, wid, true)
				draw_polyline(PackedVector2Array([Vector2(s * 0.18, s * 0.4), Vector2(s * 0.18, s - 2), Vector2(s * 0.82, s - 2), Vector2(s * 0.82, s * 0.4)]), tint, wid, true)
				draw_rect(Rect2(s * 0.42, s * 0.62, s * 0.16, s * 0.36), tint)
			"weapon":
				draw_rect(Rect2(1, s * 0.3, s * 0.86, s * 0.2), tint)
				draw_rect(Rect2(s * 0.86, s * 0.34, s * 0.14, s * 0.1), tint)
				draw_rect(Rect2(s * 0.12, s * 0.5, s * 0.2, s * 0.42), tint)
				draw_rect(Rect2(s * 0.42, s * 0.5, s * 0.12, s * 0.2), tint)
				draw_rect(Rect2(s * 0.3, s * 0.18, s * 0.3, s * 0.08), tint)
			"character":
				draw_arc(Vector2(s * 0.5, s * 0.3), s * 0.22, 0.0, TAU, 24, tint, wid, true)
				draw_arc(Vector2(s * 0.5, s * 1.02), s * 0.44, PI * 1.08, PI * 1.92, 24, tint, wid, true)
			"shop":
				draw_polyline(PackedVector2Array([Vector2(s * 0.14, s * 0.32), Vector2(s * 0.86, s * 0.32), Vector2(s * 0.8, s - 2), Vector2(s * 0.2, s - 2), Vector2(s * 0.14, s * 0.32)]), tint, wid, true)
				draw_arc(Vector2(s * 0.5, s * 0.32), s * 0.2, PI, TAU, 16, tint, wid, true)

class AvatarBadge extends Control:
	var spin := 0.0

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 2.0
		draw_circle(c, r, Color("#1a1f2b"))
		draw_arc(c, r, 0.0, TAU, 48, Color("#00e5ff"), 3.0, true)
		draw_arc(c, r + 4.0, -PI * 0.9 + spin, -PI * 0.2 + spin, 24, Color("#9b5bff"), 3.0, true)
		draw_arc(c, r + 4.0, PI * 0.15 - spin * 1.4, PI * 0.45 - spin * 1.4, 12, Color("#ffd600"), 3.0, true)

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
