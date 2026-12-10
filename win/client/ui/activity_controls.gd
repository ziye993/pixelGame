extends Control

signal action_requested(action: String, payload: Dictionary)
signal blueprint_selected(structure: String)

const TEXT := Color("#edf6fd")
const MUTED := Color("#b4c8d6")
const ACCENT := Color("#71ecda")
const WARNING := Color("#ffcc83")
var ROLES := {
	"engineer": [Locale.tr_key("activity.controls.engineer.73ca2e"), Locale.tr_key("activity.controls.laser.gun.engineer.s.hammer.71c372"), Locale.tr_key("activity.controls.layout.blueprints.construct.and.maintain.f.bab826")],
	"medic": [Locale.tr_key("activity.controls.medic.b75bbe"), Locale.tr_key("activity.controls.submachine.gun.healing.pistol.a12bac"), Locale.tr_key("activity.controls.heal.teammates.and.activate.resurrection.p.71b411")],
	"heavy": [Locale.tr_key("activity.controls.armored.soldier.26c934"), Locale.tr_key("activity.controls.gatling.32b5d1"), Locale.tr_key("activity.controls.sustained.firepower.unlimited.ammunition.f.f0e693")],
	"technician": [Locale.tr_key("activity.controls.tech.1c6e56"), Locale.tr_key("activity.controls.grenade.launcher.6e3226"), Locale.tr_key("activity.controls.set.up.automatic.defense.for.the.turret.918e87")],
}
const WEAPON_ROLES := {
	"activity_engineer_laser": "engineer", "activity_engineer_builder": "engineer",
	"activity_medic_smg": "medic", "activity_medic_heal_pistol": "medic",
	"activity_heavy_gatling": "heavy", "activity_technician_grenade": "technician",
}
var PHASE_NAMES := {"buildUp": Locale.tr_key("activity.controls.base.defense.dd3920"), "extraction": Locale.tr_key("activity.controls.core.extraction.3cb9aa")}
const STRUCTURE_HP := {"wall": 2000, "wire": 500, "machineGun": 1500, "closeDefenseGun": 2000, "armorPiercingCannon": 2000, "antiAirGun": 1500}
const STRUCTURE_SUPPLY := {"wall": 200, "wire": 100, "machineGun": 600, "closeDefenseGun": 1000, "armorPiercingCannon": 1200, "antiAirGun": 800}
const STOCK_ERRORS := ["unknown_supply_package", "supply_package_destroyed", "supply_store_too_full"]
const PROFESSIONS_ERRORS := ["profession_cooldown", "activity_not_active", "bad_profession"]

var _state: Dictionary = {}
var _player_id := ""
var _role := ""
var _is_guardian := false
var _developer_visible := false
var _page := "service"
var _pending_role := ""
var _pending_until := 0
var _recent_action := ""
var _recent_until := 0

var _shell: PanelContainer
var _title: Label
var _phase: Label
var _close: Button
var _tabs: HBoxContainer
var _notice: Label
var _scroll: ScrollContainer
var _service: VBoxContainer
var _care: VBoxContainer
var _engineering: VBoxContainer
var _technician: VBoxContainer
var _manual_turret_hint: Label
var _guardian: VBoxContainer
var _roles: VBoxContainer
var _developer: VBoxContainer
var _member: Label
var _role_info: Label
var _printer: Label
var _buttons: Dictionary = {}
var _role_buttons: Dictionary = {}
var _status_style: Dictionary = {}
var _tab_buttons: Dictionary = {}

