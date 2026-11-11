extends CanvasLayer
class_name TemporaryHud

signal connect_requested(host: String, port_text: String, key: String, world_id: String)
signal reconnect_requested
signal buy_requested(item_id: String)
signal use_requested(item_id: String)

var banner: Label
var readout: Label
var bag: Label
var host_box: LineEdit
var port_box: LineEdit
var key_box: LineEdit
var world_box: LineEdit

func build() -> void:
	name = "TEMPORARY_HUD"
	banner = Label.new()
	banner.text = "TEMPORARY  click Connect, then click ground. WASD move, mouse aims, left attacks, R reloads, 1/2/3 slots, Tab bag, F door, P shop, F11 window, Esc menu"
	banner.position = Vector2(16, 8)
	add_child(banner)
	readout = Label.new()
	readout.text = "not connected"
	readout.position = Vector2(16, 36)
	add_child(readout)
	bag = Label.new()
	bag.position = Vector2(16, 64)
	bag.visible = false
	add_child(bag)
	host_box = _field("127.0.0.1", Vector2(16, 96))
	port_box = _field("17660", Vector2(180, 96))
	key_box = _field("slice-alpha", Vector2(300, 96))
	world_box = _field("map_20260731_121503", Vector2(460, 96))
	var connect := Button.new()
	connect.text = "Connect"
	connect.position = Vector2(720, 96)
	connect.pressed.connect(_emit_connect)
	add_child(connect)
	var again := Button.new()
	again.text = "Reconnect"
	again.position = Vector2(820, 96)
	again.pressed.connect(func() -> void: reconnect_requested.emit())
	add_child(again)
	_offer("bread", Vector2(16, 140), false)
	_offer("buy_pistol", Vector2(110, 140), false)
	_offer("ammo_pistol", Vector2(230, 140), false)
	_offer("apple", Vector2(360, 140), true)
	_offer("pie", Vector2(450, 140), true)

func set_status(text: String) -> void:
	readout.text = text

func show_authority(player_id: String, tile_x: float, tile_y: float, tick: int, hp: int, gold: int, satiety: int, shop: String, inside: bool, note: String, phase: String, weapon: String, mag: int, reserve: int) -> void:
	var place := shop if inside else "world"
	readout.text = "player=%s x=%.1f y=%.1f hp=%s gold=%s satiety=%s %s tick=%s %s %s mag=%s/%s %s" % [player_id, tile_x, tile_y, hp, gold, satiety, place, tick, phase, weapon, mag, reserve, note]

func show_bag(apple: int, wood: int, grass: int, using: String) -> void:
	bag.visible = true
	bag.text = "TEMPORARY bag  apple=%s wood=%s grass=%s use=%s" % [apple, wood, grass, using]

func hide_bag() -> void:
	bag.visible = false

func _field(value: String, at: Vector2) -> LineEdit:
	var box := LineEdit.new()
	box.text = value
	box.position = at
	box.size = Vector2(110, 28)
	add_child(box)
	return box

func _emit_connect() -> void:
	connect_requested.emit(host_box.text, port_box.text, key_box.text, world_box.text)

func _offer(item_id: String, at: Vector2, consume: bool) -> void:
	var button := Button.new()
	button.text = item_id
	button.position = at
	button.pressed.connect(func() -> void:
		if consume:
			use_requested.emit(item_id)
		else:
			buy_requested.emit(item_id)
	)
	add_child(button)
