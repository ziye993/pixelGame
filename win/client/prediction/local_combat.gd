extends RefCounted

const MELEE_REACH := 1.5
const MELEE_HALF_ANGLE := 0.9
const BREAKABLE := ["brick", "crate", "tree", "grass", "iron"]
const CELL_MATERIALS := {"brick": "stone", "crate": "wood", "tree": "wood", "grass": "ground", "iron": "metal"}
const RECENT_RESOLVED_LIMIT := 128
## Shot pattern per firearm: [spread_deg, pellets, fan_deg]. Mirrors the server's
## weapon table (server/src/slice.rs weapon_by_id; tests/check_barrel_shots.gd
## keeps the two equal). Under Client-Trusted Architecture the client computes
## every pellet's launch direction around the barrel and sends it in
## clientAttack.shots; the server uses them as sent.
const SHOT_PATTERN := {
	"pistol": [0.0, 1, 0.0], "rifle": [0.0, 1, 0.0], "smg": [10.0, 1, 0.0],
	"sniper": [0.0, 1, 0.0], "slug_shotgun": [0.0, 1, 0.0], "shotgun": [0.0, 6, 60.0],
	"activity_medic_smg": [2.0, 1, 0.0], "activity_heavy_gatling": [2.0, 1, 0.0],
	"activity_technician_grenade": [0.0, 1, 0.0], "activity_engineer_laser": [2.0, 1, 0.0],
	"activity_medic_heal_pistol": [1.0, 1, 0.0],
}
## A multi-pellet fan is a flattened cone: its height is this share of one
## pellet's sector (a 60 deg, 6 pellet fan is +-2.5 deg tall), so the pattern
## keeps its tested horizontal coverage while no pellet lies exactly in a plane.
const FAN_HEIGHT_SHARE := 0.25

## Launch direction of every pellet, all centred on the barrel axis (never on
## the aim point). A single pellet with spread_deg lands uniformly in a disc of
## that angular radius around the barrel; a fan splits fan_deg into equal
## sectors across the gun's own horizontal (barrel x up), one pellet per sector.
static func pellet_directions(barrel: Vector3, weapon: String, rng: RandomNumberGenerator) -> Array[Vector3]:
	var axis := barrel.normalized()
	var pattern: Array = SHOT_PATTERN.get(weapon, [0.0, 1, 0.0])
	var side := axis.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(axis).normalized()
	var out: Array[Vector3] = []
	var count := maxi(1, int(pattern[1]))
	if count == 1:
		var radius := deg_to_rad(absf(float(pattern[0]))) * sqrt(rng.randf())
		var turn := rng.randf() * TAU
		out.append(_tilt(axis, side, up, radius * cos(turn), radius * sin(turn)))
		return out
	var half := deg_to_rad(absf(float(pattern[2]))) * 0.5
	var sector := 2.0 * half / count
	for i in count:
		var across := -half + (i + 0.5) * sector + rng.randf_range(-0.5, 0.5) * sector
		var lift := rng.randf_range(-1.0, 1.0) * sector * FAN_HEIGHT_SHARE
		out.append(_tilt(axis, side, up, across, lift))
	return out

static func _tilt(axis: Vector3, side: Vector3, up: Vector3, across: float, lift: float) -> Vector3:
	return (axis + side * tan(across) + up * tan(lift)).normalized()

## World direction -> the [yaw, pitch] pair clientAttack carries (yaw as the
## server's tile-plane angle atan2(z, x), pitch above the horizon).
static func yaw_pitch(direction: Vector3) -> Array:
	var d := direction.normalized()
	return [atan2(d.z, d.x), asin(clampf(d.y, -1.0, 1.0))]

var _shots := {}
var _resolved := {}
var _recent_resolved := {}
var _impact_details := {}

func reset() -> void:
	_shots.clear()
	_resolved.clear()
	_recent_resolved.clear()
	_impact_details.clear()

func take_impact_details() -> Dictionary:
	var details := _impact_details
	_impact_details = {}
	return details

func melee(origin: Vector2, aim: float, actors: Dictionary, cells: Array, player_id: String, damage: int) -> Dictionary:
	var result := {"aim": aim, "damage": damage}
	var targets := actors.keys()
	targets.sort()
	for id in targets:
		var actor: Dictionary = actors[id]
		if _can_hit(id, actor, player_id) and _in_cone(_position(actor) - origin, aim, 0.001):
			result["target"] = id
			break
	var nearest := INF
	for cell in cells:
		if not _breakable(cell):
			continue
		var offset := _position(cell) + Vector2(0.5, 0.5) - origin
		if offset.length_squared() < nearest and _in_cone(offset, aim, 0.05):
			nearest = offset.length_squared()
			result["cell"] = [int(cell.x), int(cell.y)]
	return result

