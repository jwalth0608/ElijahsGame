extends Node
## Co-op for up to five players. The host's computer runs the whole game. Each friend's
## computer (a "guest") shows a copy of it and sends orders, such as "build this here".
## This node sits beside the level, so it stays alive when a new game starts.

signal changed

const Team := preload("res://team_style.gd")
const Setup := preload("res://match_setup.gd")
const Building := preload("res://building.gd")
const Part := preload("res://enemy_part.gd")
const Crawler := preload("res://gloam_crawler.gd")
const Tank := preload("res://cobble_tank.gd")
const Nibbler := preload("res://nibbler_hauler.gd")
const Boat := preload("res://blocky_boat.gd")
const Person := preload("res://blocky_person.gd")
const Dog := preload("res://blocky_dog.gd")
const Commander := preload("res://commander.gd")
const Strike := preload("res://super_strike.gd")
const Shell := preload("res://blocky_shell.gd")
const Mods := preload("res://mods.gd")
const PORT := 24816
const MAX_FRIENDS := 4 ## How many can join you.
const TICK := 0.1 ## Seconds between updates to the friend.
const WALK_TICK := 0.05 ## Seconds between telling the host which way you walk.
const JOIN_TIME := 8.0
const MOTION := 7 ## Numbers sent for each moving unit.

static var bind_ip := "*" ## Tests use 127.0.0.1 to stay on this computer.

var hosting := false
var connected := false
var friends: Array[int] = [] ## Everyone who joined, on the host's computer.
var live := false

var _mode := ""
var _ready_peers: Array[int] = []
var _nodes := {} # id -> unit or building
var _health := {}
var _shots := {}
var _motion_goal := {}
var _next_id := 1
var _wait := 0.0


static func find(tree: SceneTree) -> Node:
	return tree.root.get_node_or_null("Online")


static func open(tree: SceneTree) -> Node:
	var online: Node = load("res://online.gd").new()
	online.name = "Online"
	tree.root.add_child(online)
	return online


## Addresses a friend on the same Wi-Fi can type in.
static func my_addresses() -> PackedStringArray:
	var found := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10."):
			found.append(address)
	return found


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(leave.bind("Could not reach that game."))
	multiplayer.server_disconnected.connect(leave.bind("The other player closed the game."))


## Returns an empty text when it worked.
func host() -> String:
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_ip)
	if peer.create_server(PORT, MAX_FRIENDS) != OK:
		return "Could not open a game. Is another one already open?"
	multiplayer.multiplayer_peer = peer
	hosting = true
	return ""


func join(address: String) -> String:
	var peer := ENetMultiplayerPeer.new()
	if not address.is_valid_ip_address() or peer.create_client(address, PORT) != OK:
		return "That address does not look right. Example: 192.168.1.20"
	multiplayer.multiplayer_peer = peer
	get_tree().create_timer(JOIN_TIME).timeout.connect(_give_up)
	return ""


func _give_up() -> void:
	if not connected and not hosting:
		leave("Nobody answered, or that game is full.")


## Stops online play and goes back to the start screen.
func leave(note := "") -> void:
	if is_queued_for_deletion():
		return
	live = false
	Team.guest = false
	var tree := get_tree()
	tree.root.set_meta("online_note", note)
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	Mods.borrow([])
	name = "OldOnline"
	queue_free()
	Setup.choose(tree, 1, "")
	tree.paused = false
	tree.reload_current_scene()


func _on_connected() -> void:
	connected = true
	changed.emit()


func _on_peer_connected(id: int) -> void:
	if not hosting:
		return
	friends.append(id)
	connected = true
	changed.emit()
	if live:
		_start.rpc_id(id, get_node("/root").get_tree().get_nodes_in_group("bots").size(), _mode, Team.country, Team.color, Mods.active_texts())
		_panel().warn("A friend is joining!")


func _on_peer_disconnected(id: int) -> void:
	if not hosting:
		return
	_ready_peers.erase(id)
	friends.erase(id)
	connected = not friends.is_empty()
	changed.emit()
	if live:
		_panel().remove_commander(id)
		_panel().warn("A friend left.")


# --- Starting a game ----------------------------------------------------------