func _ready() -> void:
	name = "ActivityControls"
	process_mode = Node.PROCESS_MODE_ALWAYS
	clip_contents = true
	_shell = PanelContainer.new()
	_shell.add_theme_stylebox_override("panel", _style(Color("#101c2bf5"), Color("#4f8c8b"), 12))
	add_child(_shell)
	_shell.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var content := _column(6)
	_shell.add_child(content)
	var heading := HBoxContainer.new()
	content.add_child(heading)
	_title = _label(Locale.tr_key("activity.controls.spaceship.service.a27780"), 23, TEXT)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(_title)
	_close = _button(Locale.tr_key("activity.controls.close.f.esc.5990d7"), 29)
	_close.custom_minimum_size.x = 108.0
	_close.pressed.connect(hide)
	heading.add_child(_close)
	_phase = _label("", 13, ACCENT)
	content.add_child(_phase)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	content.add_child(_tabs)
	for page: String in ["service", "roles", "developer"]:
		var tab := _button({"service": Locale.tr_key("activity.controls.service.4b8184"), "roles": Locale.tr_key("activity.controls.occupation.cfd2d7"), "developer": Locale.tr_key("activity.controls.development.eb3774")}[page], 30)
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.pressed.connect(_show_page.bind(page))
		_tabs.add_child(tab)
		_tab_buttons[page] = tab
	_notice = _label("", 13, WARNING)
	_notice.hide()
	content.add_child(_notice)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(_scroll)
	var pages := _column(0)
	pages.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	_service = _column(7)
	_guardian = _column(7)
	_roles = _column(7)
	_developer = _column(6)
	for page in [_service, _guardian, _roles, _developer]:
		pages.add_child(page)
	_build_service()
	_build_guardian()
	_build_roles()
	_build_developer()
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)
	_refresh()

func _build_service() -> void:
	_member = _label("", 14, MUTED)
	_service.add_child(_member)
	_add_action(_service, "refill", Locale.tr_key("activity.controls.fully.replenish.class.ammo.3e1e3e"), "activityRefillAmmo")
	_add_action(_service, "supply", Locale.tr_key("activity.controls.collect.supply.packs.8a8b02"), "activityClaimSupply")
	var field := _label(Locale.tr_key("activity.controls.field.fortifications.build.according.to.th.2a3df0"), 13, MUTED)
	_service.add_child(field)
	_engineering = _column(7)
	_service.add_child(_engineering)
	_engineering.add_child(_label(Locale.tr_key("activity.controls.engineer.construction.maintenance.7e00f6"), 16, ACCENT))
	_add_action(_engineering, "repair", Locale.tr_key("activity.controls.repair.the.first.damaged.fortification.4efc9b"), "activityRepair")
	_add_action(_engineering, "dismantle", Locale.tr_key("activity.controls.dismantle.the.first.fortification.67096e"), "activityDismantle")
	_care = _column(7)
	_service.add_child(_care)
	_care.add_child(_label(Locale.tr_key("activity.controls.medic.revival.printing.and.healing.af8789"), 16, ACCENT))
	_printer = _label("", 13, MUTED)
	_care.add_child(_printer)
	_add_action(_care, "queue", Locale.tr_key("activity.controls.add.fallen.teammates.to.the.print.queue.a8491a"), "activityQueuePrint")
	_add_action(_care, "print", Locale.tr_key("activity.controls.turn.on.the.printer.682585"), "activityStartPrint")
	_add_action(_care, "heal", Locale.tr_key("activity.controls.heal.teammates.05ea0f"), "activityMedicHeal")
	_add_action(_care, "burst", Locale.tr_key("activity.controls.brachytherapy.1ef1de"), "activityMedicBurstHeal")
	_technician = _column(7)
	_service.add_child(_technician)
	_technician.add_child(_label(Locale.tr_key("activity.controls.technician.turret.control.bf78b5"), 16, ACCENT))
	_add_action(_technician, "auto", Locale.tr_key("activity.controls.toggle.turret.auto.defense.1b908f"), "activityTurretAuto")
	_manual_turret_hint = _label("", 13, MUTED)
	_technician.add_child(_manual_turret_hint)
	set_interact_key("F")
	_service.move_child(_care, 1)
	_service.move_child(_technician, 2)
	_service.move_child(_engineering, 3)

func set_interact_key(label: String) -> void:
	_close.text = Locale.tr_key("activity.controls.close.esc.a31428") % label
	_manual_turret_hint.text = Locale.tr_key("activity.controls.aim.at.the.completed.turret.and.press.to.e.a0dfe4") % label

func _build_guardian() -> void:
	_guardian.add_child(_label(Locale.tr_key("activity.controls.left.click.to.select.your.monsters.and.rig.fb383e"), 14, MUTED))
	_add_action(_guardian, "dog", Locale.tr_key("activity.controls.robot.dog.pounce.3e9f0e"), "activityDogPounce")
	# Flying fire and stomp currently acquire the cursor at the button and use
	# a fixed range respectively. Their existing shortcuts remain on the dev page.

