extends Control
## Character choice shown while a player is picking a spawn point.
##
## A panel docked on the left edge of the map lists the three squad soldiers
## and the three leaders as portrait cards in the lobby's neon style. The map
## to the right stays clickable: the chosen character is sent together with
## the spawn click. Keys 1-6 pick a card directly.

signal skin_chosen(skin: int)

const CYAN := Color(0x39e7f5ff)
const YELLOW := Color(0xffe334ff)
const WHITE := Color(0xf2f7ffff)
const MUTED := Color(0xa1b4cdff)
const LINE := Color(0x284255ff)
const PANEL := Color(0x070f1ee8)
const CARD := Color(0x101b2cf5)
const CARD_ON := Color(0x13333ef5)
const WIDTH := 316.0
const CARD_SIZE := Vector2(88, 132)
# Skin index (CharacterArt.SKINS order), portrait, name key, accent.
const CHOICES := [
	[0, "res://ui/home/covers/character_blue_cover.png", "respawn.squad.blue", Color(0x4fb8ffff)],
	[1, "res://ui/home/covers/character_red_cover.png", "respawn.squad.red", Color(0xff4f8bff)],
	[2, "res://ui/home/covers/character_yellow_cover.png", "respawn.squad.yellow", Color(0xffc04fff)],
	[3, "res://ui/home/covers/cover_07.png", "respawn.leader.07", Color(0x39dfffff)],
	[4, "res://ui/home/covers/cover_03.png", "respawn.leader.03", Color(0xff55caff)],
	[5, "res://ui/home/covers/defective_cover.png", "respawn.leader.defective", Color(0x9b6bffff)],
]

var selected := 1
var _cards: Array[Dictionary] = []
var _bold: Font
var _regular: Font
var _panel: Panel
var _caption: Label

func build() -> void:
	name = "RespawnCharacterPicker"
	set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	offset_right = WIDTH
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bold = _font(700)
	_regular = _font(400)
	_panel = Panel.new()
	_panel.name = "Backdrop"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := StyleBoxFlat.new()
	box.bg_color = PANEL
	box.border_color = LINE
	box.border_width_right = 2
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 18
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 18
	column.offset_right = -16
	column.offset_top = 22
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)
	var accent := ColorRect.new()
	accent.color = CYAN
	accent.custom_minimum_size = Vector2(46, 4)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(accent)
	_label(column, Locale.tr_key("respawn.choose.fighter"), 26, WHITE, _bold)
	_label(column, Locale.tr_key("respawn.choose.hint"), 14, MUTED, _regular).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for group in [[Locale.tr_key("respawn.group.squad"), [0, 1, 2]], [Locale.tr_key("respawn.group.leaders"), [3, 4, 5]]]:
		var heading := _label(column, str(group[0]).to_upper(), 13, CYAN, _bold)
		heading.add_theme_constant_override("line_spacing", 0)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		for index: int in group[1]:
			_cards.append(_card(row, index))
	_caption = _label(column, "", 15, WHITE, _bold)
	_paint()

func choose(skin: int) -> void:
	skin = clampi(skin, 0, CHOICES.size() - 1)
	if skin == selected:
		return
	selected = skin
	_paint()
	skin_chosen.emit(selected)

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key >= KEY_1 and key <= KEY_6:
		choose(key - KEY_1)
		get_viewport().set_input_as_handled()

func _card(parent: Control, index: int) -> Dictionary:
	var choice: Array = CHOICES[index]
	var card := Button.new()
	card.name = "Character%d" % index
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_ALL
	card.flat = true
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = Locale.tr_key(str(choice[2]))
	parent.add_child(card)
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = CARD
	style.border_color = LINE
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	frame.add_theme_stylebox_override("panel", style)
	card.add_child(frame)
	var portrait := TextureRect.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var live := _live_portrait(card, int(choice[0]), choice[3])
	portrait.texture = live if live != null else (load(str(choice[1])) if ResourceLoader.exists(str(choice[1])) else null)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.position = Vector2(4, 4)
	portrait.size = CARD_SIZE - Vector2(8, 30)
	portrait.clip_contents = true
	card.add_child(portrait)
	var stripe := ColorRect.new()
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.color = choice[3]
	stripe.position = Vector2(4, CARD_SIZE.y - 26)
	stripe.size = Vector2(CARD_SIZE.x - 8, 3)
	card.add_child(stripe)
	var title := Label.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.text = Locale.tr_key(str(choice[2]))
	title.add_theme_font_override("font", _bold)
	title.add_theme_font_size_override("font_size", 13)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.clip_text = true
	title.position = Vector2(2, CARD_SIZE.y - 22)
	title.size = Vector2(CARD_SIZE.x - 4, 20)
	card.add_child(title)
	var number := Label.new()
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.text = str(index + 1)
	number.add_theme_font_override("font", _bold)
	number.add_theme_font_size_override("font_size", 12)
	number.add_theme_color_override("font_color", MUTED)
	number.position = Vector2(8, 6)
	card.add_child(number)
	card.pressed.connect(choose.bind(index))
	card.mouse_entered.connect(func() -> void: _hover(index, true))
	card.mouse_exited.connect(func() -> void: _hover(index, false))
	return {"index": index, "style": style, "title": title, "number": number, "card": card, "portrait": portrait}

