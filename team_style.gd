@tool
extends RefCounted
## Your country and color. Everything you own shares one paint material, so changing
## the color repaints all of it at once.

const RealCountries := preload("res://real_countries.gd")

## To add a country: add a line here and a matching picture in flag_icon.gd.
static var COUNTRIES := RealCountries.add_countries({
	"Marisol": {"perk": "Harbor people: boats cost 25% less", "main": Color("2c7fb8"), "second": Color("f4efe0"),
			"cheaper": ["minnow", "walrus", "ferry", "raft"], "price": 0.75, "bonus": 0},
	"Brackenfell": {"perk": "Forest people: people cost 25% less", "main": Color("3f6b35"), "second": Color("f0c75e"),
			"cheaper": ["sprout", "lobber", "mender", "dog"], "price": 0.75, "bonus": 0},
	"Ironmoor": {"perk": "Hill smiths: vehicles cost 20% less", "main": Color("4b4f5c"), "second": Color("e8863a"),
			"cheaper": ["hauler", "tank"], "price": 0.8, "bonus": 0},
	"Solvane": {"perk": "Sun traders: start with $800 more", "main": Color("6a4a8c"), "second": Color("ffd65a"),
			"cheaper": [], "price": 1.0, "bonus": 800},
	"Russia": {"perk": "Rocket builders: nuclear silos and an Iron Curtain", "main": Color("f4f4f4"), "second": Color("2456b8"),
			"cheaper": [], "price": 1.0, "bonus": 0, "super": "silo"},
})
static var COLORS := {
	"Teal": Color("1f7a78"), "Blue": Color("2f6fd0"), "Red": Color("c93a3a"), "Orange": Color("e07b24"),
	"Gold": Color("d9b02c"), "Green": Color("4a9c45"), "Pink": Color("dc6aa6"), "White": Color("dfe3e6"),
}

## What the ground looks like: dark soil, light soil, dark grass, light grass, grass tips.
static var LANDS := RealCountries.add_lands({
	"Marisol": [Color(0.45, 0.36, 0.22), Color(0.80, 0.70, 0.48), Color(0.30, 0.34, 0.14), Color(0.58, 0.58, 0.28), Color(0.62, 0.62, 0.30)],
	"Brackenfell": [Color(0.20, 0.145, 0.10), Color(0.47, 0.375, 0.27), Color(0.13, 0.19, 0.075), Color(0.36, 0.41, 0.18), Color(0.45, 0.50, 0.22)],
	"Ironmoor": [Color(0.15, 0.15, 0.17), Color(0.38, 0.37, 0.38), Color(0.17, 0.20, 0.14), Color(0.33, 0.36, 0.25), Color(0.40, 0.42, 0.30)],
	"Solvane": [Color(0.36, 0.20, 0.10), Color(0.66, 0.42, 0.22), Color(0.42, 0.31, 0.10), Color(0.76, 0.60, 0.22), Color(0.85, 0.70, 0.30)],
	"Russia": [Color(0.42, 0.45, 0.50), Color(0.72, 0.76, 0.82), Color(0.76, 0.80, 0.86), Color(0.93, 0.95, 0.98), Color(0.86, 0.90, 0.93)],
})

static var country := "Marisol"
static var color := "Teal"
static var version := 0 ## Goes up on every change, so pictures know to refresh.

## True on the computer that joined a friend: it only shows the game, the host runs it.
static var guest := false

static var _paint: StandardMaterial3D
static var _flag: Array[StandardMaterial3D] = []


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = _material(COLORS[color])
	return _paint


## The two colors of your country's flag: 0 is the main one, 1 the second.
static func flag_paint(index: int) -> StandardMaterial3D:
	if _flag.is_empty():
		_flag = [_material(COUNTRIES[country].main), _material(COUNTRIES[country].second)]
	return _flag[index]


static func set_color(new_color: String) -> void:
	if not COLORS.has(new_color):
		return
	color = new_color
	paint().albedo_color = COLORS[color]
	version += 1


static func set_country(new_country: String) -> void:
	if not COUNTRIES.has(new_country):
		return
	country = new_country
	flag_paint(0).albedo_color = COUNTRIES[country].main
	flag_paint(1).albedo_color = COUNTRIES[country].second
	version += 1


static func price(kind: String, cost: int) -> int:
	if COUNTRIES[country].cheaper.has(kind):
		return int(round(cost * COUNTRIES[country].price))
	return cost


## The two superweapon buildings your country can make. Russia ("super": "silo")
## gets nuclear silos and the Iron Curtain; everyone else a weather station and
## a teleport station.
static func super_weapons() -> Array:
	if COUNTRIES[country].get("super", "weather") == "silo":
		return ["silo", "curtain"]
	return ["weather", "teleport"]


## Colors the ground and grass like your country.
static func dress_land(ground: ShaderMaterial, grass: ShaderMaterial) -> void:
	var land: Array = LANDS[country]
	var names := ["soil_dark", "soil_light", "grass_dark", "grass_light"]
	for i in names.size():
		ground.set_shader_parameter(names[i], land[i])
	grass.set_shader_parameter("root_color", land[2].darkened(0.25))
	grass.set_shader_parameter("tip_color", land[4])


static func start_bonus() -> int:
	return COUNTRIES[country].bonus


static func _material(tone: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tone
	material.roughness = 0.8
	return material
