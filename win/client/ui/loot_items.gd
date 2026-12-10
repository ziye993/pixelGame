extends RefCounted

const NAMES := {"rifle":"lobby.rifle.cd4fa5", "pistol":"lobby.pistol.174371", "smg":"lobby.smg.cab3f6", "sniper":"lobby.sniper.bfa20a", "shotgun":"lobby.shotgun.cfc081", "slug_shotgun":"items.single.shot.shotgun.6a14f9", "activity_engineer_laser":"items.engineer.laser.gun.1bafc8", "hammer":"items.hammer.melee", "activity_engineer_builder":"items.build.laser", "activity_medic_smg":"items.medic.s.submachine.gun.71b782", "activity_medic_heal_pistol":"items.healing.pistol.3077ef", "activity_technician_grenade":"items.technician.grenade.launcher.56c352", "activity_heavy_gatling":"items.heavy.gatling.gun.594755", "":"loot.empty.slot.469952"}
const MATERIALS := ["wood","grass","brick","iron","food"]
const FOODS := ["apple","pie","wine","bakedApple"]
const TITLES := {"wood":"items.wood.b6da04","grass":"items.forage.c04cee","brick":"items.brick.block.d923bb","iron":"items.iron.ingot.495d86","food":"inventory.ration.dcb0a9","apple":"shop.apple.b38d96","pie":"shop.apple.pie.1093b9","wine":"shop.fruit.wine.c9ee84","bakedApple":"shop.baked.apples.3021c9"}
const EFFECT := ["items.satiety.5.9a754e","items.satiety.40.b486c9","items.enhanced.melee.9022e2","items.2.set.bonus.920900"]
const ARMOR := {
	"head_1": ["....111111....","..1122222211..",".122222222231.",".122222222233.","11111111111111","33333333333333","..32......23..","..33......33.."],
	"head_2": ["....111111....","..1122422211..",".122224222231.",".122224222233.",".311111111113.",".324444444423.",".323333333323.","..32......23..","..33......33.."],
	"head_3": [".....1441.....","...11244211...","..1222442221..","11222244222211","12311111111321","12344444444321","12333444433321","23322333322332",".332222222233.","..3323333233..","....333333...."],
	"body_1": ["..11......11..","..12......21..","..1221111221..","..1222222223..","..1322222233..","..1242242243..","..1333333333..","...33333333..."],
	"body_2": ["..111....111..",".12221..12221.",".122211112223.","..2112222113..","..1244444423..","..1223333223..","..1322222233..","..1211221123..","..1333333333..","...33333333..."],
	"body_3": ["..111....111..",".12221..12221.","11222211222211","12221244212223","33321244212333","..1212442123..","..1221441223..","..1322112233..",".122333333221.",".123221122323.","..3322222233..","...33333333..."],
}
const ARMOR_COLORS := [
	["34434e","34434e","465765","465765"],
	["b8c4a2","829577","485e55","c8aa77"],
	["b4dce3","718eaa","41546b","61e6dc"],
	["d5c3ee","897dad","514960","ffcb72"],
]
# Three-tone pixel silhouettes, authored on an eight-pixel grid.
const ICONS := {
	"wood":[".....11.","...11221",".1122231","12223331","1223311.","13311..."],
	"grass":["...1..1.","1..21.21","21.21.21","22121231",".223233.",".33333.."],
	"brick":["...1111.",".1122221","12222231","22223331","2333311.","3311...."],
	"iron":["..11111.",".1222221","12222221","23333331",".333331."],
	"food":[".111111.",".233332.",".211112.",".212212.",".211112.",".233332.",".111111."],
	"apple":["....33..","...31...",".112.221","12222221","12222231",".222233.",".332233."],
	"pie":["...11...",".112211.","12112121","22122122","33333333",".333333."],
	"wine":["...11...","...22...","..2222..",".222232.",".211112.",".211112.",".333333."],
	"bakedApple":["....33..","...32...",".112221.","12211221","12222231",".223333.",".333333."]}
const PALETTES := {"wood":["edc18e","af784d","744734"],"grass":["b8ed72","68bd68","398763"],"brick":["ffb18c","d67d64","9b554c"],"iron":["c9e5ee","92b5c8","63839d"],"food":["ffe29a","bb9b66","755a47"],"apple":["ffac94","ed686e","a94456"],"pie":["ffe9a7","e6a458","a25c3d"],"wine":["dec3ec","b47ad5","774b95"],"bakedApple":["ffd084","e99459","a95240"]}



