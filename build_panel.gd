extends CanvasLayer
## The build panel on the right, plus placing buildings and commanding tanks with the mouse.

const Building := preload("res://building.gd")
const Team := preload("res://team_style.gd")
const Truck := preload("res://pangolin_truck.gd")
const Tank := preload("res://cobble_tank.gd")
const Nibbler := preload("res://nibbler_hauler.gd")
const Boat := preload("res://blocky_boat.gd")
static var BOATS := ["minnow", "walrus", "ferry", "raft"]
const Person := preload("res://blocky_person.gd")
const Dog := preload("res://blocky_dog.gd")
const Commander := preload("res://commander.gd")
const TabIcon := preload("res://tab_icon.gd")
const Mods := preload("res://mods.gd")
const Strike := preload("res://super_strike.gd")
const Sfx := preload("res://sfx.gd")
const Voice := preload("res://voice.gd")
const Ferry := preload("res://ferry.gd")
const Raft := preload("res://raft.gd")
const CALL_RANGE := 70.0 ## With a ferry picked, your things this close can be called aboard.
const QUEUE_LIMIT := 5 ## How many of one unit can wait in line.
const WARN_AGAIN := 15.0 ## Seconds before the same "under attack" warning comes again.
const SHOW_DANGER := 8.0 ## Seconds the panel shows "under attack" after a hit.
const STRIKES := {"silo": "Mega Nuke", "weather": "Hail Twister", "curtain": "Iron Curtain", "teleport": "Teleport"}
const STRIKE_LIMIT := {"silo": 3, "weather": 1, "curtain": 1, "teleport": 1}
static var PEOPLE := ["sprout", "lobber", "mender", "dog"]
const SQUAD_RANGE := 12.0
static var TABS := {
	"build": {"hint": "Buildings", "items": ["sunbloom", "refinery", "hall", "mill"]},
	"defend": {"hint": "Defenses", "items": ["thorn", "urchin", "wall", "silo", "curtain", "weather", "teleport"]},
	"people": {"hint": "People", "items": ["sprout", "lobber", "mender", "dog"]},
	"drive": {"hint": "Vehicles and boats", "items": ["hauler", "tank", "minnow", "walrus", "ferry", "raft"]},
}
static var UNITS := {
	"hauler": {"name": "Nibbler", "info": "Hauls ore for money", "cost": 400, "power": 0, "size": Vector3(3.4, 2.6, 5.5)},
	"tank": {"name": "Cobble", "info": "Blocky tank", "cost": 700, "power": 0, "size": Vector3(3.6, 2.6, 5.5)},
	"minnow": {"name": "Minnow", "info": "Quick gunboat", "cost": 450, "power": 0, "size": Vector3(2.6, 2.4, 5.2)},
	"walrus": {"name": "Walrus", "info": "Heavy, long reach", "cost": 1000, "power": 0, "size": Vector3(4.2, 3.4, 8.2)},
	"ferry": {"name": "Otter Ferry", "info": "Carries units and your truck", "cost": 600, "power": 0, "size": Vector3(4.6, 2.4, 9.4)},
	"raft": {"name": "Lily Raft", "info": "Floating base: build on it", "cost": 900, "power": 0, "size": Vector3(12.0, 2.0, 15.0)},
	"sprout": {"name": "Sprout", "info": "Cheap, quick shots", "cost": 100, "power": 0, "size": Vector3(1.3, 2.3, 1.6)},
	"lobber": {"name": "Lobber", "info": "Slow, big blasts", "cost": 250, "power": 0, "size": Vector3(1.3, 2.3, 1.6)},
	"mender": {"name": "Mender", "info": "Heals units nearby", "cost": 200, "power": 0, "size": Vector3(1.3, 2.3, 1.6)},
	"dog": {"name": "Dog", "info": "Super fast, bites people", "cost": 150, "power": 0, "size": Vector3(1.1, 1.8, 1.9)},
}
signal news(text: String, big: bool) ## For a friend playing along.

const PANEL_WIDTH := 290.0
const LANDING_RANGE := 45.0 ## A boat this close lets you build on a small island.
const COMMANDER_BACK := 5.0 ## Seconds before a knocked out Commander returns.
const GRID := 1.0
const GROUND_LAYER := 1

@export var credits := 2000.0 ## Money you start with.
@export var storage := 3000.0 ## Most money you can hold without a refinery.
@export var storage_per_refinery := 2000.0
@export var base_income := 2 ## A trickle, so you can never get completely stuck.
@export var build_radius := 45.0
@export var boat_radius := 110.0 ## Boats may be placed further away.
@export var truck_path: NodePath
@export var scatter_path: NodePath

var power := 0
var income := 0
var placing := ""
var cards := {}
var tab := "build"
var _tabs := {}
var _prices := {}
var aiming := false
var aim_kind := "" ## Which superweapon is being aimed.
var _send_from = null ## Teleport: where the units were picked, before choosing where they go.
var _strike_buttons := {}
var _ring: MeshInstance3D
var _studios: Array[SubViewport] = []
var _style_seen := -1
var _title: Label
var counts := {}
var helping := false ## True while doing something a friend asked for.
var friend_unit: Tank
var commander: Commander ## You, unless you play as a Builder.
var _builders := [] # player ids without a Commander
var _knocked_out := [] # player ids whose Commander is on the way back

var selected: Tank
var _trained := 0
var _truck: Truck
var _scatter: Node3D
var _ghost: Node3D
var _ghost_ok := false
var _ghost_problem := ""
var _mouse := Vector2.ZERO
var _note := ""
var _note_time := 0.0
var _good: StandardMaterial3D
var _bad: StandardMaterial3D
var _money_label: Label
var _money_bar: ProgressBar
var _flash := 0.0
var _power_label: Label
var _status: Label
var _danger: Label
var _hit_at := {} # when you, or each ally, was last hit
var _warned_at := {}
var _jobs := [] # things being built or trained: {kind, lane, left, total, auto}
var _ready_kinds := {} # buildings and boats that are done and wait to be placed
var _charged := {} # superweapons that were ready last time we looked


