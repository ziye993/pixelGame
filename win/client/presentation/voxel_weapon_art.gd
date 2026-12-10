extends RefCounted

const CASE := Color("#24243d")
const STEEL := Color("#48516a")
const GRIP := Color("#151627")
const CYAN := Color("#27d9ff")
const PINK := Color("#fb369f")
const GOLD := Color("#ffd15a")
const LASER_FLASH := Color("#50eaff")
const RIFLE_FLASH := Color("#ffc274")
const NEUTRAL_TRACER := Color("#d7e4f2")
## The build laser: light tool casing and its mint construction glow.
const BUILD_CASE := Color("#c3ced8")
const BUILD_GLOW := Color("#5ff0c8")

static func tracer_tint(weapon: String) -> Color:
	match weapon:
		"pistol":
			return CYAN
		"rifle":
			return Color("#7dffb2")
		"smg":
			return Color("#39e7f5")
		"sniper":
			return GOLD
		"shotgun", "slug_shotgun":
			return PINK
		"turret":
			return Color("#ff9a3c")
		_:
			return NEUTRAL_TRACER

static func tracer(id, weapon := "") -> Node3D:
	var prop := Node3D.new()
	_block(prop, Vector3(0, 0, -.032), Vector3(.045, .045, .16), Color.WHITE, .85)
	_block(prop, Vector3(0, 0, .103), Vector3(.034, .034, .20), CYAN, .9)
	_block(prop, Vector3(0, 0, .236), Vector3(.023, .023, .066), CYAN, .48)
	retint_tracer(prop, id, weapon)
	prop.set_disable_scale(true)
	for mesh in prop.get_children():
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return prop