static func slot(id: String) -> String:
	if id.begins_with("head_"):
		return "head"
	if id.begins_with("body_"):
		return "body"
	if id == "hammer":
		return "melee"
	if id in ["pistol","activity_medic_heal_pistol","activity_engineer_builder"]:
		return "secondary"
	if id in NAMES and id != "":
		return "primary"
	return "pack"

static func title(id: String) -> String:
	if id.begins_with("head_") or id.begins_with("body_"):
		return Locale.tr_key("items.level.b1aaf4") % [id.right(1),Locale.tr_key("inventory.helmet.bb6712") if id.begins_with("head") else Locale.tr_key("shop.armor.b958ca")]
	if id == "gold":
		return Locale.tr_key("inventory.gold.61f608")
	var key := str(TITLES.get("bakedApple" if id == "baked_apple" else id, NAMES.get(id, "")))
	return Locale.tr_key(key) if not key.is_empty() else id

static func entries(contents: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var guns: Array = contents.get("guns",[])
	for i in guns.size():
		var gun: Array = guns[i]
		result.append({"id":str(gun[0]),"key":"#%d"%i,"detail":Locale.tr_key("items.times.e63869")%[gun[1],gun[2]]})
	var items: Dictionary = contents.get("items",{})
	for id in items:
		if int(items[id]) > 0:
			result.append({"id":str(id),"key":str(id),"detail":"× %d"%int(items[id])})
	return result

static var textures := {}
static func icon(id: String) -> Texture2D:
	if textures.has(id):
		return textures[id]
	var rows: Array
	var palette: Array
	var kind := "bakedApple" if id == "baked_apple" else id
	if ICONS.has(kind):
		rows = ICONS[kind]
		palette = PALETTES[kind]
	elif ARMOR.has(id) or id in ["head","body"]:
		var equipped := ARMOR.has(id)
		rows = ARMOR[id if equipped else id+"_2"]
		palette = ARMOR_COLORS[int(id.right(1)) if equipped else 0]
	else:
		palette = ["acd1db","648299","344657","63e4d4"]
		if id in ["primary","secondary"]:
			palette = ["485c68","425563","344657","485c68"]
		if id == "gold":
			rows = ["..1111..",".122221.","12211223","12212223",".322223.","..3333.."]
			palette = ["fff1a7","ecb94f","a87734"]
		elif id == "hammer":
			rows = [".411114.",".422224.","...33..","...22..","...22..","...33.."]
		elif id == "activity_engineer_builder":
			palette = ["d8e6ee","6f879c","3a4a5e","5ff0c8"]
			rows = ["......4444.","..11112442.","1122223333.","2233.22....","33...33....","....33....."]
		elif slot(id) == "secondary" or id == "secondary":
			rows = ["..11111111","..22222443","...233333.","...23..3..","..233.....","..333....."]
		elif id == "activity_engineer_laser":
			palette = ["ccd7df","71849e","424363","f87cce"]
			rows = ["......11.........","..1111222111.....","112222444442111..","22233244444222441","33..2333333333333","....33..22......."]
		elif id == "shotgun":
			palette = ["ffc789","ca7846","4b4956","ffbd54"]
			rows = [".......11111111111","...112222333333333","112224442211111111","223333322233333333","33..23............","....33............"]
		elif id == "slug_shotgun":
			palette = ["c8b9ed","8d73ad","454455","7ce6ef"]
			rows = ["......1441........","...11133111111..11","112222222222221111","223333322333333333","33..23..22........","....33............"]
		elif id == "sniper":
			rows = [".......111........","......23332.......","...111222211111111","112223333322222233","22333..32.........","33.....33........."]
		else:
			rows = ["......11........","...1112211111...","1122222442222111","2223333333333333","33..23.223......","....33..33......"]
	var img := Image.create(20,14,false,Image.FORMAT_RGBA8)
	var offset := Vector2i((20-str(rows[0]).length())>>1,(14-rows.size())>>1)
	for y in rows.size():
		for x in str(rows[y]).length():
			var tone := int(str(rows[y])[x])
			if tone > 0:
				img.set_pixelv(offset+Vector2i(x,y),Color(palette[tone-1]))
	textures[id] = ImageTexture.create_from_image(img)
	return textures[id]