## The menu calls this on both computers once the level is running.
func game_started(mode: String) -> void:
	_mode = mode
	_nodes.clear()
	_health.clear()
	_shots.clear()
	_motion_goal.clear()
	_ready_peers.clear()
	live = true
	var panel := _panel()
	if hosting:
		panel.news.connect(_on_news)
		_start.rpc(get_tree().get_nodes_in_group("bots").size(), mode, Team.country, Team.color, Mods.active_texts())
		return
	# The host sends the real bases, so clear away the ones this level made.
	for base in get_tree().get_nodes_in_group("bots"):
		base.over = true
	for node in get_tree().get_nodes_in_group("enemy"):
		node.remove_from_group("enemy")
		node.queue_free()
	var truck := _truck()
	truck.player_controlled = false
	truck.drives_itself = not Commander.wanted
	truck.set_physics_process(false)
	_ready_to_play.rpc_id(1, Commander.wanted)


func game_stopped() -> void:
	live = false
	_ready_peers.clear()
	if hosting:
		_note.rpc("The host is setting up a new game...", true)


@rpc("authority", "call_remote", "reliable")
func _start(bots: int, mode: String, country: String, color: String, mods: Array) -> void:
	live = false
	Team.guest = true
	Mods.borrow(mods)
	Mods.apply()
	Team.set_country(country)
	Team.set_color(color)
	Setup.choose(get_tree(), bots, mode)
	get_tree().paused = false
	get_tree().reload_current_scene()


@rpc("any_peer", "call_remote", "reliable")
func _ready_to_play(as_commander: bool) -> void:
	if not hosting or not live:
		return
	var id := multiplayer.get_remote_sender_id()
	_panel().set_commander(id, as_commander)
	_scan()
	var all := []
	for key in _nodes:
		all.append(_describe(key))
	_changes.rpc_id(id, all, [], [], [], true)
	_ready_peers.append(id)
	_panel().warn("A friend is here! Players: %d" % (_ready_peers.size() + 1))


# --- Host: tell the guest what happens ------------------------------------------

func _process(delta: float) -> void:
	if not live or get_tree().current_scene == null:
		return
	if not hosting:
		_follow_host(delta)
		return
	_wait -= delta
	if _wait > 0.0 or _ready_peers.is_empty():
		return
	_wait = TICK
	_scan()
	_send_motion()


## Finds what was added, hit, fired or destroyed since the last look.
func _scan() -> void:
	var added := []
	var gone := []
	var hurt := []
	var fired := []
	for id in _nodes.keys():
		var node = _nodes[id]
		if not is_instance_valid(node) or not (node.is_in_group("player") or node.is_in_group("enemy")):
			gone.append(id)
			_nodes.erase(id)
			_health.erase(id)
			_shots.erase(id)
	for group in ["player", "enemy"]:
		for node in get_tree().get_nodes_in_group(group):
			if not node.has_meta("net_id") or not _nodes.has(node.get_meta("net_id")):
				var new_id := _next_id
				_next_id += 1
				node.set_meta("net_id", new_id)
				_nodes[new_id] = node
				_health[new_id] = node.health
				_shots[new_id] = node.shots if node is Tank else 0
				added.append(_describe(new_id))
				continue
			var id: int = node.get_meta("net_id")
			if _health[id] != node.health:
				_health[id] = node.health
				hurt.append([id, node.health])
			if node is Tank and _shots[id] != node.shots:
				_shots[id] = node.shots
				fired.append([id, node.shot_at])
	for strike in get_tree().get_nodes_in_group("strike"):
		if not strike.has_meta("sent"):
			strike.set_meta("sent", true)
			for peer in _ready_peers:
				_strike.rpc_id(peer, strike.kind, strike._from, strike._target)
	if added.is_empty() and gone.is_empty() and hurt.is_empty() and fired.is_empty():
		return
	for peer in _ready_peers:
		_changes.rpc_id(peer, added, gone, hurt, fired, false)


func _describe(id: int) -> Array:
	var node: Node3D = _nodes[id]
	var info := {}
	var type := "unit"
	var kind := "tank"
	if node is Part:
		type = "part"
		kind = node.kind
	elif node is Building:
		type = "building"
		kind = node.kind
	elif node is Crawler:
		type = "crawler"
	elif node is Commander:
		return [id, "commander", "commander", node.global_transform, node.health, {"player": node.player_id, "look": node.look}]
	elif node is Nibbler:
		kind = "hauler"
	elif node is Person:
		kind = node.kind
	elif node is Boat:
		kind = "walrus" if node.heavy else "minnow"
	if type == "unit" and node.has_meta("kind"):
		kind = node.get_meta("kind")
	if node is Part or node is Crawler or (node is Person and node.team == "enemy"):
		info = {"body": node.body, "accent": node.accent}
	return [id, type, kind, node.global_transform, node.health, info]