func sync_shots(rows: Array) -> void:
	var seen := {}
	for row in rows:
		var id := str(row.id)
		seen[id] = true
		if owns(id):
			continue
		var launch: Array = row.clientLaunch
		var flight: Array = row.get("flight",[0.45,0.0])
		var horizontal := Vector2(float(row.vx), float(row.vy))
		var pitch := float(flight[1])
		_shots[id] = {
			"point": Vector3(float(launch[0]),float(flight[0]),float(launch[1])),
			"velocity": Vector3(horizontal.x*cos(pitch),horizontal.length()*sin(pitch),horizontal.y*cos(pitch)),
			"remaining": float(launch[2]),
			"damage": float(row.damage) * float(row.attackerScale),
		}
	for id in _shots.keys():
		if not seen.has(id):
			_shots.erase(id)
	for id in _resolved.keys():
		if not seen.has(id):
			_resolved.erase(id)
			# An older owned-shot snapshot can still arrive after removal.
			_recent_resolved[id] = true
			if _recent_resolved.size() > RECENT_RESOLVED_LIMIT:
				_recent_resolved.erase(_recent_resolved.keys()[0])

func step(delta: float, terrain, bounds: Vector2i, actors: Dictionary, cells: Array, shops: Array, player_id: String, view = null) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	_impact_details.clear()
	if _shots.is_empty():
		return reports
	var tiles := {}
	for cell in cells:
		if _breakable(cell):
			tiles[Vector2i(int(cell.x), int(cell.y))] = cell
	var covers: Array = view.loot_cover() if view != null else []
	for id in _shots.keys():
		var shot: Dictionary = _shots[id]
		var origin: Vector3 = shot.point
		var velocity: Vector3 = shot.velocity
		var distance := minf(velocity.length()*delta,float(shot.remaining))
		if distance <= 0:
			continue
		var direction := velocity.normalized()
		var end := origin + direction * distance
		var hit := {"distance": INF, "point": end}
		# Ground crossing, sampled every 2 m so a shot cannot skip a hill crest.
		var above := origin.y - ClientConfig.ground_at(origin.x, origin.z)
		var crossings := maxi(1, ceili(distance / 2.0)) if ClientConfig.has_ground() else 1
		for k in range(1, crossings + 1):
			var t := float(k) / crossings
			var probe := origin.lerp(end, t)
			var next := probe.y - ClientConfig.ground_at(probe.x, probe.z)
			if next <= 0 and above > next:
				var ground := origin.lerp(end, clampf(t - (1.0 - above / (above - next)) / crossings, 0, 1))
				hit = {"distance":origin.distance_squared_to(ground),"point":ground, "surface": _ground_material(ground, terrain, bounds)}
				break
			above = next
		# Visit the crossed grid corridor, then intersect actual 3D boxes over
		# the whole segment so thin props cannot fall between two samples.
		var checked := {}
		var steps := maxi(1,ceili(distance/0.5))
		for i in range(steps+1):
			var sample := origin.lerp(end,float(i)/steps)
			var tile := Vector2i(floori(sample.x),floori(sample.z))
			for dx in range(-1,2):
				for dz in range(-1,2):
					var at := tile + Vector2i(dx,dz)
					if checked.has(at):
						continue
					checked[at] = true
					var height := 0.0
					var rect := Rect2(Vector2(at),Vector2.ONE)
					var target := {}
					if tiles.has(at):
						height = float(view.obstacle_top(at)) if view != null else 0.7
						if view != null:
							rect = view.obstacle_footprint(at)
						target = {"cell":[at.x,at.y]}
					elif view != null:
						height = float(view.obstacle_top(at))
					elif _wall(at,terrain,bounds,shops):
						height = 1.6
					if height > 0:
						var centre := rect.get_center()
						var box := AABB(Vector3(rect.position.x,ClientConfig.ground_at(centre.x,centre.y),rect.position.y),Vector3(rect.size.x,height,rect.size.y))
						var surface := str(CELL_MATERIALS[tiles[at].kind]) if tiles.has(at) else _solid_material(at, terrain, bounds)
						_test_box(hit,box,origin,end,target,surface)
		for box: AABB in covers:
			_test_box(hit,box,origin,end,{},"metal")
		for actor_id in actors:
			var actor: Dictionary = actors[actor_id]
			if _can_hit(actor_id,actor,player_id):
				var foot := ClientConfig.tile_to_world(float(actor.x),float(actor.y)) + Vector3.UP * float(actor.get("elevation",0))
				var height := float(view.player_height()) if view != null else 1.67
				_test_box(hit,AABB(foot-Vector3(.35,0,.35),Vector3(.7,height,.7)),origin,end,{"target":actor_id},"actor")
		shot.point = hit.point
		shot.remaining -= distance
		if hit.distance != INF or float(shot.remaining) <= 0 or end.x < 0 or end.z < 0 or end.x >= bounds.x or end.z >= bounds.y:
			var report := {"shot":id,"damage":0,"path":[origin.x,origin.z,hit.point.x,hit.point.z]}
			if hit.has("cell"):
				report.cell = hit.cell
				report.damage = _damage(float(shot.damage))
			elif hit.has("target"):
				report.target = hit.target
				var reduction := float(actors[hit.target].get("armorReduction", 0))
				report.damage = _damage(float(shot.damage) * (1.0 - reduction))
				var absorbed := _damage(float(shot.damage)) - int(report.damage)
				if absorbed > 0:
					hit["armor_absorbed"] = absorbed
			_remember_impact(id, hit, origin, direction)
			_shots.erase(id)
			_resolved[id] = true
			reports.append(report)
	return reports

