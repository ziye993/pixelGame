extends SceneTree

const Placement := preload("res://presentation/build_placement.gd")

func _init() -> void:
	var area := Rect2(0,0,10,10)
	var floor_surface := {"rect":area, "top":0.0}
	var neighbor := {"rect":Rect2(1,1,1,1),"base":0.5,"top":1.5,"level":0,"id":1}
	var mouse := Vector2(2.62,1.56)
	var snapped := Placement.solve(mouse,1,[floor_surface],[neighbor],true,area)
	var free := Placement.solve(mouse,1,[floor_surface],[neighbor],false,area)
	neighbor.base = 0.501
	var high := Placement.solve(mouse,1,[floor_surface],[neighbor],true,area)
	var ledge := {"rect":Rect2(1,0,0.01,3),"top":0.501}
	var uneven := Placement.solve(Vector2(1,1),1,[floor_surface,ledge],[],false,area)
	var unsupported := Placement.solve(Vector2(1,1),1,[ledge],[],false,area)
	if not snapped.valid or not snapped.attached or snapped.origin != Vector2(2,1) or snapped.pads != [[0,0,1000,1000,500]] or high.valid or uneven.valid or unsupported.valid or not free.valid or free.attached or not free.origin.is_equal_approx(mouse-Vector2.ONE*0.5):
		push_error("Free placement, snapping, support coverage or half-tile cutoff failed")
		quit(1)
		return
	print("BUILD_PLACEMENT_OK")
	quit()
