extends RefCounted
## Mods: small .json files that add countries, colors, bot modes and units, or change
## prices. They hold only names, colors and numbers. Nothing in them is ever run, and
## every value is checked here, so a bad download cannot do harm.
## They live in the game's own "mods" folder. mods_screen.gd downloads and switches them.

const Team := preload("res://team_style.gd")
const EnemyBase := preload("res://enemy_base.gd")
const Building := preload("res://building.gd")
const Examples := preload("res://example_mods.gd")
const FOLDER := "user://mods"
const SETTINGS := "user://mods.cfg"
const MAX_BYTES := 100000
const MAX_ON := 10 ## Mods that can be on together.
const MAX_EACH := 8 ## Countries, colors, modes and units per mod.
## The smallest and largest value a mod may use.
const UNIT_LIMITS := {"cost": [10, 9000], "health": [5, 2000], "damage": [0, 400], "speed": [1, 20],
		"range": [4, 45], "reload": [0.2, 10], "size": [0.5, 1.6]}
const MODE_LIMITS := {"base_income": [0, 100], "income_per_vat": [0, 50], "think_time": [0.5, 20], "rebuild_delay": [2, 120],
		"first_crawler": [5, 600], "crawler_every": [5, 300], "max_crawlers": [0, 20], "wave_size": [1, 10]}

static var borrowed: Array[String] = [] ## The host's mods, while playing in a friend's game.

static var _tables := {} # the game's own lists, which mods add to
static var _fresh := {} # how those lists look without any mods


# --- Files --------------------------------------------------------------------

## Every mod in the folder: file, name, about, on, and problem (empty when it is fine).
static func list() -> Array[Dictionary]:
	_make_folder()
	var settings := _settings()
	var found: Array[Dictionary] = []
	for file in DirAccess.get_files_at(FOLDER):
		if file.get_extension().to_lower() != "json":
			continue
		var mod := read(_text_of(file))
		found.append({"file": file, "name": mod.get("name", file), "about": mod.get("about", ""),
				"problem": mod.problem, "on": mod.problem == "" and settings.get_value("on", file, false)})
	return found


static func turn(file: String, on: bool) -> void:
	var settings := _settings()
	settings.set_value("on", file, on)
	settings.save(SETTINGS)


## Moves the file to the recycle bin.
static func remove(file: String) -> void:
	turn(file, false)
	OS.move_to_trash(ProjectSettings.globalize_path(FOLDER.path_join(file.get_file())))


## Checks a downloaded mod and keeps it, turned on. Returns a problem, or an empty text.
static func add(text: String) -> String:
	var mod := read(text)
	if mod.problem != "":
		return mod.problem
	_make_folder()
	var file := _plain(mod.name.to_lower().replace(" ", "_"), 24) + ".json"
	if file == ".json":
		file = "mod_%d.json" % (text.hash() % 100000)
	var out := FileAccess.open(FOLDER.path_join(file), FileAccess.WRITE)
	if out == null:
		return "Could not save that mod."
	out.store_string(text)
	out.close()
	turn(file, true)
	return ""


static func count_on() -> int:
	return list().filter(func(mod): return mod.on).size()


## The mods in use right now, to send to friends who join.
static func active_texts() -> Array[String]:
	if not borrowed.is_empty() or Team.guest:
		return borrowed
	var texts: Array[String] = []
	for mod in list():
		if mod.on and texts.size() < MAX_ON:
			texts.append(_text_of(mod.file))
	return texts


static func borrow(texts: Array) -> void:
	borrowed.clear()
	for text in texts.slice(0, MAX_ON):
		borrowed.append(str(text).left(MAX_BYTES))


# The first time, the folder starts with a few examples to play with or copy.
static func _make_folder() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		return
	DirAccess.make_dir_recursive_absolute(FOLDER)
	for file in Examples.FILES:
		var out := FileAccess.open(FOLDER.path_join(file), FileAccess.WRITE)
		if out:
			out.store_string(JSON.stringify(Examples.FILES[file], "\t", false))


static func _text_of(file: String) -> String:
	var source := FileAccess.open(FOLDER.path_join(file), FileAccess.READ)
	if source == null or source.get_length() > MAX_BYTES:
		return ""
	return source.get_as_text()


static func _settings() -> ConfigFile:
	var settings := ConfigFile.new()
	settings.load(SETTINGS)
	return settings


# --- Putting mods into the game -------------------------------------------------