func _hover(index: int, inside: bool) -> void:
	for card in _cards:
		if int(card.index) == index and index != selected:
			(card.style as StyleBoxFlat).border_color = MUTED if inside else LINE

func _paint() -> void:
	for card in _cards:
		var on := int(card.index) == selected
		var style := card.style as StyleBoxFlat
		style.bg_color = CARD_ON if on else CARD
		style.border_color = CYAN if on else LINE
		style.shadow_color = Color(CYAN, 0.45) if on else Color(0, 0, 0, 0)
		style.shadow_size = 8 if on else 0
		(card.title as Label).add_theme_color_override("font_color", WHITE if on else MUTED)
		(card.number as Label).add_theme_color_override("font_color", YELLOW if on else MUTED)
		(card.portrait as TextureRect).modulate = Color.WHITE if on else Color(0.72, 0.76, 0.84)
	if _caption != null:
		_caption.text = "%s  ·  %s" % [Locale.tr_key("respawn.selected"), Locale.tr_key(str(CHOICES[selected][2]))]

func _label(parent: Control, text: String, size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _font(weight: int) -> Font:
	var latin := SystemFont.new()
	latin.font_names = PackedStringArray(["Chakra Petch", "Bahnschrift", "Segoe UI"])
	latin.font_weight = weight
	var cjk := SystemFont.new()
	cjk.font_names = PackedStringArray(["Segoe UI", "Yu Gothic UI", "Meiryo UI", "Noto Sans CJK JP", "Microsoft YaHei UI"])
	cjk.font_weight = weight
	var chain: Array[Font] = [cjk]
	latin.fallbacks = chain
	return latin

## Sets the highlighted card without announcing a new choice (e.g. the
## character carried over from the lobby).
func set_selected(skin: int) -> void:
	selected = clampi(skin, 0, CHOICES.size() - 1)
	_paint()

const CharacterArt = preload("res://presentation/voxel_character_art.gd")
const Catalog = preload("res://presentation/model_catalog.gd")
static var _catalog: ModelCatalog
## Head-and-shoulders framing as shares of the model height: eye height,
## look-at height, distance.
const HEAD_SHOT := Vector3(0.80, 0.76, 0.95)

## Renders the real in-game character once into a small viewport so each card
## shows exactly the model the player will deploy as. Falls back to the cover.
func _live_portrait(card: Control, skin: int, accent: Color) -> Texture2D:
	return render_portrait(card, skin, accent, Vector2i(CARD_SIZE - Vector2(8, 30)) * 2)

## The live character portrait (see _live_portrait), hosted under `host`.
## `head` frames the head and shoulders, for the in-game player card.
static func render_portrait(host: Node, skin: int, accent: Color, size: Vector2i, head := false) -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	if _catalog == null:
		_catalog = Catalog.new()
		_catalog.load_index()
	var model := CharacterArt.instantiate(skin, _catalog)
	if model == null:
		return null
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = accent.darkened(0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#9db4ee")
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	viewport.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 35, 0)
	key.light_energy = 1.1
	viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 200, 0)
	rim.light_color = accent
	rim.light_energy = 1.4
	viewport.add_child(rim)
	viewport.add_child(model)
	model.rotation_degrees.y = -22
	model.position.y = -_catalog.model_bounds(model).position.y
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null and player.has_animation(&"combat/idle"):
		player.play(&"combat/idle")
		player.seek(0.0, true)
	var camera := Camera3D.new()
	camera.fov = 30
	viewport.add_child(camera)
	if head:
		var tall := _catalog.model_bounds(model).size.y
		camera.look_at_from_position(Vector3(0.05, tall * HEAD_SHOT.x, tall * HEAD_SHOT.z), Vector3(0, tall * HEAD_SHOT.y, 0))
	else:
		camera.look_at_from_position(Vector3(0.12, 1.14, 2.35), Vector3(0, 0.88, 0))
	camera.current = true
	return viewport.get_texture()