func _build_roles() -> void:
	_role_info = _label("", 14, MUTED)
	_roles.add_child(_role_info)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 7)
	_roles.add_child(grid)
	for role: String in ROLES:
		var profile: Array = ROLES[role]
		var card := _column(3)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(card)
		var button := _button(profile[0], 38)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(_choose_role.bind(role))
		card.add_child(button)
		_role_buttons[role] = button
		card.add_child(_label("%s\n%s" % [profile[1], profile[2]], 13, MUTED))

func _build_developer() -> void:
	_developer.add_child(_label(Locale.tr_key("activity.controls.development.command.permissions.are.verifi.28b2f9"), 16, WARNING))
	for role: String in ROLES:
		_add_dev(Locale.tr_key("activity.controls.switch.to.now.9da0fb") % ROLES[role][0], "activityDevChooseProfession", {"profession": role})
	_add_dev(Locale.tr_key("activity.controls.unlock.all.fortification.blueprints.9660d6"), "activityDevUnlockBlueprints")
	_add_dev(Locale.tr_key("activity.controls.become.a.guardian.507dfa"), "activityDevSetGuardian", {"enabled": true})
	_add_dev(Locale.tr_key("activity.controls.remove.guardian.c1d256"), "activityDevSetGuardian", {"enabled": false})
	var types := {"wall": Locale.tr_key("activity.controls.fence.d3b112"), "wire": Locale.tr_key("activity.controls.wire.netting.4a0869"), "machineGun": Locale.tr_key("activity.controls.fixed.machine.gun.aeddd8"), "closeDefenseGun": Locale.tr_key("activity.controls.ciws.7da837"), "armorPiercingCannon": Locale.tr_key("activity.controls.armor.piercing.cannon.6266e8"), "antiAirGun": Locale.tr_key("activity.controls.anti.aircraft.gun.bd57d7")}
	for kind: String in types:
		var button := _button(Locale.tr_key("activity.controls.select.blueprint.0a7ed2") % types[kind], 38)
		button.pressed.connect(_choose_dev_blueprint.bind(kind))
		_developer.add_child(button)
	_add_dev(Locale.tr_key("activity.controls.first.construction.blueprint.9296c6"), "activityConstruct")
	_add_dev(Locale.tr_key("activity.controls.repair.the.main.fortification.33e072"), "activityRepair")
	_add_dev(Locale.tr_key("activity.controls.dismantle.the.first.fortification.67096e"), "activityDismantle")
	_add_dev(Locale.tr_key("activity.controls.switch.the.first.turret.to.automatic.d3151f"), "activityTurretAuto")
	_add_dev(Locale.tr_key("activity.controls.the.first.turret.attacks.the.nearest.monst.765f91"), "activityTurretFire")
	_add_dev(Locale.tr_key("activity.controls.use.class.weapon.to.attack.the.nearest.mon.d8437c"), "activityProfessionAttack")
	_add_dev(Locale.tr_key("activity.controls.flying.monster.releases.flames.dbd6cd"), "activityFlyingFire")
	_add_dev(Locale.tr_key("activity.controls.heavy.monster.preset.distance.trample.9faae7"), "activityHeavyStomp")
	_add_dev(Locale.tr_key("activity.controls.inflicts.fixed.damage.on.the.starship.5c86ee"), "activityMonsterDamageShip")
	_add_dev(Locale.tr_key("activity.controls.inflict.fixed.damage.on.the.store.a33a3b"), "activityDamageShop", {"amount": 100})

func set_context(player_id: String, primary: String, weapon: String) -> void:
	var previous := _role
	if player_id != _player_id:
		_role = ""
	_player_id = player_id
	if not _state.is_empty() and str(_state.get("phase", "")) != "freeForAll":
		_role = str(WEAPON_ROLES.get(primary, WEAPON_ROLES.get(weapon, _role)))
	if not _pending_role.is_empty() and _pending_role == _role:
		_pending_role = ""
		_show_notice(Locale.tr_key("activity.controls.has.been.selected.and.the.class.equipment.735969") % ROLES[_role][0], ACCENT)
	if previous != _role or _is_guardian != _assigned_guardian():
		_is_guardian = _assigned_guardian()
		_refresh()