func _send_motion() -> void:
	var data := PackedFloat32Array()
	for id in _nodes:
		var node = _nodes[id]
		if node is Tank:
			var at: Vector3 = node.global_position
			data.append_array([id, at.x, at.y, at.z, node.rotation.y, node._turret.rotation.y,
					node.cargo if node is Nibbler else node.speed])
	var panel := _panel()
	var truck := _truck()
	var charges := {}
	for building in get_tree().get_nodes_in_group("super"):
		if building.has_meta("net_id"):
			charges[building.get_meta("net_id")] = building.charge
	var ore := PackedFloat32Array()
	for lump in get_tree().get_nodes_in_group("ore"):
		ore.append(lump.amount)
	var state := {
		"credits": panel.credits, "power": panel.power, "income": panel.income, "counts": panel.counts,
		"truck": truck.global_transform, "unfold": truck.unfold, "truck_state": truck.state,
		"charges": charges, "ore": ore, "color": Team.color,
	}
	for peer in _ready_peers:
		_motion.rpc_id(peer, data)
		_state.rpc_id(peer, state)


func _on_news(text: String, big: bool) -> void:
	for peer in _ready_peers:
		_note.rpc_id(peer, text, big)


# --- Guest: show what the host says ---------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _changes(added: Array, gone: Array, hurt: Array, fired: Array, instant: bool) -> void:
	if not live:
		return
	for item in added:
		_add_copy(item, instant)
	for shot in fired:
		var shooter = _nodes.get(shot[0])
		if is_instance_valid(shooter) and shooter is Dog:
			shooter.lunge()
		elif is_instance_valid(shooter):
			var shell := Shell.new()
			_level().add_child(shell)
			shell.launch(shooter._muzzle.global_position, shot[1], shooter.shell_arc, 0.0, shooter.foes, shooter.shell_color)
			if shooter is Person:
				shooter.spend_shot()
	for item in hurt:
		var node = _nodes.get(item[0])
		if is_instance_valid(node):
			_show_health(node, item[1])
	for id in gone:
		var node = _nodes.get(id)
		_nodes.erase(id)
		_motion_goal.erase(id)
		if not is_instance_valid(node):
			continue
		if _panel().selected == node:
			_panel()._select(null)
		for group in ["player", "enemy", "super", "barracks", "refinery"]:
			node.remove_from_group(group)
		Shell.burst(_level(), node.global_position + Vector3.UP * 1.5, 24, 3.0, Color("f2704e"))
		node.queue_free()


func _add_copy(item: Array, instant: bool) -> void:
	var node: Node3D
	match item[1]:
		"part":
			node = Part.new()
			node.kind = item[2]
			node.instant = instant
		"building":
			node = Building.new()
			node.kind = item[2]
		"crawler":
			node = Crawler.new()
		"commander":
			node = Commander.new()
			node.player_id = item[5].player
			node.look = item[5].look
			node.truck = _truck()
		_:
			node = _panel()._new_unit(item[2])
	if item[5].has("body"):
		if node is Person:
			node.join_enemy(item[5].body, item[5].accent)
		node.body = item[5].body
		node.accent = item[5].accent
		if node is Crawler:
			node.shell_color = node.accent
	node.transform = item[3]
	node.set_meta("net_id", item[0])
	_level().add_child(node)
	_nodes[item[0]] = node
	node.set_physics_process(false) # the host moves it
	if node is Commander and node.player_id == multiplayer.get_unique_id():
		_panel().take_commander(node)
	if node is Building:
		_level().get_node("GroundScatter").clear_area(node.global_position, 3.5)
	_show_health(node, item[4])


func _show_health(node: Node, health: float) -> void:
	if node.health == health:
		return
	node.health = health
	var full: float = 200.0
	if node is Part:
		full = Part.CATALOG[node.kind].health
	elif node is Tank:
		full = node.max_health
	node._bar.show_health(health / full)


@rpc("authority", "call_remote", "unreliable_ordered")
func _motion(data: PackedFloat32Array) -> void:
	for i in range(0, data.size(), MOTION):
		_motion_goal[int(data[i])] = data.slice(i + 1, i + MOTION)


