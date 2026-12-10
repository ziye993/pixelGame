extends SceneTree

## Top-down is the third official perspective. Its contract:
## - F5 keeps the established first <-> shoulder toggle; F6 enters top-down
##   and leaves it back to the view it came from.
## - The rendered camera leans back top_down_tilt_deg from straight down (a slightly angled
##   overhead, not isometric), toward screen-up = world +Z, stays exactly TOP_DOWN_HEIGHT
##   above the focus and keeps the focus (player plus look-ahead) at the screen centre.
## - The body faces the cursor, and the aim ray points the same way.
## - Leaving top-down restores the street-level fog and the shoulder camera.

func _initialize() -> void:
	call_deferred("run")

func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false

## Loot: the cursor targets a nearby box through the same aimed_loot() that
## first person and the shoulder view use (same prompt, same F, same panel);
## a cursor off the box targets nothing.
func _check_loot_target(view) -> bool:
	var spot: Vector3 = view.marker.global_position + Vector3(1.2, 0, -0.8)
	view.show_drops({"box-7": spot})
	await process_frame
	var nearby := {"box-7": {}}
	var box: Vector3 = view._drops["box-7"].global_position
	view._top_down_cursor = view._render_camera.unproject_position(box)
	if view.aimed_loot(nearby) != "box-7":
		return _fail("Top-down cursor on a nearby box did not target it")
	view._top_down_cursor = view._render_camera.unproject_position(box + Vector3(3, 0, 3))
	if not view.aimed_loot(nearby).is_empty():
		return _fail("Top-down cursor off the box still targeted it")
	view.show_drops({})
	await process_frame
	return true

## Rings: every other player and live monster wears one in top-down, coloured
## by the same side rule as health bars; hostiles carry threat ticks; nothing
## is drawn outside top-down.
func _check_rings(view) -> bool:
	view.show_actors({"rival": Vector3(12.5, 0, 12.5)}, view.marker.position, 100)
	var scene := {"phase": "freeForAll", "monsters": [
		{"id": 7, "kind": "heavy", "x": 8, "y": 13, "hp": 100},
		{"id": 8, "kind": "dog", "x": 6, "y": 6, "hp": 0},
	]}
	view.show_activity(scene)
	view.set_health_roster("me", 100, {"rival": {"hp": 80}}, scene)
	view.toggle_top_down()
	for frame in 3:
		await process_frame
	var targets: Array = view.top_down_ring_targets()
	var by_id := {}
	for entry in targets:
		by_id[str(entry.id)] = entry
	if not by_id.has("rival") or not by_id.has("monster-7"):
		return _fail("Top-down rings missing for a player or monster: %s" % by_id.keys())
	if by_id.has("monster-8"):
		return _fail("A dead monster still wears a top-down ring")
	if not by_id.rival.hostile or by_id.rival.color != view.BAR_ENEMY:
		return _fail("In free-for-all another player must ring as hostile")
	if float(by_id["monster-7"].radius) <= float(by_id.rival.radius):
		return _fail("A heavy monster's ring must be wider than a player's")
	if absf(float(by_id["monster-7"].at.y) - 0.03) > 0.01:
		return _fail("Monster ring must sit on the ground")
	var ring_root: Node3D = view._top_down_ring_root
	if not is_instance_valid(ring_root) or not ring_root.visible or ring_root.get_child_count() != 2:
		return _fail("Top-down ring nodes were not built (%s)" % (ring_root.get_child_count() if is_instance_valid(ring_root) else -1))
	# In an activity, a non-guardian viewer sees other non-guardians as allies.
	scene.phase = "defense"
	view.set_health_roster("me", 100, {"rival": {"hp": 80}}, scene)
	for entry in view.top_down_ring_targets():
		if str(entry.id) == "rival" and (entry.hostile or entry.color != view.BAR_BLUE):
			return _fail("An activity teammate must ring blue and non-hostile")
	scene.phase = "globalCeasefire"
	view.set_health_roster("me", 100, {"rival": {"hp": 80}}, scene)
	for entry in view.top_down_ring_targets():
		if entry.hostile:
			return _fail("Nothing may ring hostile during a ceasefire: %s" % entry.id)
	view.toggle_top_down()
	await process_frame
	if ring_root.visible:
		return _fail("Top-down rings must hide outside the top-down view")
	return true