static func retint_tracer(prop: Node3D, id, weapon := "") -> void:
	var family := weapon if not weapon.is_empty() else str(id)
	var tint := tracer_tint(family)
	var body := (prop.get_child(1) as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	var tail := (prop.get_child(2) as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	body.albedo_color = tint
	body.emission = tint
	tail.albedo_color = tint.darkened(.14)
	tail.emission = tail.albedo_color

static func death_box() -> Node3D:
	var box := Node3D.new()
	_block(box, Vector3(0, -.05, 0), Vector3(.78, .38, .50), CASE)
	_block(box, Vector3(0, .13, 0), Vector3(.80, .035, .52), CYAN, .6)
	_block(box, Vector3(0, .195, 0), Vector3(.82, .10, .54), STEEL)
	for x: float in [-.28, .28]:
		_block(box, Vector3(x, -.07, 0), Vector3(.075, .35, .52), GRIP)
		_block(box, Vector3(x, .20, 0), Vector3(.08, .115, .55), GRIP)
		for z: float in [-.27, .27]:
			_block(box, Vector3(x, .095, z), Vector3(.09, .13, .025), GOLD, .28)
	for x: float in [-.10, .10]:
		_block(box, Vector3(x, .275, 0), Vector3(.04, .08, .06), GRIP)
	_block(box, Vector3(0, .31, 0), Vector3(.24, .045, .06), STEEL)
	return box

static func pickup_gem(id: String) -> Node3D:
	var gem := Node3D.new()
	var tint := GOLD if posmod(id.hash(), 3) != 0 else Color("#81ef53")
	for row in 5:
		var width := [0.094, 0.19, 0.23, 0.18, 0.092][row] as float
		var layer := Vector3(0, (row - 2) * .055, 0)
		_block(gem, layer, Vector3(width, .057, width), tint.lightened(row * .055), .49)
	_block(gem, Vector3(.085, .035, -.085), Vector3(.04, .11, .05), Color.WHITE, .7)
	gem.rotation.y = PI / 4
	return gem

static func flash_duration(weapon_id: String, heavy: bool) -> float:
	match weapon_id:
		"rifle": return 0.052
		"activity_engineer_laser": return 0.070
	return 0.065 if heavy else 0.048

static func dress_flash(flash: MeshInstance3D, weapon_id := "") -> void:
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if weapon_id == "rifle":
		_flash_core(flash, Vector3(0.063, 0.09, 0.063), Color("#fff0bf"))
		_block(flash, Vector3(0, 0.104, 0), Vector3(0.049, 0.106, 0.049), Color("#ffe2a2"), 1.25)
		for fin in [-1.0, 1.0]:
			_block(flash, Vector3(fin * 0.048, 0.038, 0), Vector3(0.035, 0.064, 0.027), RIFLE_FLASH, 1.1)
			_block(flash, Vector3(0, 0.024, fin * 0.042), Vector3(0.028, 0.049, 0.031), RIFLE_FLASH, 1.0)
	elif weapon_id == "activity_engineer_laser":
		_flash_core(flash, Vector3(0.047, 0.082, 0.047), Color("#d4faff"))
		_block(flash, Vector3(0, 0.105, 0), Vector3(0.042, 0.16, 0.042), LASER_FLASH, 1.22)
		for fin in [-1.0, 1.0]:
			_block(flash, Vector3(fin * 0.045, 0.042, 0), Vector3(0.028, 0.065, 0.028), LASER_FLASH, 0.95)
			_block(flash, Vector3(0, 0.042, fin * 0.045), Vector3(0.028, 0.065, 0.028), LASER_FLASH, 0.95)
	else:
		_dress_generic_flash(flash)
	for part in flash.get_children():
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _flash_core(flash: MeshInstance3D, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	flash.mesh = mesh
	var material := flash.material_override as StandardMaterial3D
	material.albedo_color = color
	material.emission = color
	material.emission_energy_multiplier = 1.2
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

static func _dress_generic_flash(flash: MeshInstance3D) -> void:
	for index in 9:
		var angle := float(index) * TAU / 9.0
		var radius := .050 + (index % 3) * .027
		var point := Vector3(cos(angle) * radius, .075 + (index % 3) * .025, sin(angle) * radius)
		var color: Color = [CYAN, PINK, GOLD][index % 3]
		_block(flash, point, Vector3(.027, .085 - (index % 3) * .020, .029), color, 1.05)

static func add_recoil_detail(weapon: Node3D, weapon_id: String) -> Node3D:
	if weapon_id not in ["rifle", "activity_engineer_laser"]:
		return null
	var detail := Node3D.new()
	detail.name = "VisibleRecoilDetail"
	weapon.add_child(detail)
	if weapon_id == "rifle":
		_block(detail, Vector3(0, 0.28, 0.142), Vector3(0.12, 0.165, 0.04), STEEL)
		_block(detail, Vector3(0, 0.236, 0.168), Vector3(0.089, 0.038, 0.015), Color("#a4a5b2"))
	else:
		for side in [-1.0, 1.0]:
			_block(detail, Vector3(side * 0.071, 0.35, 0.138), Vector3(0.035, 0.114, 0.043), LASER_FLASH, 0.48)
	return detail

# The held-weapon convention is +Y down the barrel, with the grip at origin.
static func compose(id: String) -> Node3D:
	var prop := Node3D.new()
	if id.is_empty():
		return prop
	if id == "activity_engineer_builder":
		# The engineer's build laser: a chunky handheld emitter that projects a
		# steady construction beam. Light casing, mint power cell and focusing
		# coils, a gold collar; the beam leaves from BuildEmitter at the lens.
		_block(prop, Vector3(0, -.02, .14), Vector3(.11, .13, .20), GRIP)
		_block(prop, Vector3(0, .07, .11), Vector3(.05, .05, .07), STEEL)
		_block(prop, Vector3(0, -.09, 0), Vector3(.18, .06, .18), STEEL)
		_block(prop, Vector3(0, .12, 0), Vector3(.22, .36, .22), BUILD_CASE)
		_block(prop, Vector3(0, .12, -.12), Vector3(.16, .30, .03), STEEL)
		_block(prop, Vector3(0, .10, -.155), Vector3(.10, .24, .07), BUILD_GLOW, .65)
		for side: float in [-1.0, 1.0]:
			_block(prop, Vector3(side * .115, .14, .02), Vector3(.02, .22, .12), STEEL)
			for i in 3:
				_block(prop, Vector3(side * .127, .07 + i * .065, .02), Vector3(.012, .03, .10), BUILD_GLOW, .5)
		_block(prop, Vector3(0, .305, 0), Vector3(.235, .035, .235), GOLD)
		_block(prop, Vector3(0, .36, 0), Vector3(.13, .09, .13), STEEL)
		_block(prop, Vector3(0, .475, 0), Vector3(.085, .21, .085), CASE)
		for i in 3:
			_block(prop, Vector3(0, .41 + i * .062, 0), Vector3(.17 - i * .02, .026, .17 - i * .02), BUILD_GLOW, .95)
		_block(prop, Vector3(0, .585, 0), Vector3(.075, .024, .075), Color("#effffa"), 1.8)
		var emitter := Marker3D.new()
		emitter.name = "BuildEmitter"
		emitter.position = Vector3(0, .60, 0)
		prop.add_child(emitter)
		return prop
	if id == "hammer":
		_block(prop, Vector3(0, -.06, 0), Vector3(.068, .76, .08), GRIP)
		_block(prop, Vector3(0, .34, 0), Vector3(.56, .32, .32), CASE)
		for side in [-1.0, 1.0]:
			_block(prop, Vector3(side * .30, .34, 0), Vector3(.14, .37, .36), GOLD, 0.14)
		return prop
	if id == "activity_technician_grenade":
		_block(prop, Vector3.ZERO, Vector3(.42, .50, .37), CASE)
		_block(prop, Vector3(0, -.05, 0), Vector3(.44, .13, .39), PINK, 0.18)
		_block(prop, Vector3(0, .27, 0), Vector3(.18, .12, .19), GOLD)
		return prop
	if id in ["shotgun","slug_shotgun"]:
		var scatter := id == "shotgun"
		var accent := Color("#ff9953") if scatter else Color("#b393fa")
		_block(prop, Vector3(0,-.28,.055),Vector3(.21,.34,.17),CASE)
		_block(prop, Vector3(0,-.46,.065),Vector3(.24,.09,.21),GRIP)
		_block(prop, Vector3(0,-.045,.12),Vector3(.13,.16,.19),GRIP)
		_block(prop, Vector3(0,.08,0),Vector3(.26,.35,.23),STEEL)
		if scatter:
			for side: float in [-1.0,1.0]:
				_block(prop,Vector3(side*.09,.43,-.035),Vector3(.16,.47,.15),CASE)
				_block(prop,Vector3(side*.09,.669,-.035),Vector3(.105,.012,.095),GRIP)
				_block(prop,Vector3(side*.09,.678,-.035),Vector3(.06,.01,.055),GOLD,.36)
			_block(prop,Vector3(0,.34,.078),Vector3(.32,.23,.11),accent)
			for i in 4:
				_block(prop,Vector3(0,.255+.055*i,.112),Vector3(.33,.02,.065),GRIP)
		else:
			_block(prop,Vector3(0,.46,0),Vector3(.15,.56,.16),CASE)
			_block(prop,Vector3(0,.69,0),Vector3(.20,.13,.21),STEEL)
			_block(prop,Vector3(0,.76,0),Vector3(.09,.013,.09),GRIP)
			_block(prop,Vector3(0,.29,.055),Vector3(.22,.23,.18),accent)
			_block(prop,Vector3(0,.12,-.145),Vector3(.12,.20,.10),CASE)
			_block(prop,Vector3(0,.22,-.145),Vector3(.08,.015,.07),CYAN,.45)
		for i in 3:
			_block(prop,Vector3(.14,-.02+i*.066,.005),Vector3(.045,.047,.14),accent)
		return prop
	var short := id in ["pistol", "activity_medic_heal_pistol"]
	var wide := id in ["shotgun", "slug_shotgun", "activity_heavy_gatling"]
	var sniping := id == "sniper"
	var length := .31 if short else (.89 if sniping else .62)
	var width := .32 if wide else .24
	var accent := GOLD if wide else (PINK if id.begins_with("activity_") else CYAN)
	_block(prop, Vector3(0, -.06, .04), Vector3(width * .62, .29, .22), GRIP)
	_block(prop, Vector3(0, .10, 0), Vector3(width, .37, .23), CASE)
	_block(prop, Vector3(0, .14, -.125), Vector3(width * .85, .38, .04), STEEL)
	if not short:
		_block(prop, Vector3(0, -.25, 0), Vector3(width * .8, .24, .20), CASE)
		_block(prop, Vector3(0, -.06, .18), Vector3(width * .62, .21, .19), STEEL)
		_block(prop, Vector3(0, .32, 0), Vector3(width * 1.08, .20, .25), accent)
		if sniping:
			_block(prop, Vector3(0, .18, -.18), Vector3(.14, .26, .11), CASE)
	var front := length * .76
	if id in ["smg","activity_medic_smg"]:
		_block(prop,Vector3(0,.07,.20),Vector3(.12,.135,.28),STEEL)
		if id == "activity_medic_smg":
			for side: float in [-1.0,1.0]:
				_block(prop,Vector3(side*.13,.1,0),Vector3(.04,.14,.045),Color("#f3fff4"),.3)
				_block(prop,Vector3(side*.13,.1,0),Vector3(.04,.045,.13),Color("#f3fff4"),.3)
	elif id == "activity_heavy_gatling":
		for i in 6:
			var angle := i * TAU / 6
			_block(prop,Vector3(.10*cos(angle),.51,.10*sin(angle)),Vector3(.072,.46,.072),STEEL)
		_block(prop,Vector3(0,.60,0),Vector3(.28,.055,.28),GOLD)
	elif id == "activity_medic_heal_pistol":
		_block(prop,Vector3(0,.04,-.13),Vector3(.13,.24,.10),Color("#76ffac"),.55)
	_block(prop, Vector3(0, front - .075, 0), Vector3(width * .68, .19, .17), CASE)
	_block(prop, Vector3(0, front, 0), Vector3(width * .79, .076, .19), STEEL)
	_block(prop, Vector3(0, front + .043, 0), Vector3(.069, .010, .065), CYAN, 0.95)
	for side in [-1.0, 1.0]:
		for i in (2 if short else 3):
			_block(prop, Vector3(side * width * .51, .052 + .073 * i, -.023), Vector3(.031, .036, .107), accent if i == 0 else CYAN, .48)
	return prop

static func _block(parent: Node3D, point: Vector3, size: Vector3, color: Color, glow := 0.0) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.76
	if glow > 0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	mesh.material = material
	part.mesh = mesh
	part.position = point
	parent.add_child(part)