func _ready() -> void:
	add_to_group("build_panel")
	Mods.apply({"units": UNITS, "people": PEOPLE, "boats": BOATS, "tabs": TABS})
	_truck = get_node(truck_path)
	_scatter = get_node(scatter_path)
	_good = _ghost_material(Color(0.35, 1.0, 0.65, 0.5))
	_bad = _ghost_material(Color(1.0, 0.3, 0.25, 0.5))
	_build_ui()
	_truck.unfolded.connect(_on_unfolded)
	_truck.blocked.connect(_say.bind("Not enough room to unfold here."))
	var timer := Timer.new()
	timer.timeout.connect(func(): earn(base_income + income))
	add_child(timer)
	timer.start(1.0)


func _process(delta: float) -> void:
	_note_time -= delta
	_flash = maxf(_flash - delta * 2.0, 0.0)
	_tick_jobs(delta)
	_refresh()


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_N:
		aim_strike()
		return
	if aiming:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_launch_strike()
			get_viewport().set_input_as_handled()
			return
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT) \
				or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE):
			_stop_aiming()
			get_viewport().set_input_as_handled()
			return
	# Once the truck is a factory, B builds boats.
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_B and _base_ready():
		_quick_boat("walrus" if event.shift_pressed else "minnow")
		get_viewport().set_input_as_handled()
		return
	if placing == "":
		_command(event)
		return
	var handled := true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_place()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		cancel()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		cancel()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		_ghost.rotation.y += PI / 2.0
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if aiming:
		var mark := _point_at(GROUND_LAYER)
		_ring.visible = not mark.is_empty()
		if not mark.is_empty():
			_ring.global_position = mark.position + Vector3.UP * 0.3
			var reach := {"silo": Strike.BLAST, "curtain": Strike.CURTAIN_REACH, "teleport": Strike.TELEPORT_REACH}
			_ring.scale = Vector3.ONE * reach.get(aim_kind, 9.0) / 9.0
	if selected:
		var aim := _point_at(GROUND_LAYER | Building.BUILDING_LAYER)
		if not selected.is_attacking() and not aim.is_empty() and aim.collider != selected:
			selected.aim_at(aim.position)
	if placing == "":
		return
	if not _base_ready():
		cancel()
		return
	_move_ghost()


## Switches between a Commander you walk around with and a Builder with no character.
func play_as_commander(yes: bool) -> void:
	Commander.wanted = yes
	_truck.drives_itself = not yes
	if not yes:
		var camera := get_viewport().get_camera_3d()
		if camera.has_method("set_home"):
			camera.set_home(_truck)
	if Team.guest:
		get_node("/root/Online").ask("play_as", [yes])
	else:
		set_commander(1, yes)


## The host gives a player their Commander, or takes it away.
func set_commander(player_id: int, yes: bool) -> void:
	_builders.erase(player_id)
	if not yes:
		_builders.append(player_id)
		remove_commander(player_id)
	elif find_commander(player_id) == null and not _knocked_out.has(player_id):
		spawn_commander(player_id)


## Puts a player's Commander beside the truck. The host does this for everyone.
func spawn_commander(player_id := 1) -> void:
	var person := Commander.new()
	person.player_id = player_id
	person.look = 0 if player_id == 1 else get_node("/root/Online").friends.find(player_id) + 1
	person.truck = _truck
	person.position = Commander.spot_near(_truck)
	person.died.connect(_on_commander_lost.bind(player_id))
	get_parent().add_child(person)
	if player_id == 1:
		take_commander(person)


## From now on, this one is you.
func take_commander(person: Commander) -> void:
	commander = person
	person.mine = true
	person.truck = _truck
	person.says.connect(_say)
	var camera := get_viewport().get_camera_3d()
	if camera.has_method("set_home"):
		camera.set_home(person)


func find_commander(player_id: int) -> Commander:
	for person in get_tree().get_nodes_in_group("commander"):
		if person.player_id == player_id and not person.is_queued_for_deletion():
			return person
	return null


## When a friend leaves the game, so does their Commander.
func remove_commander(player_id: int) -> void:
	var person := find_commander(player_id)
	if person:
		person.remove_from_group("player")
		person.queue_free()


func _on_commander_lost(player_id: int) -> void:
	var text := "You were knocked out! Back in %d seconds." % int(COMMANDER_BACK)
	if player_id == 1:
		_say(text)
	else:
		get_node("/root/Online").tell(player_id, text)
	_knocked_out.append(player_id)
	create_tween().tween_callback(_commander_back.bind(player_id)).set_delay(COMMANDER_BACK)


func _commander_back(player_id: int) -> void:
	_knocked_out.erase(player_id)
	var online := get_node_or_null("/root/Online")
	if not _builders.has(player_id) and (player_id == 1 or online and online.friends.has(player_id)):
		spawn_commander(player_id)


## The superweapon of this kind that is closest to ready.
func _super_building(kind: String) -> Building:
	var best: Building = null
	for building in get_tree().get_nodes_in_group("super"):
		if building.kind == kind and (best == null or building.charge > best.charge):
			best = building
	return best


## Starts choosing where a superweapon should strike. With no kind (the N key),
## it picks the next one that is ready.
func aim_strike(kind := "") -> void:
	if kind == "":
		var ready := []
		for which in Team.super_weapons():
			var source := _super_building(which)
			if source and source.charge >= 1.0:
				ready.append(which)
		if ready.is_empty():
			for which in Team.super_weapons():
				if _super_building(which):
					_say("The %s is still charging." % STRIKES[which])
					return
			_say("Build a %s first (shield tab)." % Building.CATALOG[Team.super_weapons()[0]].name)
			return
		# Pressing N again moves on to the next ready one, then stops.
		var next := ready.find(aim_kind) + 1 if aiming else 0
		if next >= ready.size():
			_stop_aiming()
			return
		kind = ready[next]
	elif aiming and aim_kind == kind:
		_stop_aiming()
		return
	var source := _super_building(kind)
	if source == null:
		_say("Build a %s first (shield tab)." % Building.CATALOG[kind].name)
	elif source.charge < 1.0:
		_say("The %s is still charging." % STRIKES[kind])
	else:
		cancel()
		aiming = true
		aim_kind = kind
		_send_from = null