## HUD preset: compact screen-aligned minimap, compass strip off, facing
## bearing in compass terms (0 = north = -Z).
func _check_hud_preset(view) -> bool:
	var PlayerHud = load("res://ui/player_hud.gd")
	var screen := Vector2(1600, 900)
	if PlayerHud.minimap_rect(screen, true).size.x >= PlayerHud.minimap_rect(screen).size.x:
		return _fail("Top-down minimap must be more compact than the standard one")
	if PlayerHud.role_card_rect(screen, true, true).position.y >= PlayerHud.role_card_rect(screen, true).position.y:
		return _fail("Profession card must move up under the compact minimap")
	var minimap = load("res://ui/activity_minimap.gd").new()
	minimap._map_size = Vector2i(100, 100)
	var rect := Rect2(0, 0, 100, 100)
	if minimap._to_map(Vector2(0, 0), rect) != Vector2(0, 0):
		return _fail("Standard minimap must stay north-up")
	minimap.screen_flip = true
	# Top-down screen: world +Z up, +X left -> tile (0,0) sits bottom-right.
	if minimap._to_map(Vector2(0, 0), rect) != Vector2(100, 100):
		return _fail("Top-down minimap must turn to match the screen")
	minimap.free()
	var compass = load("res://ui/compass.gd").new()
	compass.set_top_down(true)
	if not compass.top_down:
		return _fail("Compass did not take the top-down preset")
	compass.free()
	view.first_person_yaw = 0.0
	if absf(view.facing_bearing() - 180.0) > 0.01:
		return _fail("Facing +Z must read as bearing 180 (south): %s" % view.facing_bearing())
	view.first_person_yaw = PI
	if absf(view.facing_bearing()) > 0.01 and absf(view.facing_bearing() - 360.0) > 0.01:
		return _fail("Facing -Z must read as bearing 0 (north): %s" % view.facing_bearing())
	return true

## A tree crown over another player (not only over the local one) turns
## see-through in top-down, and turns solid again once nobody is under it or
## the view leaves top-down.
func _check_canopy_fade(view) -> bool:
	view.show_cells([{"x": 14, "y": 10, "kind": "tree"}])
	var tree: Node3D = view._cells["14,10"]
	view.show_actors({"rival": Vector3(14.5, 0, 11.0)}, view.marker.position, 200)
	view.toggle_top_down()
	if not view.top_down_view:
		view.toggle_top_down()
	for frame in 3:
		await process_frame
	if not view._faded_canopies.has(tree):
		return _fail("A crown over another player did not fade in top-down")
	var geometry := tree.find_children("*", "GeometryInstance3D", true, false)
	if geometry.is_empty() or (geometry[0] as GeometryInstance3D).transparency < 0.5:
		return _fail("Faded crown geometry is not see-through")
	view.show_actors({"rival": Vector3(2.5, 0, 2.5)}, view.marker.position, 300)
	for frame in 3:
		await process_frame
	if view._faded_canopies.has(tree) or (geometry[0] as GeometryInstance3D).transparency > 0.01:
		return _fail("Crown stayed faded after the player left")
	view.show_actors({"rival": Vector3(14.5, 0, 11.0)}, view.marker.position, 400)
	for frame in 3:
		await process_frame
	view.toggle_top_down()
	await process_frame
	if (geometry[0] as GeometryInstance3D).transparency > 0.01:
		return _fail("Crown stayed faded after leaving top-down")
	return true

