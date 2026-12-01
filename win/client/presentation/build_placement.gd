extends RefCounted

const SNAP_DISTANCE := 0.24

static func footprint(kind: String) -> float:
	return 2.0 if kind in ["closeDefenseGun", "armorPiercingCannon"] else 1.0

# Partition the whole footprint at surface edges so even a narrow unsupported strip counts.
static func solve(center: Vector2, span: float, surfaces: Array, buildings: Array, snap: bool, area: Rect2) -> Dictionary:
	var size := Vector2.ONE * span
	var free_origin := center - size * 0.5
	var origin := free_origin
	var nearest := SNAP_DISTANCE + 0.00001
	var aligned_base := -1.0
	for building in buildings if snap else []:
		var rect: Rect2 = building.rect
		for axis in 2:
			var other := 1 - axis
			if free_origin[other] >= rect.end[other] or free_origin[other] + span <= rect.position[other]:
				continue
			for edge: float in [rect.position[axis] - span, rect.end[axis]]:
				var delta := absf(edge - (center[axis] - span * 0.5))
				if delta >= nearest:
					continue
				nearest = delta
				origin = center - size * 0.5
				origin[axis] = edge
				if absf(origin[other] - rect.position[other]) <= SNAP_DISTANCE:
					origin[other] = rect.position[other]
				aligned_base = building.base
	origin = origin.snapped(Vector2.ONE * 0.001)
	var bounds := Rect2(origin, size)
	var result := {"valid": area.encloses(bounds), "origin":origin, "height":maxf(0, aligned_base), "level":0, "attached":aligned_base >= 0, "pads":[], "supports":[]}
	var xs := [origin.x, bounds.end.x]
	var ys := [origin.y, bounds.end.y]
	var regions := []
	for surface in surfaces + buildings:
		var cut := bounds.intersection(surface.rect)
		if not cut.has_area():
			continue
		regions.append(surface)
		for x in [cut.position.x, cut.end.x]:
			if not xs.has(x): xs.append(x)
		for y in [cut.position.y, cut.end.y]:
			if not ys.has(y): ys.append(y)
	xs.sort()
	ys.sort()
	var cells := []
	for i in range(xs.size()-1):
		for j in range(ys.size()-1):
			var cell := Rect2(Vector2(xs[i],ys[j]),Vector2(xs[i+1]-xs[i],ys[j+1]-ys[j]))
			if cell.size.x < 0.0001 or cell.size.y < 0.0001: continue
			var top := -INF
			var support := {}
			for surface in regions:
				if not (surface.rect as Rect2).has_point(cell.get_center()): continue
				if not surface.get("complete", true):
					result.valid = false
				if float(surface.top) > top:
					top = surface.top
					support = surface
			if top == -INF:
				result.valid = false
				continue
			if support.has("id"):
				result.level = maxi(result.level, int(support.level)+1)
				if not result.supports.has(support.id): result.supports.append(support.id)
			result.height = maxf(result.height, top)
			cells.append([cell,top])
	if aligned_base >= 0 and absf(result.height - aligned_base) > 0.0005:
		result.valid = false
	result.height = snappedf(result.height,0.001)
	for entry in cells:
		var gap := roundi((float(result.height) - float(entry[1])) * 1000)
		if gap > 500:
			result.valid = false
		elif gap > 0:
			var r: Rect2 = entry[0]
			result.pads.append([roundi((r.position.x-origin.x)*1000),roundi((r.position.y-origin.y)*1000),roundi(r.size.x*1000),roundi(r.size.y*1000),gap])
	result.valid = result.valid and result.level < 5
	return result