func _test_box(hit: Dictionary, box: AABB, origin: Vector3, end: Vector3, target: Dictionary, surface: String) -> void:
	var point = origin if box.has_point(origin) else box.intersects_segment(origin,end)
	if point == null:
		return
	var distance := origin.distance_squared_to(point)
	if distance < float(hit.distance):
		hit.clear()
		hit.merge(target)
		hit.distance = distance
		hit.point = point
		hit.box = box
		hit.surface = surface

func _remember_impact(id: String, hit: Dictionary, origin: Vector3, direction: Vector3) -> void:
	var material: String = hit.get("surface", "")
	var point: Vector3 = hit["point"]
	if material.is_empty() or point.is_equal_approx(origin):
		return
	# The resolved point comes from the same winning intersection as the
	# report. Only this local record contains vertical position and material.
	var normal := impact_face(hit["box"], point, direction) if hit.has("box") else Vector3.UP
	var details := {"point": point, "normal": normal, "material": material}
	if hit.has("target"):
		details["target"] = hit["target"]
		if hit.has("armor_absorbed"):
			details["armor_absorbed"] = hit["armor_absorbed"]
	_impact_details[id] = details

static func impact_face(box: AABB, point: Vector3, direction: Vector3) -> Vector3:
	var normal := Vector3.ZERO
	var closest := INF
	var facing := INF
	for axis in 3:
		for side in [-1.0, 1.0]:
			var face := box.position[axis] if side < 0.0 else box.end[axis]
			var gap := absf(point[axis] - face)
			var alignment := direction[axis] * float(side)
			if gap < closest or (is_equal_approx(gap, closest) and alignment < facing):
				normal = Vector3.ZERO
				normal[axis] = side
				closest = gap
				facing = alignment
	return normal

func _ground_material(point: Vector3, terrain, bounds: Vector2i) -> String:
	match _terrain_code(Vector2i(floori(point.x), floori(point.z)), terrain, bounds):
		48: return "ground"
		49: return "stone"
		50: return "water"
	return ""

func _solid_material(tile: Vector2i, terrain, bounds: Vector2i) -> String:
	var code := _terrain_code(tile, terrain, bounds)
	return "" if code < 0 else ("stone" if code == 49 else "solid")

func _terrain_code(tile: Vector2i, terrain, bounds: Vector2i) -> int:
	if tile.x < 0 or tile.y < 0 or tile.x >= bounds.x or tile.y >= bounds.y:
		return -1
	var index := tile.y * bounds.x + tile.x
	return terrain.unicode_at(index) if index < terrain.length() else -1

func points() -> Dictionary:
	var result := {}
	for id in _shots:
		result[id] = _shots[id].point
	return result

func velocities() -> Dictionary:
	var result := {}
	for id in _shots:
		result[id] = _shots[id].velocity
	return result

func owns(id: String) -> bool:
	return _shots.has(id) or _resolved.has(id) or _recent_resolved.has(id)

func _damage(amount: float) -> int:
	return maxi(1, roundi(amount)) if amount > 0.0 else 0

func _position(row: Dictionary) -> Vector2:
	return Vector2(float(row.x), float(row.y))

func _can_hit(id: String, actor: Dictionary, player_id: String) -> bool:
	return id != player_id and int(actor.get("hp", 0)) > 0 and str(actor.get("shopId", "")) == "" and int(actor.get("protectedUntil", 0)) <= Time.get_ticks_msec()

func _breakable(cell: Dictionary) -> bool:
	return int(cell.get("hp", 0)) > 0 and str(cell.get("kind", "")) in BREAKABLE

func _in_cone(offset: Vector2, aim: float, minimum: float) -> bool:
	return offset.length() >= minimum and offset.length() <= MELEE_REACH and absf(angle_difference(aim, offset.angle())) <= MELEE_HALF_ANGLE

func _wall(tile: Vector2i, terrain, bounds: Vector2i, shops: Array) -> bool:
	if tile.x < 0 or tile.y < 0 or tile.x >= bounds.x or tile.y >= bounds.y:
		return true
	var index := tile.y * bounds.x + tile.x
	if index >= terrain.length() or terrain.unicode_at(index) == 49:
		return true
	for shop in shops:
		var footprint := Rect2i(int(shop.x), int(shop.y), int(shop.w), int(shop.h))
		if footprint.has_point(tile):
			return true
	return false