func show_state(state: Dictionary) -> void:
	var previous_phase := str(_state.get("phase", ""))
	_state = state
	var phase := str(_state.get("phase", ""))
	if state.is_empty() or phase == "freeForAll":
		reset_session()
		return
	_is_guardian = _assigned_guardian()
	if previous_phase != phase or visible:
		_refresh()

func reset_session() -> void:
	hide()
	_state = {}
	_role = ""
	_is_guardian = false
	_page = "service"
	_pending_role = ""
	_recent_action = ""
	set_process(false)
	_notice.hide()

func open(initial_roles := false, guardian := false) -> void:
	_is_guardian = guardian or _assigned_guardian()
	_page = "roles" if initial_roles and not _is_guardian else "service"
	_refresh()
	_scroll.scroll_vertical = 0
	show()
	_focus_page()

func set_developer_visible(value: bool) -> void:
	_developer_visible = value
	if not value and _page == "developer":
		_show_page("service")
	else:
		_refresh()

func fit(screen: Vector2, diagnostics := false) -> void:
	var width := minf(470 if screen.x >= 900.0 else 406, maxf(1.0, screen.x - 24.0))
	var height := minf(480.0, screen.y * 0.75)
	var compact := screen.y < 680.0
	var top := 52.0 if compact else 166.0
	if diagnostics and screen.y >= 490.0:
		top = 178.0 if compact else 294.0
	var bottom := 12.0 if screen.y < 490.0 or diagnostics else 112.0
	height = minf(height, screen.y - top - bottom)
	position = Vector2(screen.x - width - 12.0 if compact else 16.0, top)
	size = Vector2(width, height)

func show_action_error(code: String, detail: String) -> void:
	if not visible:
		return
	if not _pending_role.is_empty() and code in PROFESSIONS_ERRORS:
		_pending_role = ""
		var message := Locale.tr_key("activity.controls.the.class.change.is.still.on.cooldown.plea.5ac418") if code == "profession_cooldown" else detail
		_show_notice(message, WARNING)
		_refresh()
		return
	if Time.get_ticks_msec() > _recent_until:
		return
	var related: Array = {
		"activityRefillAmmo": ["insufficient_supply", "ship_service_required", "heavy_ammo_unlimited", "profession_required"],
		"activityClaimSupply": STOCK_ERRORS,
		"activityQueuePrint": ["printer_locked", "print_ineligible", "already_printing", "print_requires_dead"],
		"activityStartPrint": ["medic_required", "printer_busy", "printer_empty"],
		"activityMedicHeal": ["medic_required", "healing_locked"],
		"activityMedicBurstHeal": ["medic_required", "healing_locked", "burst_heal_cooldown"],
		"activityTurretAuto": ["technician_required", "turret_required", "unknown_structure"],
		"activityRepair": ["construction_locked", "repair_not_needed", "structure_destroyed", "unknown_structure"],
		"activityDismantle": ["engineer_required", "structure_empty", "unknown_structure"],
		"activityDogPounce": ["guardian_required", "monsters_not_active", "bad_target"],
	}.get(_recent_action, [])
	if code in related:
		_recent_action = ""
		_show_notice(detail, WARNING)

func _show_page(page: String) -> void:
	if page == "developer" and not _developer_visible:
		return
	_page = page
	_refresh()
	_scroll.scroll_vertical = 0
	if visible:
		_focus_page()

