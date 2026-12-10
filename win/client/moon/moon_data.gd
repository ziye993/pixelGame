extends RefCounted

## Loads the baked moon (win/client/moon/baked, written by win/tools/moon_bake/bake.py)
## and answers height and biome queries. Nothing is generated here: the data is
## permanent and every client checks it against the manifest's hashes, so all
## clients see the same world (design doc §4.2, world-hash handshake).

const Geo := preload("res://moon/moon_geometry.gd")
const BAKED := "res://moon/baked"
const VEG_RECORD := 20

var radius := 0.0
var cells := 0
var chunk_cells := 32
var quantum := 0.1
var sea_level := 0.0
var min_height := 0.0
var max_height := 0.0
var world_hash := ""
var sites: Array = []
var verified := false
var problems: Array[String] = []
var _heights: Array[PackedByteArray] = []
var _biomes: Array[PackedByteArray] = []
## Vegetation records bucketed by chunk key: Array of [type, i, j, scale, yaw].
var vegetation := {}
var vegetation_count := 0

func load_baked(verify := true) -> bool:
	var manifest_text := FileAccess.get_file_as_string(BAKED.path_join("manifest.json"))
	var manifest = JSON.parse_string(manifest_text)
	if typeof(manifest) != TYPE_DICTIONARY:
		problems.append("manifest missing or unreadable")
		return false
	radius = float(manifest.radius_m)
	cells = int(manifest.cells_per_face)
	chunk_cells = int(manifest.chunk_cells)
	quantum = float(manifest.height_quantum_m)
	sea_level = float(manifest.sea_level_m)
	min_height = float(manifest.min_height_m)
	max_height = float(manifest.max_height_m)
	world_hash = str(manifest.world_hash)
	sites = manifest.sites
	var files: Dictionary = manifest.files
	verified = true
	var row := cells + 1
	for face in 6:
		var bytes := _read(BAKED.path_join("face_%d.bin" % face))
		if verify and not _hash_ok(bytes, files.get("face_%d.bin" % face, {})):
			verified = false
			problems.append("face_%d.bin does not match the manifest" % face)
		if bytes.size() != 12 + row * row * 3 or bytes.slice(0, 6).get_string_from_ascii() != "MOONF1":
			problems.append("face_%d.bin has a bad header or size" % face)
			return false
		_heights.append(bytes.slice(12, 12 + row * row * 2))
		_biomes.append(bytes.slice(12 + row * row * 2))
	var veg := _read(BAKED.path_join("vegetation.bin"))
	if verify and not _hash_ok(veg, files.get("vegetation.bin", {})):
		verified = false
		problems.append("vegetation.bin does not match the manifest")
	vegetation_count = veg.decode_u32(8)
	for index in vegetation_count:
		var at := 12 + index * VEG_RECORD
		var face := veg[at]
		var i := veg.decode_float(at + 4)
		var j := veg.decode_float(at + 8)
		var key := chunk_key(face, clampi(int(i) / chunk_cells, 0, chunks_per_edge() - 1), clampi(int(j) / chunk_cells, 0, chunks_per_edge() - 1))
		if not vegetation.has(key):
			vegetation[key] = []
		vegetation[key].append([veg[at + 1], i, j, veg.decode_float(at + 12), veg.decode_float(at + 16)])
	return problems.is_empty()

func chunks_per_edge() -> int:
	return cells / chunk_cells

func chunk_key(face: int, cx: int, cy: int) -> int:
	return (face * 256 + cy) * 256 + cx

func vertex_height(face: int, i: int, j: int) -> float:
	return _heights[face].decode_s16(2 * (j * (cells + 1) + i)) * quantum

func vertex_biome(face: int, i: int, j: int) -> int:
	return _biomes[face][j * (cells + 1) + i]

## Height on the rendered/collision surface (same diagonal split as the mesher).
func height_at(face: int, fi: float, fj: float) -> float:
	fi = clampf(fi, 0.0, cells - 0.0001)
	fj = clampf(fj, 0.0, cells - 0.0001)
	var i := int(fi)
	var j := int(fj)
	var fx := fi - i
	var fy := fj - j
	var h00 := vertex_height(face, i, j)
	var h10 := vertex_height(face, i + 1, j)
	var h01 := vertex_height(face, i, j + 1)
	var h11 := vertex_height(face, i + 1, j + 1)
	if fx >= fy:
		return h00 + fx * (h10 - h00) + fy * (h11 - h10)
	return h00 + fy * (h01 - h00) + fx * (h11 - h01)

func height_at_dir(dir: Vector3) -> float:
	var address := Geo.dir_to_face(dir.normalized(), cells)
	return height_at(int(address.face), float(address.i), float(address.j))

func surface_point(dir: Vector3) -> Vector3:
	var unit := dir.normalized()
	return unit * (radius + height_at_dir(unit))

func site(id: String) -> Dictionary:
	for entry in sites:
		if str(entry.id) == id:
			return entry
	return {}

static func _read(path: String) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	return file.get_buffer(file.get_length())

static func _hash_ok(bytes: PackedByteArray, entry: Dictionary) -> bool:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode() == str(entry.get("sha256", ""))