func _stop_aiming() -> void:
	aiming = false
	aim_kind = ""
	_send_from = null
	_ring.visible = false


func _launch_strike() -> void:
	var source := _super_building(aim_kind)
	var mark := _point_at(GROUND_LAYER)
	if source == null or mark.is_empty():
		_stop_aiming()
		return
	var from = null
	if aim_kind == "teleport":
		if _send_from == null: # first click picks the units, the second where they go
			_send_from = mark.position
			return
		if _is_water(mark.position, 2.0):
			_say("Pick a spot on land.")
			return
		from = _send_from
	if Team.guest:
		_ask("strike", [mark.position, aim_kind, from])
	else:
		strike_at(mark.position, aim_kind, from)
	_stop_aiming()


## `from` is where a teleport picks up its units.
func strike_at(point: Vector3, kind := "", from = null) -> void:
	if kind == "":
		kind = Team.super_weapons()[0]
	var source := _super_building(kind)
	if source == null or source.charge < 1.0:
		return
	source.charge = 0.0
	var strike := Strike.new()
	get_parent().add_child(strike)
	if not from is Vector3:
		from = source.global_position + Vector3.UP * Building.CATALOG[kind].size.y * 0.4
	strike.launch(kind, from, point)
	_say("%s %s!" % [STRIKES[kind], "raised" if kind == "curtain" else "done" if kind == "teleport" else "launched"])


## Sends an order to the friend's computer that runs the game.
func _ask(what: String, data: Array) -> void:
	get_node("/root/Online").ask(what, data)


func _refresh_strike() -> void:
	if aiming and _super_building(aim_kind) == null:
		_stop_aiming()
	for kind in _strike_buttons:
		var button: Button = _strike_buttons[kind]
		var source := _super_building(kind)
		button.visible = source != null
		if source == null:
			continue
		button.disabled = source.charge < 1.0
		if source.charge >= 1.0 and _charged.has(kind) and not _charged[kind]:
			Voice.say("super_ready")
			_say("%s is ready!" % STRIKES[kind])
		_charged[kind] = source.charge >= 1.0
		if aiming and aim_kind == kind:
			button.text = "Click the target" if kind != "teleport" else "Click the units" if _send_from == null else "Click where to send them"
		elif source.charge < 1.0:
			button.text = "%s  %d%%" % [STRIKES[kind], int(source.charge * 100.0)]
		else:
			button.text = "%s %s  (N)" % ["Raise" if kind == "curtain" else "Use" if kind == "teleport" else "Launch", STRIKES[kind]]


func choose(kind: String) -> void:
	var problem := _why_not(kind)
	if problem != "":
		_say(problem)
		if _base_ready() and credits < _item(kind).cost:
			_flash = 1.0
			Voice.say("no_money")
		return
	cancel()
	if UNITS.has(kind) and not BOATS.has(kind):
		if build_time(kind) > 0.0:
			_start_job(kind, false)
		else:
			buy(kind)
		return
	if not _ready_kinds.has(kind) and build_time(kind) > 0.0:
		_start_job(kind, false)
		return
	placing = kind
	if BOATS.has(kind):
		_ghost = _new_unit(kind)
	else:
		_ghost = Building.new()
		_ghost.kind = kind
	_ghost.preview = true
	_ghost.visible = false
	get_parent().add_child(_ghost)


func buy(kind: String) -> void:
	if Team.guest:
		_ask("buy", [kind])
		return
	if not UNITS.has(kind) or BOATS.has(kind):
		return
	var problem := _why_not(kind)
	if problem != "":
		_say(problem)
	else:
		_buy_unit(kind)


func cancel() -> void:
	placing = ""
	_ghost_ok = false
	if _ghost:
		_ghost.queue_free()
		_ghost = null


func _item(kind: String) -> Dictionary:
	var item: Dictionary = (UNITS[kind] if UNITS.has(kind) else Building.CATALOG[kind]).duplicate()
	item.cost = Team.price(kind, item.cost)
	return item


func _new_unit(kind: String) -> Tank:
	var unit := _plain_unit(_like(kind))
	unit.set_meta("kind", kind)
	Mods.dress(unit, UNITS[kind])
	return unit


## The kind a unit from a mod is based on. For everything else, the kind itself.
func _like(kind: String) -> String:
	return UNITS[kind].get("like", kind)


func _plain_unit(kind: String) -> Tank:
	match kind:
		"hauler": return Nibbler.new()
		"sprout", "lobber", "mender": return Person.new(kind)
		"dog": return Dog.new()
		"minnow": return Boat.new()
		"walrus": return Boat.new(true)
		"ferry": return Ferry.new()
		"raft": return Raft.new()
	return Tank.new()


func _is_water(point: Vector3, margin := 0.0) -> bool:
	for lake in get_tree().get_nodes_in_group("water"):
		if lake.contains(point, margin):
			return true
	return false


## 0 for the big island, 1 and up for the small ones, -1 for water.
func _land_at(point: Vector3) -> int:
	var lake := get_tree().get_first_node_in_group("water")
	return lake.land_at(point) if lake else 0


func _boat_near(point: Vector3) -> bool:
	for boat in get_tree().get_nodes_in_group("boat"):
		if boat.is_in_group("player") and boat.global_position.distance_to(point) < LANDING_RANGE:
			return true
	return false