## build_panel.gd calls this first thing in every game, with its own lists.
static func apply(tables := {}) -> void:
	if not tables.is_empty():
		_tables = tables
		_tables.merge({"countries": Team.COUNTRIES, "colors": Team.COLORS, "lands": Team.LANDS,
				"modes": EnemyBase.MODES, "buildings": Building.CATALOG})
	if _fresh.is_empty():
		_fresh = _tables.duplicate(true)
	# Start from the plain game every time, so a mod that was turned off is really gone.
	for key in _tables:
		var plain = _fresh[key].duplicate(true)
		_tables[key].clear()
		if plain is Dictionary:
			_tables[key].merge(plain)
		else:
			_tables[key].append_array(plain)
	for text in active_texts():
		var mod := read(text)
		if mod.problem == "":
			_put_in(mod)
	if not Team.COUNTRIES.has(Team.country):
		Team.set_country("Marisol")
	if not Team.COLORS.has(Team.color):
		Team.set_color("Teal")


static func _put_in(mod: Dictionary) -> void:
	for country in mod.countries:
		_tables.countries[country] = mod.countries[country].country
		_tables.lands[country] = mod.countries[country].land
	_tables.colors.merge(mod.colors, true)
	_tables.modes.merge(mod.modes, true)
	for kind in mod.buildings:
		_tables.buildings[kind].merge(mod.buildings[kind], true)
	for kind in mod.units:
		var change: Dictionary = mod.units[kind]
		var like: String = change.like
		var item: Dictionary = _tables.units[like].duplicate(true)
		item.like = item.get("like", like)
		for key in ["name", "info", "cost"]:
			if change.has(key):
				item[key] = change[key]
		var look: Dictionary = item.get("mod", {}).duplicate()
		look.merge(change.look, true)
		item.mod = look
		item.size = _fresh.units[item.like].size * look.get("size", 1.0)
		_tables.units[kind] = item
		if kind == like:
			continue
		# A new unit goes next to the one it is based on.
		for group in ["people", "boats"]:
			if _tables[group].has(like) and not _tables[group].has(kind):
				_tables[group].append(kind)
		for tab in _tables.tabs.values():
			if tab.items.has(like) and not tab.items.has(kind):
				tab.items.append(kind)
		for country in _tables.countries.values():
			if country.cheaper.has(like) and not country.cheaper.has(kind):
				country.cheaper.append(kind)


## Gives a new unit the strength, size and color from its mod.
static func dress(unit: Node3D, item: Dictionary) -> void:
	if not item.has("mod"):
		return
	var look: Dictionary = item.mod
	if look.has("range"):
		unit.gun_reach += look.range - unit.attack_range
		unit.attack_range = look.range
	if look.has("damage"):
		unit.damage = look.damage
		if "bite" in unit:
			unit.bite = look.damage
	unit.max_health = look.get("health", unit.max_health)
	unit.max_speed = look.get("speed", unit.max_speed / unit.mod_speed_scale) * unit.mod_speed_scale
	unit.reload_time = look.get("reload", unit.reload_time)
	unit.health = unit.max_health
	unit.body_size *= look.get("size", 1.0)
	unit.ready.connect(func(): _reshape(unit, look), CONNECT_ONE_SHOT)


static func _reshape(unit: Node3D, look: Dictionary) -> void:
	if look.has("color"):
		var paint: StandardMaterial3D = Team.paint().duplicate()
		paint.albedo_color = look.color
		for mesh in unit.find_children("*", "MeshInstance3D", true, false):
			if mesh.material_override == Team.paint():
				mesh.material_override = paint
	if look.get("size", 1.0) != 1.0:
		# Physics bodies must not be scaled, so only what you see goes in a scaled holder.
		var skin := Node3D.new()
		var parts := unit.get_children().filter(func(part): return part is Node3D and not part is CollisionShape3D and not part.top_level)
		unit.add_child(skin)
		for part in parts:
			unit.remove_child(part)
			skin.add_child(part)
		skin.scale = Vector3.ONE * look.size
		for part in unit.get_children():
			if "height" in part: # the health and ammo bars
				part.height *= look.size


# --- Checking -------------------------------------------------------------------