## Glides everything towards the last place the host gave.
func _follow_host(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = WALK_TICK
		if Commander.wanted:
			_walk.rpc_id(1, Commander.wanted_way())
	var ease := minf(delta * 12.0, 1.0)
	for id in _motion_goal:
		var node = _nodes.get(id)
		if not is_instance_valid(node):
			continue
		var goal: PackedFloat32Array = _motion_goal[id]
		var before: Vector3 = node.global_position
		var spot := Vector3(goal[0], goal[1], goal[2])
		# A big jump is a teleport: go straight there instead of sliding across the map.
		node.global_position = spot if before.distance_to(spot) > 20.0 else before.lerp(spot, ease)
		node.rotation.y = lerp_angle(node.rotation.y, goal[3], ease)
		node._turret.rotation.y = lerp_angle(node._turret.rotation.y, goal[4], ease)
		node._roll_tracks(before.distance_to(node.global_position))
		if node is Nibbler:
			node.cargo = goal[5]
			node._cargo.visible = node.cargo > 1.0
			node._cargo.scale.y = maxf(node.cargo / Nibbler.CAPACITY, 0.05)
		else:
			node.speed = goal[5]


@rpc("authority", "call_remote", "unreliable_ordered")
func _state(state: Dictionary) -> void:
	if not live:
		return
	var panel := _panel()
	for key in ["credits", "power", "income", "counts"]:
		panel.set(key, state[key])
	if Team.color != state.color:
		Team.set_color(state.color)
	for building in get_tree().get_nodes_in_group("super"):
		building.charge = state.charges.get(building.get_meta("net_id"), 0.0)
	var lumps := get_tree().get_nodes_in_group("ore")
	for i in mini(lumps.size(), state.ore.size()):
		lumps[i].amount = state.ore[i]
	var truck := _truck()
	truck.global_transform = state.truck
	truck.unfold = state.unfold
	if truck.state != state.truck_state:
		truck.state = state.truck_state
		truck._factory_shape.disabled = truck.state == truck.State.DRIVING
		if truck.state == truck.State.FACTORY:
			truck.unfolded.emit()


@rpc("authority", "call_remote", "reliable")
func _strike(kind: String, from: Vector3, target: Vector3) -> void:
	if live:
		var strike := Strike.new()
		_level().add_child(strike)
		strike.launch(kind, from, target)


@rpc("authority", "call_remote", "reliable")
func _note(text: String, big: bool) -> void:
	if not live:
		return
	if big:
		_panel().announce(text)
	else:
		_panel()._say(text)


## A unit the guest just bought becomes the one they command.
@rpc("authority", "call_remote", "reliable")
func _take_unit(id: int) -> void:
	if live and is_instance_valid(_nodes.get(id)):
		_panel()._select(_nodes[id])


# --- Orders from the guest --------------------------------------------------------

## A friend walks with their own Commander.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _walk(way: Vector2) -> void:
	if hosting and live and way.is_finite():
		var person: Commander = _panel().find_commander(multiplayer.get_remote_sender_id())
		if person:
			person.walk_for_friend(way)


## Shows a message to one friend.
func tell(id: int, text: String) -> void:
	if live and _ready_peers.has(id):
		_note.rpc_id(id, text, false)


## The guest's panel calls this instead of doing things itself.
func ask(what: String, data: Array) -> void:
	_order.rpc_id(1, what, data)


@rpc("any_peer", "call_remote", "reliable")
func _order(what: String, data: Array) -> void:
	if not hosting or not live:
		return
	var sender := multiplayer.get_remote_sender_id()
	var panel := _panel()
	panel.helping = true # messages go to the friend, and your own selection stays
	panel.friend_unit = null
	match what:
		"buy":
			panel.buy(str(data[0]))
		"build":
			panel.build(str(data[0]), data[1])
		"strike":
			panel.strike_at(data[0], str(data[1]) if data.size() > 1 else "", data[2] if data.size() > 2 else null)
		"play_as":
			panel.set_commander(sender, data[0] == true)
		"drive":
			var unit := _friendly(data[0])
			if unit:
				unit.drive_to(data[1])
		"attack":
			var unit := _friendly(data[0])
			var enemy = _nodes.get(data[1])
			if unit and is_instance_valid(enemy) and enemy.is_in_group("enemy"):
				unit.attack(enemy)
		"fire":
			var unit := _friendly(data[0])
			if unit:
				unit.aim_at(data[1])
				# Give the gun a moment to turn.
				get_tree().create_timer(0.7).timeout.connect(func():
					if is_instance_valid(unit):
						unit.fire())
	panel.helping = false
	_scan()
	if panel.friend_unit:
		_take_unit.rpc_id(sender, panel.friend_unit.get_meta("net_id"))
		panel.friend_unit = null


func _friendly(id: int) -> Tank:
	var unit = _nodes.get(id)
	return unit if is_instance_valid(unit) and unit is Tank and unit.team == "player" and not unit is Commander else null


func _level() -> Node:
	return get_tree().current_scene


func _panel() -> Node:
	return _level().get_node("BuildPanel")


func _truck() -> Node:
	var panel := _panel()
	return panel._truck if is_instance_valid(panel._truck) else _level().get_node("PangolinTruck") # it may be on a ferry