## Builds a boat where the mouse points at water, or else on the water nearest the factory.
func _quick_boat(kind: String) -> void:
	cancel()
	var problem := _why_not(kind)
	if problem != "":
		_say(problem)
		if _base_ready() and credits < _item(kind).cost:
			_flash = 1.0
			Voice.say("no_money")
		return
	if not _ready_kinds.has(kind) and build_time(kind) > 0.0:
		_start_job(kind, true)
		return
	_ready_kinds.erase(kind)
	var size: Vector3 = _item(kind).size
	var margin := size.z / 2.0 + 1.0
	var want := _truck.global_position
	var hit := _point_at(GROUND_LAYER)
	if not hit.is_empty() and _is_water(hit.position, margin) \
			and hit.position.distance_to(want) < boat_radius:
		want = hit.position
	var seas := get_tree().get_nodes_in_group("water")
	if seas.is_empty():
		_say("There is no water here.")
		return
	var box := BoxShape3D.new()
	box.size = Vector3(size.z + 1.0, size.y, size.z + 1.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = Building.BUILDING_LAYER
	for i in 40: # widen the search until there is a free spot
		var away := Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * 3.0 * sqrt(i)
		var spot: Vector3 = seas[0].nearest_water(want + away, margin)
		query.transform = Transform3D(Basis(), spot + Vector3.UP * size.y / 2.0)
		if _truck.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			_launch(kind, Transform3D(Basis(), spot))
			return
	_say("The water is too crowded here.")


func _launch(kind: String, at: Transform3D) -> void:
	if Team.guest:
		_ask("build", [kind, at])
		return
	var item := _item(kind)
	var boat := _new_unit(kind)
	boat.transform = at
	boat.died.connect(_on_unit_lost.bind(kind, boat))
	get_parent().add_child(boat)
	credits -= item.cost
	counts[kind] = counts.get(kind, 0) + 1
	Sfx.play("splash", at.origin)
	_select(boat)
	_say("%s launched. Click the water to sail it." % item.name)


func _order_drive(point: Vector3) -> void:
	if selected is Ferry and not _is_water(point):
		_say("Only the player who opened the game can use ferries for now." if Team.guest else selected.drop_off(point))
	elif selected is Boat and not _is_water(point):
		_say("Boats can only go on water.")
	elif not selected is Boat and _is_water(point):
		_say("That unit cannot cross water.")
	elif not selected is Boat and _land_at(point) != _land_at(selected.global_position):
		_say("That is another island. Only boats can cross the water.")
	else:
		var squad := _squad()
		for i in squad.size():
			var away := Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * 1.5 * sqrt(i)
			if Team.guest:
				_ask("drive", [squad[i].get_meta("net_id"), point + away])
			else:
				squad[i].drive_to(point + away)


func capacity() -> float:
	return storage + storage_per_refinery * counts.get("refinery", 0)


func earn(amount: float) -> void:
	if Team.guest:
		return # the host keeps the money
	credits = minf(credits + amount, maxf(capacity(), credits))


func _buy_unit(kind: String) -> void:
	if PEOPLE.has(kind):
		_train(kind)
		return
	var unit := _spawn_unit(kind, _truck.global_position, _truck.rotation.y, 7.5)
	if unit == null:
		_say("No room beside the factory.")
		return
	credits -= _item(kind).cost
	if _like(kind) == "tank":
		_select(unit)
		_say("%s ready. Click the ground to drive it." % UNITS[kind].name)
	else:
		_say("%s ready. It finds ore by itself." % UNITS[kind].name)


## People walk out of a barracks and line up in front of it.
func _train(kind: String) -> void:
	for barracks in get_tree().get_nodes_in_group("barracks"):
		var person := _spawn_unit(kind, barracks.global_position, barracks.rotation.y + PI, 6.5)
		if person == null:
			continue
		credits -= _item(kind).cost
		var place := _trained % 12
		_trained += 1
		person.drive_to(barracks.to_global(Vector3((place % 4) * 2.0 - 3.0, 0, 11.0 + (place / 4) * 2.0)))
		_say("%s trained. Click it to command the squad." % UNITS[kind].name)
		return
	_say("No room outside the barracks.")


## People close to the selected person follow the same orders.
func _squad() -> Array:
	var squad: Array = [selected]
	if selected is Person:
		for friend in get_tree().get_nodes_in_group("player"):
			if friend is Person and not friend is Commander and friend != selected and not friend.has_meta("ally") \
					and friend.global_position.distance_to(selected.global_position) < SQUAD_RANGE:
				squad.append(friend)
	return squad


func show_tab(which: String) -> void:
	tab = which
	for name in _tabs:
		_tabs[name].set_pressed_no_signal(name == tab)
		for kind in TABS[name].items:
			cards[kind].visible = name == tab and (not STRIKES.has(kind) or Team.super_weapons().has(kind))


## Rolls a unit out of a building's door, or the nearest side with room.
func _spawn_unit(kind: String, center: Vector3, yaw: float, away: float) -> Tank:
	var box := BoxShape3D.new()
	box.size = Vector3(3.6, 2.0, 6.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = Building.BUILDING_LAYER
	for turn in [0, 1, -1, 2, -2, 3, -3, 4]:
		var facing := Basis(Vector3.UP, yaw + turn * PI / 4.0)
		var spot := center - facing.z * away + Vector3.UP * 0.2
		if _is_water(spot, -1.5):
			continue
		query.transform = Transform3D(facing, spot + Vector3.UP * 1.3)
		if not _truck.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			continue
		var unit := _new_unit(kind)
		unit.transform = Transform3D(facing, spot)
		get_parent().add_child(unit)
		Sfx.play("ready", spot)
		if _like(kind) == "hauler":
			unit.delivered.connect(earn)
		counts[kind] = counts.get(kind, 0) + 1
		unit.died.connect(_on_unit_lost.bind(kind, unit))
		return unit
	return null


func _select(tank: Tank) -> void:
	if helping:
		friend_unit = tank
		return
	if selected:
		selected.set_selected(false)
	selected = tank
	if selected:
		selected.set_selected(true)
		var camera := get_viewport().get_camera_3d()
		if camera.has_method("follow"):
			camera.follow(selected)


func _on_building_lost(kind: String) -> void:
	var item := _item(kind)
	counts[kind] -= 1
	power -= item.power
	income -= item.income
	credits = minf(credits, capacity())
	warn("%s was destroyed!" % item.name)


## Something of yours ("") or of an ally (its name) was hit.
func under_attack(ally: String, where: Vector3) -> void:
	get_tree().call_group("mini_map", "ping", where)
	var now := Time.get_ticks_msec() / 1000.0
	_hit_at[ally] = now
	if now - float(_warned_at.get(ally, -100.0)) < WARN_AGAIN:
		return
	_warned_at[ally] = now
	if ally == "":
		warn("You are under attack!")
	else:
		warn("Your ally %s is under attack!" % ally)
	Sfx.play("alarm")
	Voice.say("under_attack" if ally == "" else "ally_attacked")


## Tells you, and a friend who plays along.
func warn(text: String) -> void:
	news.emit(text, false)
	_note = text
	_note_time = 3.0


func _on_unit_lost(kind: String, unit: Tank) -> void:
	counts[kind] -= 1
	if selected == unit:
		_select(null) # let go before it disappears
	warn("A %s was destroyed!" % UNITS[kind].name)


## Big message in the middle of the screen.
func announce(text: String) -> void:
	news.emit(text, true)
	Sfx.play("win" if "win" in text else "down" if "ALLY" in text else "boom")
	var line := "you_win" if "win" in text else "ally_lost" if "ALLY" in text else "enemy_destroyed" if "DESTROYED" in text else ""
	if line != "":
		Voice.say(line)
	var banner := _label(self, text, 44, Color("f3e3c3"))
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.offset_right = -PANEL_WIDTH
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_theme_color_override("font_outline_color", Color("1b232b"))
	banner.add_theme_constant_override("outline_size", 14)
	await get_tree().create_timer(6.0).timeout
	banner.queue_free()


## What the mouse points at on the given layers; empty when over nothing.
func _point_at(layers: int) -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {}
	var from := camera.project_ray_origin(_mouse)
	var ray := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(_mouse) * 1000.0, layers)
	for giant in get_tree().get_nodes_in_group("see_through"):
		ray.exclude += [giant.get_rid()]
	return camera.get_world_3d().direct_space_state.intersect_ray(ray)


func _command(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hit := _point_at(GROUND_LAYER | Building.BUILDING_LAYER)
		if hit.is_empty():
			return
		if hit.collider.is_in_group("enemy"):
			if not selected:
				return
			for unit in _squad():
				if Team.guest:
					_ask("attack", [unit.get_meta("net_id"), hit.collider.get_meta("net_id")])
				else:
					unit.attack(hit.collider)
			_say("Attacking!")
			return
		var rider := _rider(hit.collider)
		if hit.collider.has_meta("ally"):
			_say("That belongs to your ally %s." % hit.collider.get_meta("ally"))
		elif selected is Ferry and rider and rider.global_position.distance_to(selected.global_position) < CALL_RANGE:
			_board(selected, rider)
		elif hit.collider is Ferry and selected and not selected is Boat:
			for unit in _squad():
				_board(hit.collider, unit)
		elif hit.collider is Commander:
			_say("That is you! Walk with WASD." if hit.collider == commander else "That is your friend.")
		elif hit.collider is Tank:
			_select(hit.collider)
		elif selected and hit.collider.collision_layer & GROUND_LAYER:
			_order_drive(hit.position)
	elif event is InputEventKey and event.pressed and selected:
		if event.physical_keycode == KEY_G:
			if Team.guest:
				_ask("fire", [selected.get_meta("net_id"), selected._aim])
			else:
				selected.fire()
		elif event.physical_keycode == KEY_ESCAPE:
			_select(null)
		elif event.physical_keycode == KEY_I and selected is Ferry and not Team.guest:
			if credits < Ferry.ISLAND_COST:
				_say("A new island costs $%d." % Ferry.ISLAND_COST)
				Voice.say("no_money")
				_flash = 1.0
			else:
				var said: String = selected.raise_island()
				if said.begins_with("A new"):
					credits -= Ferry.ISLAND_COST
					Voice.say("construction_complete")
				_say(said)
		elif event.physical_keycode == KEY_U and selected is Ferry and not Team.guest:
			_say(selected.drop_off(selected.global_position))



func _base_ready() -> bool:
	return _truck.state == Truck.State.FACTORY


## Empty text means it can be built.
func _why_not(kind: String) -> String:
	var item := _item(kind)
	if not _base_ready():
		return "Unfold your truck first (press F)."
	if credits < item.cost:
		return "Not enough money: %s costs %d." % [item.name, item.cost]
	if STRIKES.has(kind) and counts.get(kind, 0) >= STRIKE_LIMIT[kind]:
		return "You can only have %d of the %s." % [STRIKE_LIMIT[kind], item.name]
	if PEOPLE.has(kind) and counts.get("hall", 0) < 1:
		return "Build a Burrow Barracks first."
	if power + item.power < 0:
		return "Not enough power. Build a Sunbloom."
	return ""


func _move_ghost() -> void:
	_ghost_ok = false
	_ghost_problem = "Point at the ground."
	var camera := get_viewport().get_camera_3d()
	var over_panel := _mouse.x > get_viewport().get_visible_rect().size.x - PANEL_WIDTH
	_ghost.visible = false
	if camera == null or over_panel:
		return
	var space := camera.get_world_3d().direct_space_state
	var from := camera.project_ray_origin(_mouse)
	var ray := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(_mouse) * 1000.0, GROUND_LAYER)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.9:
		return
	var spot: Vector3 = hit.position
	spot.x = snappedf(spot.x, GRID)
	spot.z = snappedf(spot.z, GRID)
	var raft := _raft_at(spot) if not BOATS.has(placing) else null
	if raft: # buildings snap onto the raft's deck
		spot = raft.build_spot()
		_ghost.global_rotation.y = raft.global_rotation.y
	_ghost.global_position = spot
	_ghost.visible = true

	_ghost_problem = _spot_problem(placing, _ghost.global_transform)
	if _ghost_problem == "":
		_ghost_problem = _why_not(placing)
	_ghost_ok = _ghost_problem == ""
	_ghost.tint(_good if _ghost_ok else _bad)


## Why this cannot stand here; empty text means it can.
func _spot_problem(kind: String, at: Transform3D) -> String:
	var spot := at.origin
	var size: Vector3 = _item(kind).size
	var raft := _raft_at(spot) if not BOATS.has(kind) else null
	if raft:
		return raft.why_not(size)
	var box := BoxShape3D.new()
	box.size = size * Vector3(0.98, 1.0, 0.98)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(at.basis, spot + Vector3.UP * size.y / 2.0)
	query.collision_mask = Building.BUILDING_LAYER
	var boat := BOATS.has(kind)
	var reach := maxf(size.x, size.z) / 2.0
	if boat and not _is_water(spot, reach):
		return "Boats can only go in the water."
	var giant := kind == "silo" # too big for the island, so it may stand in the sea
	if not boat and not giant and _is_water(spot, -reach):
		return "Buildings cannot go in the water."
	if not boat and _land_at(spot) > 0 and _land_at(spot) != _land_at(_truck.global_position):
		if not _boat_near(spot):
			return "Sail a boat to this island first. Then you can build here."
	elif spot.distance_to(_truck.global_position) > (boat_radius if boat else build_radius + (reach if giant else 0.0)):
		return "Too far from your factory."
	if _on_ore(at, size):
		return "That would cover the ore."
	var blocking := _truck.get_world_3d().direct_space_state.intersect_shape(query, 8)
	if not blocking.is_empty():
		if blocking.all(func(hit): return hit.collider is Commander):
			return "A Commander is standing there. Walk away first."
		return "Something is in the way."
	return ""


func _on_ore(at: Transform3D, size: Vector3) -> bool:
	var to_box := at.affine_inverse()
	for lump in get_tree().get_nodes_in_group("ore"):
		var local: Vector3 = to_box * lump.global_position
		if absf(local.x) < size.x / 2.0 + 0.8 and absf(local.z) < size.z / 2.0 + 0.8:
			return true
	return false


func _place() -> void:
	_move_ghost()
	if not _ghost_ok:
		_say(_ghost_problem)
		return
	var kind := placing
	var at := _ghost.transform
	if not Team.guest and _why_not(kind) != "":
		_say(_why_not(kind))
		return
	_ready_kinds.erase(kind)
	if Team.guest:
		_ask("build", [kind, at])
		if kind != "wall":
			cancel()
		return
	if BOATS.has(kind):
		cancel() # its ghost floats where the boat goes
	build(kind, at)
	# Keep going with walls, since you usually want several.
	if kind != "wall" or _why_not(kind) != "":
		cancel()


## Puts a building or boat in the world and pays for it.
func build(kind: String, at: Transform3D) -> void:
	if not BOATS.has(kind) and not Building.CATALOG.has(kind):
		return
	if STRIKES.has(kind) and not Team.super_weapons().has(kind):
		return
	var problem := _why_not(kind)
	if problem == "":
		problem = _spot_problem(kind, at)
	if problem != "":
		_say(problem)
		return
	if BOATS.has(kind):
		_launch(kind, at)
		return
	Sfx.play("build", at.origin)
	var item := _item(kind)
	var building := Building.new()
	building.kind = kind
	building.transform = at
	building.destroyed.connect(_on_building_lost.bind(kind))
	get_parent().add_child(building)
	var raft := _raft_at(at.origin)
	if raft and raft.why_not(item.size) == "":
		raft.carry(building)
	credits -= item.cost
	power += item.power
	income += item.income
	counts[kind] = counts.get(kind, 0) + 1
	_scatter.clear_area(building.global_position, maxf(item.size.x, item.size.z) * 0.6)
	if kind == "refinery": # its first Nibbler is part of the price
		_spawn_unit("hauler", building.global_position, building.rotation.y + PI, 7.0)
	_say("%s built." % item.name)


func _on_unfolded() -> void:
	_scatter.clear_area(_truck.global_position, 4.4)


## Seconds it takes to build or train something. Walls are instant.
func build_time(kind: String) -> float:
	if kind == "wall":
		return 0.0
	var cost := float(_item(kind).cost)
	if BOATS.has(kind):
		return clampf(cost / 120.0, 3.0, 12.0)
	if UNITS.has(kind):
		return clampf(cost / 150.0, 1.5, 10.0)
	return clampf(cost / 100.0, 3.0, 25.0)


## Buildings wait for each other, and so do boats, people and vehicles.
func _lane(kind: String) -> String:
	if BOATS.has(kind):
		return "boat"
	if PEOPLE.has(kind):
		return "people"
	if UNITS.has(kind):
		return "vehicle"
	return "build"


func _start_job(kind: String, auto: bool) -> void:
	var lane := _lane(kind)
	var waiting := _jobs.filter(func(job): return job.kind == kind).size()
	var name: String = _item(kind).name
	if (lane == "build" or lane == "boat") and waiting > 0:
		_say("Still building the %s. Right click its card to stop." % name)
		return
	if waiting >= QUEUE_LIMIT:
		_say("Only %d can wait in line." % QUEUE_LIMIT)
		return
	var busy := _jobs.any(func(job): return job.lane == lane)
	var time := build_time(kind)
	_jobs.append({"kind": kind, "lane": lane, "left": time, "total": time, "auto": auto})
	var unit := lane == "people" or lane == "vehicle"
	Voice.say("training" if unit else "building")
	if busy:
		_say("%s waits in line." % name)
	else:
		_say("%s %s... (%d seconds)" % ["Training" if unit else "Building", name, ceili(time)])


## Right click a card: takes the last one of it out of the line.
func stop_job(kind: String) -> void:
	for i in range(_jobs.size() - 1, -1, -1):
		if _jobs[i].kind == kind:
			_jobs.remove_at(i)
			_say("Stopped the %s." % _item(kind).name)
			return
	if _ready_kinds.has(kind):
		_ready_kinds.erase(kind)
		if placing == kind:
			cancel()
		_say("Put away the %s." % _item(kind).name)


func _tick_jobs(delta: float) -> void:
	if not _base_ready():
		return # nothing gets built while the truck drives
	var started := {}
	for job in _jobs.duplicate():
		if started.has(job.lane):
			continue
		started[job.lane] = true
		job.left = maxf(job.left - delta, 0.0)
		if job.left <= 0.0:
			_finish_job(job)


func _finish_job(job: Dictionary) -> void:
	var kind: String = job.kind
	var name: String = _item(kind).name
	if job.lane == "build" or job.lane == "boat":
		_jobs.erase(job)
		_ready_kinds[kind] = true
		Sfx.play("ready")
		if job.auto:
			_quick_boat(kind)
			return
		Voice.say("boat_ready" if job.lane == "boat" else "construction_complete")
		_say("%s is ready. Click its card to place it." % name)
		return
	if credits < _item(kind).cost: # finished, but it still has to be paid for
		if not job.get("broke", false):
			job.broke = true
			Voice.say("no_money")
			_say("Waiting for money to finish the %s." % name)
		return
	_jobs.erase(job)
	var problem := _why_not(kind)
	if problem != "":
		_say(problem)
		return
	buy(kind)
	Voice.say("unit_ready")


## The bar along the bottom of a card, and READY or how far along it is.
func _show_progress(kind: String, card: Button) -> void:
	var fill: ColorRect = card.get_node("Fill")
	var mine := _jobs.filter(func(job): return job.kind == kind)
	var count: Label = card.get_node("Count")
	fill.visible = true
	if _ready_kinds.has(kind):
		count.text = "READY"
		card.modulate = Color.WHITE
		fill.color = Color("9be8a0")
		fill.anchor_right = 1.0
	elif not mine.is_empty():
		var job: Dictionary = mine[0]
		var done: float = 1.0 - job.left / job.total
		var first: bool = _jobs.filter(func(other): return other.lane == job.lane)[0] == job
		count.text = ("%d%%" % int(done * 100.0) if first else "waiting") + (" +%d" % (mine.size() - 1) if mine.size() > 1 else "")
		fill.color = Color("f2c88e")
		fill.anchor_right = done
	else:
		fill.visible = false


## The raft of yours whose deck is at this spot, if any.
func _raft_at(point: Vector3) -> Node3D:
	for raft in get_tree().get_nodes_in_group("raft"):
		if raft.team != "player":
			continue
		var local: Vector3 = raft.to_local(point)
		if absf(local.x) < raft.body_size.x / 2.0 and absf(local.z) < raft.body_size.z / 2.0:
			return raft
	return null


## What a click could put on a ferry: your own units, you, or your truck.
func _rider(thing: Node) -> Node3D:
	if thing == _truck:
		return _truck
	if thing is Tank and not thing is Boat and thing.team == "player" and not thing.has_meta("ally"):
		return thing
	return null


func _board(ferry: Ferry, rider: Node3D) -> void:
	if Team.guest:
		_say("Only the player who opened the game can use ferries for now.")
		return
	var problem := ferry.board(rider)
	_say(problem if problem != "" else "Going aboard the ferry...")


## Something got on a ferry, so it can't be steered any more.
func let_go(thing: Node) -> void:
	if selected == thing:
		_select(null)


func _say(text: String) -> void:
	if helping:
		news.emit(text, false)
		return
	_note = text
	_note_time = 3.0


## After a new country or color: new prices, and new pictures for the cards.
func _restyle() -> void:
	_style_seen = Team.version
	_title.text = Team.country.to_upper()
	show_tab(tab)
	for kind in _prices:
		var item := _item(kind)
		var price := "$" + str(item.cost)
		if item.power != 0:
			price += "   %+d power" % item.power
		_prices[kind].text = price
	for studio in _studios:
		studio.render_target_update_mode = SubViewport.UPDATE_ONCE


func _refresh() -> void:
	_show_danger()
	_refresh_strike()
	if _style_seen != Team.version:
		_restyle()
	_money_bar.max_value = capacity()
	_money_bar.value = credits
	_money_bar.modulate = Color.WHITE.lerp(Color(1.0, 0.35, 0.3), _flash)
	_money_label.text = "Money  %d / %d" % [credits, capacity()]
	_power_label.text = "Power  %d" % power
	for kind in cards:
		var card: Button = cards[kind]
		card.modulate = Color.WHITE if _why_not(kind) == "" else Color(0.6, 0.6, 0.6)
		card.button_pressed = kind == placing
		card.get_node("Count").text = "x%d" % counts[kind] if counts.has(kind) else ""
		_show_progress(kind, card)
	if _note_time > 0.0:
		_status.text = _note
	elif aiming:
		if aim_kind == "teleport":
			_status.text = ("Left click: pick up units here" if _send_from == null else "Left click: send them here") + "\nRight click: cancel"
		elif aim_kind == "curtain":
			_status.text = "Left click: protect things here\nRight click: cancel"
		else:
			_status.text = "Left click: strike here\nRight click: cancel"
	elif placing != "":
		_status.text = "Left click: place   R: turn\nRight click: cancel"
	elif selected:
		_status.text = "Click: drive or attack   G: fire\nEsc: let go   Space: " + ("you" if Commander.wanted else "base")
		if selected is Dog:
			_status.text = "Click: run, or bite an enemy\nEsc: let go   Space: " + ("you" if Commander.wanted else "base")
		if selected is Ferry:
			_status.text = "Click units or your truck: load   Click land: drop off\nU: drop off here   I: new island ($%d)   Room: %d of %d" % [Ferry.ISLAND_COST, selected.room_left(), selected.room]
		elif selected is Person and selected.max_ammo > 0:
			var left := "Loading..." if selected.is_loading() else "Ammo: %d / %d" % [selected.ammo, selected.max_ammo]
			_status.text = left + "   G: fire\nClick: drive or attack   Esc: let go"
	elif _base_ready():
		_status.text = "Pick something to build, or click a unit.\n" + ("WASD: walk   " if Commander.wanted else "") + "B: boat   Shift+B: big boat"
	else:
		_status.text = _truck_help()


## "Safe" or "Under attack!" for you, and for your allies when you have some.
func _show_danger() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var you := now - float(_hit_at.get("", -100.0)) < SHOW_DANGER
	var allies := get_tree().get_nodes_in_group("bots").filter(func(base): return base.ally and not base.over)
	var hurt := []
	for base in allies:
		if now - float(_hit_at.get(base.bot_name, -100.0)) < SHOW_DANGER:
			hurt.append(base.bot_name)
	var text := "You: UNDER ATTACK!" if you else "You: safe"
	if not allies.is_empty():
		text += "
Allies: " + (", ".join(hurt) + " ATTACKED!" if hurt else "safe")
	_danger.text = text
	var blink := 0.6 + 0.4 * sin(now * 9.0)
	_danger.modulate = Color(1.0, 0.35, 0.3, blink) if you or hurt else Color.WHITE


func _truck_help() -> String:
	if not Commander.wanted:
		return "Your friend drives the truck." if Team.guest else "Drive with WASD.\nF: unfold your truck"
	if Team.guest:
		return "Walk with WASD.\nYour friend drives the truck."
	if is_instance_valid(commander) and commander.riding:
		return "Drive with WASD.   E: hop off\nF: unfold your truck"
	return "Walk with WASD.   E: drive the truck\nF: unfold your truck"


func _build_ui() -> void:
	add_child(preload("res://mini_map.gd").new())
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -PANEL_WIDTH
	panel.add_theme_stylebox_override("panel", _style(Color("1b232be8"), Color("1f7a78"), 12, 0))
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var top := HBoxContainer.new()
	column.add_child(top)
	_title = _label(top, "", 20, Color("f2a07e"))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_power_label = _label(top, "", 16, Color("8fe3d0"))
	_money_bar = ProgressBar.new()
	_money_bar.show_percentage = false
	_money_bar.custom_minimum_size.y = 30
	_money_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_money_bar.add_theme_stylebox_override("background", _style(Color("12181d"), Color("6b5426"), 0, 6))
	_money_bar.add_theme_stylebox_override("fill", _style(Color("c9821c"), Color("ffb02e"), 0, 6))
	column.add_child(_money_bar)
	_danger = _label(column, "", 15, Color("8fe3d0"))
	_danger.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_money_label = _label(_money_bar, "", 16, Color.WHITE)
	_money_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_money_label.add_theme_color_override("font_outline_color", Color("12181d"))
	_money_label.add_theme_constant_override("outline_size", 6)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 5)
	column.add_child(tab_row)
	for which in TABS:
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = TABS[which].hint
		button.custom_minimum_size.y = 42
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_stylebox_override("normal", _style(Color("2a3640"), Color("3d4d58"), 4, 8))
		button.add_theme_stylebox_override("hover", _style(Color("334653"), Color("8fe3d0"), 4, 8))
		button.add_theme_stylebox_override("pressed", _style(Color("1f5b5a"), Color("f2a07e"), 4, 8))
		button.pressed.connect(show_tab.bind(which))
		tab_row.add_child(button)
		var icon := TabIcon.new()
		icon.kind = which
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		button.add_child(icon)
		_tabs[which] = button

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)
	for which in TABS:
		for kind in TABS[which].items:
			_add_card(list, kind)
	show_tab("build")

	for kind in STRIKES: # one button per superweapon, shown once you have built it
		var strike_button := Button.new()
		strike_button.focus_mode = Control.FOCUS_NONE
		strike_button.visible = false
		strike_button.custom_minimum_size.y = 40
		strike_button.add_theme_stylebox_override("normal", _style(Color("a8402a"), Color("ffb02e"), 4, 8))
		strike_button.add_theme_stylebox_override("hover", _style(Color("c9553a"), Color("ffe0a0"), 4, 8))
		strike_button.add_theme_stylebox_override("pressed", _style(Color("7d2d1d"), Color("ffb02e"), 4, 8))
		strike_button.add_theme_stylebox_override("disabled", _style(Color("2a3640"), Color("3d4d58"), 4, 8))
		strike_button.pressed.connect(aim_strike.bind(kind))
		column.add_child(strike_button)
		_strike_buttons[kind] = strike_button
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 8.4
	torus.outer_radius = 9.0
	_ring.mesh = torus
	_ring.material_override = _ghost_material(Color(1.0, 0.45, 0.2, 0.85))
	_ring.visible = false
	add_child(_ring)
	_status = _label(column, "", 14, Color("f3e3c3"))
	_status.custom_minimum_size.y = 44
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _add_card(list: Control, kind: String) -> void:
	var item := _item(kind)
	var card := Button.new()
	card.custom_minimum_size.y = 84
	card.tooltip_text = item.info
	card.toggle_mode = true
	card.focus_mode = Control.FOCUS_NONE # keeps the driving keys going to the truck
	card.add_theme_stylebox_override("normal", _style(Color("2a3640"), Color("3d4d58"), 4, 8))
	card.add_theme_stylebox_override("hover", _style(Color("334653"), Color("8fe3d0"), 4, 8))
	card.add_theme_stylebox_override("pressed", _style(Color("1f5b5a"), Color("f2a07e"), 4, 8))
	card.pressed.connect(choose.bind(kind))
	list.add_child(card)
	cards[kind] = card

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var picture := TextureRect.new()
	picture.texture = _picture(kind)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(72, 72)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(picture)
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	_label(text, item.name, 16, Color.WHITE)
	_label(text, item.info, 12, Color("a9bac4"))
	_prices[kind] = _label(text, "", 13, Color("f2c88e"))

	var count := _label(card, "", 15, Color("8fe3d0"))
	count.name = "Count"
	count.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	count.offset_left = -96
	count.offset_right = -10
	count.offset_top = 5
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var fill := ColorRect.new() # how far along it is
	fill.name = "Fill"
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	fill.offset_top = -5
	fill.visible = false
	card.add_child(fill)
	card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			stop_job(kind))


