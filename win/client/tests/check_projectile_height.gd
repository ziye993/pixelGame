extends SceneTree

const Combat := preload("res://prediction/local_combat.gd")
const View := preload("res://presentation/temporary_view.gd")
const SIZE := 16
var terrain := "0".repeat(SIZE*SIZE)
var view: TemporaryView

func _init() -> void:
	call_deferred("run")

func shoot(height: float,pitch: float,cells: Array,actors := {}) -> Dictionary:
	var combat := Combat.new()
	combat.sync_shots([{"id":"test","clientLaunch":[2.5,6.5,10],"vx":63,"vy":0,
		"damage":40,"attackerScale":1,"flight":[height,pitch]}])
	var reports := combat.step(.25,terrain,Vector2i(SIZE,SIZE),actors,cells,[],"shooter",view)
	return reports[0]

func run() -> void:
	view = View.new()
	root.add_child(view)
	view.build()
	view.show_map(SIZE,SIZE,terrain)
	for kind in ["crate","grass","brick","tree","iron"]:
		var cells := [{"kind":kind,"hp":3,"x":5,"y":6}]
		view.show_cells(cells)
		var height := view.obstacle_top(Vector2i(5,6))
		var eye := 1.5
		var aim := atan2(height*.5-eye,3)
		var direct := shoot(eye,aim,cells)
		var over := shoot(height+.05,0,cells)
		var sky := shoot(eye,1.25,cells)
		if direct.get("cell") != [5,6] or over.has("cell") or sky.has("cell"):
			push_error("bad height intersection for %s: %s / %s / %s"%[kind,direct,over,sky])
			quit(1)
			return
	view.show_cells([])
	var actors := {"player":{"hp":100,"x":5.5,"y":6.5,"elevation":2.0}}
	if shoot(1.0,0,[],actors).has("target") or shoot(2.5,0,[],actors).get("target") != "player" or shoot(1.5,1.3,[],actors).has("target"):
		quit(1)
		return
	print("PROJECTILE_HEIGHT_OK")
	quit()