## Turns a mod's text into clean values. Anything strange is dropped or limited.
static func read(text: String) -> Dictionary:
	var mod := {"problem": "", "countries": {}, "colors": {}, "modes": {}, "units": {}, "buildings": {}}
	if text.length() > MAX_BYTES:
		mod.problem = "That mod is too big."
		return mod
	var json := JSON.new()
	if text == "" or json.parse(text) != OK or not json.data is Dictionary:
		mod.problem = "That is not a Bloomtide mod."
		return mod
	var raw: Dictionary = json.data
	mod.name = _words(raw.get("name"), 24)
	mod.about = _words(raw.get("about"), 70)

	for pair in _pairs(raw, "countries"):
		var country := _words(pair[0], 14)
		if country != "":
			mod.countries[country] = _read_country(pair[1])
	var colors = raw.get("colors")
	if colors is Dictionary:
		for key in colors.keys().slice(0, MAX_EACH):
			if _words(key, 14) != "" and _is_color(colors[key]):
				mod.colors[_words(key, 14)] = Color.from_string(colors[key], Color.WHITE)
	for pair in _pairs(raw, "modes"):
		var title := _words(pair[0], 14)
		if title != "":
			mod.modes[title] = _read_mode(pair[1])
	var known: Dictionary = _fresh.get("units", {})
	for pair in _pairs(raw, "units"):
		var kind := _plain(pair[0].to_lower(), 16)
		var like: String = kind if known.has(kind) else str(pair[1].get("like", ""))
		if kind != "" and known.has(like) and not _fresh.buildings.has(kind):
			mod.units[kind] = _read_unit(pair[1], like)
	for pair in _pairs(raw, "buildings"):
		if not _fresh.get("buildings", {}).has(pair[0]):
			continue
		var change := {}
		if _is_number(pair[1].get("cost")):
			change.cost = int(clampf(pair[1].cost, 10, 9000))
		if _words(pair[1].get("name"), 18) != "":
			change.name = _words(pair[1].name, 18)
		mod.buildings[pair[0]] = change

	if mod.name == "":
		mod.problem = "That mod has no name."
	elif mod.countries.is_empty() and mod.colors.is_empty() and mod.modes.is_empty() \
			and mod.units.is_empty() and mod.buildings.is_empty():
		mod.problem = "There is nothing in that mod that Bloomtide can use."
	return mod


static func _read_country(raw: Dictionary) -> Dictionary:
	var flag := _colors(raw.get("flag"), [Color("8a5a9c"), Color("f4efe0")])
	var cheaper := []
	if raw.get("cheaper") is Array:
		for kind in raw.cheaper.slice(0, 20):
			cheaper.append(_plain(str(kind).to_lower(), 16))
	var discount := 0.0
	if _is_number(raw.get("discount")):
		discount = clampf(raw.discount, 0.0, 75.0)
	var bonus := 0
	if _is_number(raw.get("bonus_money")):
		bonus = int(clampf(raw.bonus_money, 0, 10000))
	var country := {"perk": _words(raw.get("about"), 48), "main": flag[0], "second": flag[1],
			"cheaper": cheaper, "price": 1.0 - discount / 100.0, "bonus": bonus}
	if raw.get("super") is String and raw.super in ["silo", "weather"]:
		country.super = raw.super
	return {"country": country, "land": _colors(raw.get("land"), _fresh.lands["Brackenfell"] if _fresh.has("lands") else Team.LANDS["Brackenfell"])}


static func _read_mode(raw: Dictionary) -> Dictionary:
	var modes: Dictionary = _fresh.get("modes", EnemyBase.MODES)
	var like := str(raw.get("like", "Normal"))
	var mode: Dictionary = modes[like if modes.has(like) else "Normal"].duplicate()
	mode.about = _words(raw.get("about"), 44)
	for key in MODE_LIMITS:
		if _is_number(raw.get(key)):
			var value := clampf(raw[key], MODE_LIMITS[key][0], MODE_LIMITS[key][1])
			mode[key] = int(value) if mode[key] is int else value
	return mode


static func _read_unit(raw: Dictionary, like: String) -> Dictionary:
	var unit := {"like": like, "look": {}}
	if _words(raw.get("name"), 16) != "":
		unit.name = _words(raw.name, 16)
	if _words(raw.get("about"), 28) != "":
		unit.info = _words(raw.about, 28)
	for key in UNIT_LIMITS:
		if not _is_number(raw.get(key)):
			continue
		var value := clampf(raw[key], UNIT_LIMITS[key][0], UNIT_LIMITS[key][1])
		if key == "cost":
			unit.cost = int(value)
		else:
			unit.look[key] = value
	if _is_color(raw.get("color")):
		unit.look.color = Color.from_string(raw.color, Color.WHITE)
	return unit


## The named entries of one part of a mod, as [key, dictionary] pairs.
static func _pairs(raw: Dictionary, part: String) -> Array:
	var pairs := []
	if raw.get(part) is Dictionary:
		for key in raw[part]:
			if raw[part][key] is Dictionary and pairs.size() < MAX_EACH:
				pairs.append([str(key), raw[part][key]])
	return pairs


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func _is_color(value: Variant) -> bool:
	return value is String and Color.html_is_valid(value)


static func _colors(value: Variant, otherwise: Array) -> Array:
	var colors := otherwise.duplicate()
	if value is Array:
		for i in mini(value.size(), colors.size()):
			if _is_color(value[i]):
				colors[i] = Color.from_string(value[i], Color.WHITE)
	return colors


## One short line of text to show.
static func _words(value: Variant, longest: int) -> String:
	return value.strip_escapes().strip_edges().left(longest) if value is String else ""


## Only letters, numbers and _: safe as a file name.
static func _plain(text: String, longest: int) -> String:
	var plain := ""
	for letter in text.left(200):
		if letter in "abcdefghijklmnopqrstuvwxyz0123456789_":
			plain += letter
	return plain.left(longest)
