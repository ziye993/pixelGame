extends SceneTree

const ShopScript := preload("res://ui/shop_panel.gd")
const CATALOG := [
	{"id":"buy_pistol","price":12,"effect":"weapon","weapon":"pistol","amount":0,"merchant":0},
	{"id":"ammo_pistol","price":3,"effect":"ammo","weapon":"pistol","amount":40,"merchant":0},
	{"id":"craft_pie","price":1,"effect":"craft","weapon":"pie","amount":0,"merchant":3},
	{"id":"craft_wine","price":1,"effect":"craft","weapon":"wine","amount":0,"merchant":3},
]
const WEAPON_ROW := {"near":0,"primary":"","secondary":"","apple":1,"grass":2,"wood":0}
const FOOD_ROW := {"near":3,"primary":"","secondary":"","apple":1,"grass":2,"wood":0}

var _purchases: Array[String] = []
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Locale.set_locale("en-US")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	root.add_child(viewport)
	var panel := ShopScript.new()
	viewport.add_child(panel)
	panel.build()
	panel.set_catalog(CATALOG)
	panel.purchase_requested.connect(func(id: String) -> void: _purchases.append(id))

	panel.show_state(true, WEAPON_ROW, 15)
	panel.toggle_counter()
	_check(panel.visible and not panel._rows.buy_pistol.buy.disabled, "A valid offer was unavailable.")
	_check(panel._rows.ammo_pistol.buy.disabled, "Ammo was allowed without an owned weapon.")
	panel._request("buy_pistol")
	panel._request("buy_pistol")
	_check(_purchases == ["buy_pistol"] and panel._rows.buy_pistol.buy.disabled, "Pending purchase submitted twice.")
	_check(not panel.receipt("ammo_pistol") and not panel.failure("move_blocked"), "Unrelated reply consumed the pending purchase.")
	_check(not panel.failure("not_enough_materials"), "Craft-only rejection consumed a weapon purchase.")

	panel.toggle_counter()
	panel.show_state(false, {}, 0)
	panel.show_state(true, FOOD_ROW, 15)
	panel.toggle_counter()
	panel._request("craft_pie")
	_check(_purchases.size() == 1 and panel._rows.craft_pie.buy.disabled, "Leaving the first counter released an outstanding request.")
	panel._mark_slow()
	_check(panel._rows.craft_pie.buy.disabled, "A local wait unlocked an unresolved transaction.")
	_check(panel.receipt("buy_pistol") and panel._feedback_head.text == "Choose Commodity", "Old receipt leaked into the new counter.")
	_check(not panel.receipt("buy_pistol"), "An already consumed receipt was accepted again.")

	panel._request("craft_pie")
	_check(panel.receipt_notice("craft_pie") == "Apple Pie has been crafted", "Craft receipt uses purchase wording.")
	_check(panel.receipt("craft_pie") and panel._feedback_head.text == "Success", "Matched craft receipt did not confirm.")
	panel._request("craft_wine")
	_check(panel.failure("not_enough_materials") and panel._feedback_head.text == "Transaction incomplete", "Shop rejection did not clear the pending state.")
	panel.show_state(true, {"near":3,"apple":1,"grass":0,"wood":0}, 15)
	_check(panel._rows.craft_pie.buy.disabled and not panel._rows.craft_wine.buy.disabled, "Recipe availability did not use the actual materials.")
	panel._request("craft_wine")
	panel.reset_transactions()
	_check(not panel.receipt("craft_wine") and not panel._rows.craft_wine.buy.disabled, "A world reset retained a pending transaction.")
	await process_frame
	await process_frame
	_check(Rect2(Vector2.ZERO, Vector2(viewport.size)).encloses(panel.get_global_rect()), "Shop panel did not fit 960×540.")

	if _failures == 0:
		print("SHOP_PANEL_CHECK_OK")
	quit(0 if _failures == 0 else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