func _refresh() -> void:
	var profile: Array = ROLES.get(_role, [])
	if _is_guardian and _page == "roles":
		_page = "service"
	_title.text = Locale.tr_key("activity.controls.guardian.command.2c04b6") if _is_guardian else Locale.tr_key("activity.controls.spaceship.service.a27780")
	_phase.text = str(PHASE_NAMES.get(_state.get("phase", ""), Locale.tr_key("activity.controls.activity.preparation.5a4f27")))
	if _state.has("supply"):
		_phase.text += Locale.tr_key("activity.controls.replenish.74a032") % int(_state.supply)
	_service.visible = _page == "service" and not _is_guardian
	_guardian.visible = _page == "service" and _is_guardian
	_roles.visible = _page == "roles" and not _is_guardian
	_developer.visible = _page == "developer" and _developer_visible
	_tab_buttons["roles"].visible = not _is_guardian
	_tab_buttons["developer"].visible = _developer_visible
	for page: String in _tab_buttons:
		_mark_selected(_tab_buttons[page], page == _page)
	_member.text = Locale.tr_key("activity.controls.current.occupation.26adf2") % profile[0] if not profile.is_empty() else Locale.tr_key("activity.controls.please.select.a.profession.to.receive.the.2e1037")
	_role_info.text = Locale.tr_key("activity.controls.use.professional.equipment.in.the.activity.247866")
	var construction := _construction_allowed()
	for role: String in _role_buttons:
		var button: Button = _role_buttons[role]
		button.text = Locale.tr_key("activity.controls.current.86f312") % ROLES[role][0] if role == _role else ROLES[role][0]
		button.disabled = role == _role or not construction or not _pending_role.is_empty()
		button.tooltip_text = Locale.tr_key("activity.controls.occupation.cannot.be.changed.at.this.stage.327d4a") if not construction else ""
		_mark_selected(button, role == _role)
		button.add_theme_stylebox_override("disabled", _status_style["selected"] if role == _role else _status_style["disabled"])
	if _page == "roles" and not construction:
		_role_info.text = Locale.tr_key("activity.controls.classes.cannot.be.changed.at.this.stage.pe.22419a")
	var packages: Array = _state.get("supplyPackages", [])
	var supply_reason := Locale.tr_key("activity.controls.waiting.for.supply.airdrop.b2058a") if packages.is_empty() else ""
	_set_button("supply", Locale.tr_key("activity.controls.collect.supply.packs.8a8b02"), supply_reason)
	var refill_reason := Locale.tr_key("activity.controls.please.select.a.profession.first.84ef2e") if _role.is_empty() else ""
	if _role == "heavy":
		refill_reason = Locale.tr_key("activity.controls.unlimited.ammunition.for.the.armored.soldi.9cc417")
	if _state.has("supply") and int(_state.supply) == 0 and refill_reason.is_empty():
		refill_reason = Locale.tr_key("activity.controls.insufficient.starship.supplies.b14203")
	_set_button("refill", Locale.tr_key("activity.controls.fully.replenish.class.ammo.3e1e3e"), refill_reason)
	_care.visible = _role == "medic"
	_engineering.visible = _role == "engineer"
	_technician.visible = _role == "technician"
	_member.visible = not (_care.visible or _engineering.visible or _technician.visible)
	if _engineering.visible:
		var repair_reason := Locale.tr_key("activity.controls.cannot.be.repaired.at.this.stage.75c128") if not construction else ""
		if repair_reason.is_empty() and _first_structure("activityRepair").is_empty():
			repair_reason = Locale.tr_key("activity.controls.no.structures.in.need.of.repair.e7498e")
		if repair_reason.is_empty() and _state.has("supply") and int(_state.supply) == 0:
			repair_reason = Locale.tr_key("activity.controls.insufficient.starship.supplies.b14203")
		_set_button("repair", Locale.tr_key("activity.controls.repair.the.first.damaged.fortification.4efc9b"), repair_reason)
		_set_button("dismantle", Locale.tr_key("activity.controls.dismantle.the.first.fortification.67096e"), Locale.tr_key("activity.controls.no.buildings.to.dismantle.79b923") if _first_structure("activityDismantle").is_empty() else "")
	if _care.visible:
		_refresh_printer(construction)
	if _technician.visible:
		var turret := _automatic_turret()
		var mode := Locale.tr_key("activity.controls.disable.turret.auto.defense.d41045") if bool(turret.get("automated", false)) else Locale.tr_key("activity.controls.enable.automatic.turret.defense.2c8d45")
		_set_button("auto", mode, Locale.tr_key("activity.controls.waiting.for.the.fixed.machine.gun.or.close.4e54a6") if turret.is_empty() else "")
	var has_dog := false
	if _is_guardian:
		for monster: Dictionary in _state.get("monsters", []):
			if str(monster.get("ownerId", "")) == _player_id and str(monster.get("kind", "")) == "dog" and int(monster.get("hp", 0)) > 0:
				has_dog = true
				break
		_set_button("dog", Locale.tr_key("activity.controls.robot.dog.pounce.3e9f0e"), Locale.tr_key("activity.controls.no.robotic.dogs.available.at.this.time.1d2344") if not has_dog else "")
	if visible:
		_rebuild_focus()

