extends RefCounted
class_name BakedWorldTiles

## Client copy of a baked large world (docs/37-FLAT-WORLD-10KM-MAP.md).
##
## The server sends only the world id and hash in its map line; the client
## reads the same baked files from res://worlds/<name>/ (Client-Trusted
## Architecture: 10^8 tiles never cross the link). This object stands in for
## the classic terrain String everywhere gameplay code reads it: it answers
## `unicode_at(index)` with the same character codes (48 ground, 49 wall,
## 50 water) and `length()`.

const GROUND := 48
const WALL := 49
const WATER := 50

var id := ""
var dir := ""
var width := 0
var height := 0
var world_hash := ""
var manifest: Dictionary = {}
var _codes := PackedByteArray()

static func dir_for(world_id: String) -> String:
	return "res://worlds/" + world_id.trim_prefix("world_")

## Returns null (and an error string through `problem`) when the baked files
## are missing or do not match the server's hash.
static func open(world_id: String, expected_hash: String, problem: Array = []) -> BakedWorldTiles:
	var world := BakedWorldTiles.new()
	world.dir = dir_for(world_id)
	var text := FileAccess.get_file_as_string(world.dir + "/manifest.json")
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		problem.append("world_manifest_missing")
		return null
	world.manifest = parsed
	world.id = str(world.manifest.get("id", ""))
	world.world_hash = str(world.manifest.get("world_hash", ""))
	world.width = int(world.manifest.get("width", 0))
	world.height = int(world.manifest.get("height", 0))
	if world.id != world_id or (not expected_hash.is_empty() and world.world_hash != expected_hash):
		problem.append("world_hash_mismatch")
		return null
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(world.dir + "/tiles.png")) != OK:
		problem.append("world_tiles_missing")
		return null
	if image.get_width() != world.width or image.get_height() != world.height:
		problem.append("world_tiles_size")
		return null
	if image.get_format() != Image.FORMAT_L8:
		image.convert(Image.FORMAT_L8)
	world._codes = image.get_data()
	return world

func unicode_at(index: int) -> int:
	var code := _codes[index]
	if code == 1:
		return WALL
	if code == 2:
		return WATER
	return GROUND

func length() -> int:
	return _codes.size()

## Raw baked terrain code (0 ground, 1 relief, 2 water, 3..7 resources);
## outside the map reads as water.
func code(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= width or y >= height:
		return 2
	return _codes[y * width + x]