func run():
	root.size = Vector2i(1280, 720)
	var view = load("res://presentation/temporary_view.gd").new()
	root.add_child(view)
	view.build()
	view.show_map(20, 20, "0".repeat(400))
	view.place(Vector3(10.5, 0, 10.5))
	view.set_first_person(true)
	if view.third_person_view or view.top_down_view:
		return _fail("Spawned in first person but a follow mode was active")
	view.toggle_follow_view()
	if not view.third_person_view or view.top_down_view:
		return _fail("F5 from first person must enter the shoulder view")
	view.toggle_follow_view()
	if view.third_person_view or view.top_down_view:
		return _fail("F5 from the shoulder view must return to first person")
	view.toggle_top_down()
	if not view.top_down_view or not view.third_person_view:
		return _fail("F6 must enter top-down (on the third-person pipeline)")
	for frame in 4:
		await process_frame
	var camera: Camera3D = view._render_camera
	var forward := -camera.global_basis.z.normalized()
	var tilt := deg_to_rad(view.top_down_tilt_deg)
	if view.top_down_tilt_deg < 10.0 or view.top_down_tilt_deg > 35.0:
		return _fail("Top-down tilt %.1f is not a slight lean (10-35 degrees)" % view.top_down_tilt_deg)
	if forward.distance_to(Vector3(0.0, -cos(tilt), sin(tilt))) > 0.0001:
		return _fail("Top-down camera is not leaned back %.1f degrees toward +Z: %s" % [view.top_down_tilt_deg, forward])
	if camera.global_basis.y.z < 0.5:
		return _fail("Top-down screen-up is not world +Z: %s" % camera.global_basis.y)
	var focus: Vector3 = view.marker.global_position + view._top_down_lead
	var above: Vector3 = camera.global_position - focus
	if absf(above.y - view.TOP_DOWN_HEIGHT) > 0.001:
		return _fail("Top-down camera height %.3f changed from TOP_DOWN_HEIGHT %.1f" % [above.y, view.TOP_DOWN_HEIGHT])
	var centre: Vector2 = camera.unproject_position(focus)
	if centre.distance_to(Vector2(root.size) * 0.5) > 2.0:
		return _fail("Top-down focus is off the screen centre: %s" % centre)
	if not is_equal_approx(view._environment.fog_density, view.TOP_DOWN_FOG_DENSITY):
		return _fail("Top-down kept the street-level fog")
	# Push the cursor to the right edge: the body and aim must turn screen-right,
	# which is world -X from this camera.
	view.look_first_person(Vector2(500, 0))
	for frame in 30:
		await process_frame
	var facing := Vector2(sin(view.first_person_yaw), cos(view.first_person_yaw))
	if facing.x > -0.7:
		return _fail("Body did not turn toward a cursor on the right: yaw=%s" % view.first_person_yaw)
	var aim: Dictionary = view.shot_solution()
	var aim_dir := Vector2(cos(float(aim.aim)), sin(float(aim.aim)))
	if aim_dir.dot(facing) < 0.95:
		return _fail("Shot direction %s disagrees with facing %s" % [aim_dir, facing])
	var reticle: Vector2 = view.reticle_position(Vector2(640, 360))
	if reticle.x < 900:
		return _fail("Reticle did not follow the top-down cursor: %s" % reticle)
	if not await _check_loot_target(view):
		return
	view.toggle_top_down()
	if view.top_down_view or view.third_person_view:
		return _fail("F6 out of top-down must return to the first-person view it came from")
	if not is_equal_approx(view._environment.fog_density, view.WORLD_FOG_DENSITY):
		return _fail("Leaving top-down did not restore the world fog")
	# Respawning straight into top-down (preference kept across deaths).
	view.set_first_person(false)
	view.set_first_person(true, true, true)
	if not view.top_down_view:
		return _fail("Respawn did not restore the top-down preference")
	view.toggle_follow_view()
	if view.top_down_view or view.third_person_view:
		return _fail("F5 from top-down must drop to first person")
	view.toggle_follow_view()
	view.toggle_top_down()
	view.toggle_top_down()
	if view.top_down_view or not view.third_person_view:
		return _fail("F6 out of top-down must return to the shoulder view it came from")
	if not await _check_rings(view):
		return
	if not _check_hud_preset(view):
		return
	if not await _check_canopy_fade(view):
		return
	print("TOP_DOWN_VIEW_OK")
	quit(0)