func _refresh_printer(construction: bool) -> void:
	var printer: Dictionary = _state.get("printer", {})
	var queue: Array = printer.get("queue", [])
	var batch: Array = printer.get("batch", [])
	var now := int(_state.get("elapsedMs", 0))
	var printing := int(printer.get("completesAtMs", 0)) > now
	var cooldown := int(printer.get("cooldownUntilMs", 0)) > now
	var print_reason := ""
	_printer.text = Locale.tr_key("activity.controls.waiting.for.people.ec8ab6") % queue.size()
	if printing:
		_printer.text += Locale.tr_key("activity.controls.people.are.printing.a4f695") % batch.size()
		print_reason = Locale.tr_key("activity.controls.printing.2ff1b0")
	elif cooldown:
		_printer.text += Locale.tr_key("activity.controls.printer.cooling.down.eecabd")
		print_reason = Locale.tr_key("activity.controls.printer.cooling.down.f795ee")
	elif queue.is_empty():
		print_reason = Locale.tr_key("activity.controls.no.teammates.waiting.to.print.430290")
	var lock_reason := Locale.tr_key("activity.controls.not.available.at.this.stage.9eacdf") if not construction else ""
	_set_button("queue", Locale.tr_key("activity.controls.add.to.print.queue.7b2889"), lock_reason)
	_set_button("print", Locale.tr_key("activity.controls.turn.on.the.printer.682585"), print_reason)
	_set_button("heal", Locale.tr_key("activity.controls.heal.injured.teammates.bb8096"), lock_reason)
	_set_button("burst", Locale.tr_key("activity.controls.brachytherapy.1ef1de"), lock_reason)

func _choose_role(role: String) -> void:
	if not visible or _page != "roles" or _is_guardian or role == _role or not _construction_allowed() or not _pending_role.is_empty():
		return
	# No per-player role timestamp is in ActivityView. Only an equipment
	# snapshot can confirm a new role; the server can reject it with cooldown.
	_pending_role = role
	_pending_until = Time.get_ticks_msec() + 3500
	_show_notice(Locale.tr_key("activity.controls.confirming.profession.609deb") % ROLES[role][0], ACCENT)
	_refresh()
	set_process(true)
	action_requested.emit("activityChooseProfession", {"profession": role})

func _process(_delta: float) -> void:
	if _pending_role.is_empty():
		set_process(false)
	elif Time.get_ticks_msec() >= _pending_until:
		_pending_role = ""
		_show_notice(Locale.tr_key("activity.controls.occupation.confirmation.not.received.pleas.0eb45a"), WARNING)
		_refresh()
		set_process(false)

func _request(action: String, payload: Dictionary, development := false) -> void:
	if not visible or (development and (_page != "developer" or not _developer_visible)):
		return
	var body := payload
	match action:
		"activityClaimSupply":
			var packages: Array = _state.get("supplyPackages", [])
			if packages.is_empty():
				return
			body = {"packageId": int(packages[0].get("id", 0))}
		"activityTurretAuto":
			var turret := _automatic_turret()
			if turret.is_empty():
				return
			body = {"structureId": int(turret.get("id", 0)), "enabled": not bool(turret.get("automated", false))}
		"activityConstruct", "activityRepair", "activityDismantle":
			var structure := _first_structure(action, development)
			if structure.is_empty():
				return
			body = {"structureId": int(structure.get("id", 0))}
			if action == "activityConstruct":
				body["amount"] = 20
	_recent_action = action
	_recent_until = Time.get_ticks_msec() + 2500
	_notice.hide()
	action_requested.emit(action, body)

func _choose_dev_blueprint(kind: String) -> void:
	if visible and _page == "developer" and _developer_visible:
		blueprint_selected.emit(kind)

func _assigned_guardian() -> bool:
	for guardian: Dictionary in _state.get("guardians", []):
		if not _player_id.is_empty() and str(guardian.get("playerId", "")) == _player_id:
			return true
	return false

func _construction_allowed() -> bool:
	return bool(_state.get("constructionAllowed", str(_state.get("phase", "")) in PHASE_NAMES))

func _automatic_turret() -> Dictionary:
	for structure: Dictionary in _state.get("structures", []):
		if str(structure.get("kind", "")) in ["machineGun", "closeDefenseGun"] and bool(structure.get("complete", false)):
			return structure
	return {}