## Photographs the real 3D building for its card.
func _picture(kind: String) -> Texture2D:
	var studio := SubViewport.new()
	studio.size = Vector2i(160, 160)
	studio.own_world_3d = true
	studio.transparent_bg = true
	studio.msaa_3d = Viewport.MSAA_4X
	studio.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(studio)
	_studios.append(studio)
	if UNITS.has(kind):
		var tank := _new_unit(kind)
		tank.preview = true
		studio.add_child(tank)
	else:
		var model := Building.new()
		model.kind = kind
		model.preview = true
		studio.add_child(model)
		model.set_process(false)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	studio.add_child(sun)
	var air := Environment.new()
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.7, 0.8, 0.95)
	air.ambient_light_energy = 0.7
	var camera := Camera3D.new()
	camera.environment = air
	camera.fov = 35.0
	var size: Vector3 = _item(kind).size
	var middle := Vector3(0, size.y * 0.42, 0)
	camera.position = middle + Vector3(0.65, 0.6, 1.0).normalized() * size.length() * 1.5
	studio.add_child(camera)
	camera.look_at(middle)
	camera.current = true
	return studio.get_texture()


func _label(parent: Node, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _style(fill: Color, border: Color, margin: int, corner: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(corner)
	style.set_content_margin_all(margin)
	return style


func _ghost_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