func _first_structure(action: String, development := false) -> Dictionary:
	for structure: Dictionary in _state.get("structures", []):
		var complete := bool(structure.get("complete", false))
		var hp := int(structure.get("hp", 0))
		if action == "activityConstruct" and not complete:
			return structure
		if hp <= 0 or action == "activityConstruct":
			continue
		if development:
			return structure
		var supplied := int(structure.get("supplied", 0))
		if action == "activityDismantle" and supplied > 0:
			return structure
		var kind := str(structure.get("kind", ""))
		var max_hp := int(STRUCTURE_HP.get(kind, hp)) if complete else 200
		if action == "activityRepair" and hp < max_hp and supplied < int(STRUCTURE_SUPPLY.get(kind, supplied)):
			return structure
	return {}

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null and is_ancestor_of(owner):
			owner.release_focus()
		_notice.hide()
		_recent_action = ""
	elif _pending_role.is_empty():
		_notice.hide()

func _focus_page() -> void:
	_rebuild_focus()
	var tab: Button = _tab_buttons[_page]
	(tab if tab.is_visible_in_tree() else _close).grab_focus()

func _rebuild_focus() -> void:
	var buttons: Array[Button] = []
	_collect_focus(self, buttons)
	for index in buttons.size():
		var button := buttons[index]
		var previous := button.get_path_to(buttons[posmod(index - 1, buttons.size())])
		var next := button.get_path_to(buttons[(index + 1) % buttons.size()])
		button.focus_previous = previous
		button.focus_next = next
		button.focus_neighbor_top = previous
		button.focus_neighbor_bottom = next
		button.focus_neighbor_left = previous
		button.focus_neighbor_right = next

func _collect_focus(node: Control, buttons: Array[Button]) -> void:
	if not node.is_visible_in_tree():
		return
	if node is Button and not node.disabled:
		buttons.append(node)
	for child in node.get_children():
		if child is Control:
			_collect_focus(child, buttons)

func _add_action(parent: VBoxContainer, id: String, caption: String, action: String) -> void:
	var row := _column(2)
	row.name = id.capitalize().replace(" ", "")
	parent.add_child(row)
	var button := _button(caption, 42)
	button.pressed.connect(_public_action.bind(button, action))
	row.add_child(button)
	var reason := _label("", 13, MUTED)
	row.add_child(reason)
	_buttons[id] = [button, reason]

func _public_action(button: Button, action: String) -> void:
	if button.is_visible_in_tree() and not button.disabled:
		_request(action, {})

func _add_dev(caption: String, action: String, payload: Dictionary = {}) -> void:
	var button := _button(caption, 38)
	button.pressed.connect(_request.bind(action, payload, true))
	_developer.add_child(button)

func _set_button(id: String, caption: String, reason: String) -> void:
	var pair: Array = _buttons[id]
	var button: Button = pair[0]
	var reason_label: Label = pair[1]
	button.text = caption
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	reason_label.visible = not reason.is_empty()
	reason_label.text = reason

func _show_notice(message: String, color: Color) -> void:
	_notice.text = message
	_notice.add_theme_color_override("font_color", color)
	_notice.show()

func _mark_selected(button: Button, selected: bool) -> void:
	if selected:
		button.add_theme_stylebox_override("normal", _status_style["selected"])
	else:
		button.add_theme_stylebox_override("normal", _status_style["normal"])

func _button(caption: String, height: int) -> Button:
	if _status_style.is_empty():
		_status_style = {
			"normal": _style(Color("#1c3243"), Color("#3c576a"), 8),
			"selected": _style(Color("#164747"), ACCENT, 8, 2),
			"hover": _style(Color("#244b56"), ACCENT, 8),
			"pressed": _style(Color("#155057"), ACCENT, 8, 2),
			"disabled": _style(Color("#182734"), Color("#344957"), 8),
			"focus": _style(Color.TRANSPARENT, Color("#f0ca85"), 8, 2),
		}
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = height
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_disabled_color", MUTED)
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, _status_style[state])
	return button

func _style(fill: Color, edge: Color, margin: float, border := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(border)
	box.set_corner_radius_all(4)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, margin)
	return box

func _label(caption: String, size_px: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)
	return label

func _column(gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	return column
