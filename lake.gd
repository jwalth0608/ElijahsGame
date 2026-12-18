@tool
extends Node3D
## Water with a wobbly oval shoreline. With `island` on, the oval is land and the sea
## is everything around it; with it off, the oval is a lake.
## The shoreline is an invisible wall: boats stay in, everything else stays out.
## Small islands are its children (small_island.gd): move them in the editor.

const GROUND_LAYER := 1
const SHORE_LAYER := 4
const SEGMENTS := 96
## How far each ring of the surface is from the shore: 0 is the waterline, below 0 is beach.
const RINGS := [-0.14, -0.06, 0.0, 0.04, 0.1, 0.2, 0.35, 0.6, 1.0]
const SEA_RINGS := [1.5, 2.2, 3.0, 4.0, 5.5]
const SmallIsland := preload("res://small_island.gd")
const BASE_SIZE := Vector2(62, 66) ## The big island in the smallest map, where you place the small ones.
const ISLAND_RING := 1.65 ## Small islands further out than this spread out more in bigger maps.
const MAX_SMALL := 16 ## The water shader has room for this many small islands.
const SMALL_SEGMENTS := 48
const CELL := 4.0 ## Square size of the map that boats use to find their way.

@export var island := true
@export var half_size := Vector2(62, 66) ## Half the width (X) and half the length (Z).
@export var sea_limit := 2.2 ## How far out boats can sail, in island sizes.
@export var ground_material: ShaderMaterial
@export var scatter_path: NodePath


var finished := false
var small: Array[Dictionary] = [] ## The small islands: "at" (X and Z from here), "radius" and "turn".

var _routes: AStarGrid2D
var _water: ShaderMaterial
var _seen := ""


func _ready() -> void:
	set_process(Engine.is_editor_hint())
	add_to_group("water")
	place_islands()
	if Engine.is_editor_hint(): # only the water, so the map can be seen in the editor
		await get_tree().physics_frame
		await get_tree().physics_frame
		_build_surface()
		preload("res://editor_label.gd").add(self, "Sea" if island else "Lake", 4.0)
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	_build_surface()
	_build_shore()
	var scatter := get_node_or_null(scatter_path)
	if scatter:
		while not scatter.finished:
			await get_tree().process_frame
		scatter.clear_where(func(point: Vector3): return contains(point, -2.5))
	finished = true


## In the editor: redraws the islands when you move, turn or resize one.
func _process(_delta: float) -> void:
	var key := ""
	for node in get_children():
		if node is SmallIsland:
			key += "%s %s %s|" % [node.position, node.rotation.y, node.radius]
	if key != _seen:
		_seen = key
		place_islands()
		_send_islands()


## Reads the small islands. In a bigger map the big island grows, and the small ones
## move out to make room, taking whatever is inside them along.
func place_islands() -> void:
	small.clear()
	var grow := minf(half_size.x, half_size.y) / BASE_SIZE.x
	var spread := lerpf(1.0, 1.0 / grow, 0.6)
	var widest := 2.4
	for node in get_children():
		if not node is SmallIsland:
			continue
		if small.size() == MAX_SMALL:
			push_warning("The sea can only show %d small islands." % MAX_SMALL)
			break
		var spot: Vector3 = node.position if Engine.is_editor_hint() else node.home
		var flat := Vector2(spot.x, spot.z) / BASE_SIZE
		var reach := flat.length()
		if reach > ISLAND_RING:
			reach = ISLAND_RING + (reach - ISLAND_RING) * spread
		var at := flat.normalized() * reach * half_size
		var radius: float = node.radius * lerpf(1.0, grow, 0.4)
		if not Engine.is_editor_hint():
			node.position = Vector3(at.x, spot.y, at.y)
		small.append({"at": at, "radius": radius, "turn": node.rotation.y})
		widest = maxf(widest, reach + radius / minf(half_size.x, half_size.y) + 0.2)
	sea_limit = widest


## Raises a new small island while playing: the ferry can do this. Gives back "" or a problem.
func raise_island(point: Vector3, radius: float) -> String:
	if small.size() >= MAX_SMALL:
		return "The sea is full. It has room for %d small islands." % MAX_SMALL
	if not contains(point, radius + 6.0):
		return "Too close to land or the edge of the sea. Sail further out."
	for boat in get_tree().get_nodes_in_group("boat"):
		if Vector2(boat.global_position.x - point.x, boat.global_position.z - point.z).length() < radius + 4.0:
			return "A boat is in the way. Turn the ferry towards open water."
	var local := to_local(point)
	var isle := {"at": Vector2(local.x, local.z), "radius": radius, "turn": randf() * TAU}
	var node := SmallIsland.new()
	node.radius = radius
	node.name = "NewIsland%d" % (small.size() + 1)
	for other in get_children():
		if other is SmallIsland:
			local.y = other.position.y # the same height as the others
			break
	node.position = local
	node.rotation.y = isle.turn
	small.append(isle)
	add_child(node) # it brings its own ore
	_send_islands()
	var faces := PackedVector3Array()
	_island_walls(faces, isle)
	_add_shore_body(faces)
	_map_routes() # boats now go around it
	return ""


## Which land this is: 0 for the big island, 1 and up for the small ones, -1 for water.
func land_at(point: Vector3) -> int:
	if _out(_flat(point)) < 0.0:
		return 0
	for i in small.size():
		if _gap(small[i], point) < 0.0:
			return i + 1
	return -1


## True when the point is on the water, at least `margin` metres from the shore.
func contains(point: Vector3, margin := 0.0) -> bool:
	var flat := _flat(point)
	var inset := margin / minf(half_size.x, half_size.y)
	var out := _out(flat)
	if out < inset or (island and flat.length() > sea_limit - inset):
		return false
	for isle in small:
		if _gap(isle, point) < margin:
			return false
	return true


## The spot on the water, `margin` metres from shore, that is closest to a point.
func nearest_water(point: Vector3, margin: float) -> Vector3:
	if contains(point, margin):
		return point
	var best := global_position
	var nearest := INF
	var inset := (margin + 0.2) / minf(half_size.x, half_size.y)
	var spots: Array[Vector3] = []
	for i in SEGMENTS:
		spots.append(_spot(TAU * i / SEGMENTS, inset))
	for isle in small:
		for i in SMALL_SEGMENTS:
			spots.append(_small_spot(isle, TAU * i / SMALL_SEGMENTS, margin + 0.2))
	for local in spots:
		var spot := to_global(local)
		var gap := Vector2(spot.x - point.x, spot.z - point.z).length()
		if gap < nearest and contains(spot, margin):
			nearest = gap
			best = spot
	return best


## Where a boat should head now: straight there, or around the islands if land is between.
func next_step(from: Vector3, to: Vector3) -> Vector3:
	if not island or _is_clear(from, to):
		return to
	if _routes == null:
		_map_routes()
	var route := _routes.get_id_path(_open_cell(from), _open_cell(to))
	for ahead in [7, 4, 2]:
		if route.size() > ahead:
			var spot := _cell_spot(route[ahead])
			if _is_clear(from, spot):
				return spot
	return _cell_spot(route[1]) if route.size() > 1 else to


func _is_clear(from: Vector3, to: Vector3) -> bool:
	var steps := ceili(Vector2(to.x - from.x, to.z - from.z).length() / 3.0)
	for i in range(1, steps):
		if not contains(from.lerp(to, float(i) / steps), 2.0):
			return false
	return true


## Splits the sea into squares and marks the ones where a boat fits.
func _map_routes() -> void:
	var cells := Vector2i((half_size * sea_limit / CELL).ceil())
	_routes = AStarGrid2D.new()
	_routes.region = Rect2i(-cells, cells * 2 + Vector2i.ONE)
	_routes.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_routes.update()
	for x in range(-cells.x, cells.x + 1):
		for y in range(-cells.y, cells.y + 1):
			var cell := Vector2i(x, y)
			_routes.set_point_solid(cell, not contains(_cell_spot(cell), 4.0))


func _cell_spot(cell: Vector2i) -> Vector3:
	return to_global(Vector3(cell.x * CELL, 0, cell.y * CELL))


## The closest square with water to a point.
func _open_cell(point: Vector3) -> Vector2i:
	var local := to_local(point) / CELL
	var middle := Vector2i(roundi(local.x), roundi(local.z))
	var best := middle.clamp(_routes.region.position, _routes.region.end - Vector2i.ONE)
	var nearest := INF
	for x in range(-4, 5):
		for y in range(-4, 5):
			var cell := middle + Vector2i(x, y)
			if not _routes.is_in_boundsv(cell) or _routes.is_point_solid(cell):
				continue
			var gap := Vector2(cell.x - local.x, cell.y - local.z).length()
			if gap < nearest:
				nearest = gap
				best = cell
	return best


## Metres from the shore of a small island. Below 0 is on it.
func _gap(isle: Dictionary, point: Vector3) -> float:
	var local := to_local(point)
	var flat: Vector2 = Vector2(local.x, local.z) - isle.at
	return flat.length() - isle.radius * _edge(flat.angle() + isle.turn)


func _small_spot(isle: Dictionary, angle: float, out: float) -> Vector3:
	var flat: Vector2 = isle.at + Vector2.from_angle(angle) * (isle.radius * _edge(angle + isle.turn) + out)
	return Vector3(flat.x, 0, flat.y)


## Tells the water shader where the small islands are.
func _send_islands() -> void:
	if _water == null:
		return
	var spots := PackedFloat32Array()
	for isle in small:
		var center := to_global(Vector3(isle.at.x, 0, isle.at.y))
		spots.append_array([center.x, center.z, isle.radius, isle.turn])
	spots.resize(MAX_SMALL * 4)
	_water.set_shader_parameter("islands", spots)
	_water.set_shader_parameter("island_count", small.size())


func _flat(point: Vector3) -> Vector2:
	var local := to_local(point)
	return Vector2(local.x / half_size.x, local.z / half_size.y)


## Distance into the water from the shoreline, in oval sizes. Negative is land.
func _out(flat: Vector2) -> float:
	var past := flat.length() - _edge(flat.angle())
	return past if island else -past


## Wobbles the oval so the shore looks natural.
func _edge(angle: float) -> float:
	return 1.0 + 0.05 * sin(angle * 3.0 + 1.0) + 0.03 * sin(angle * 5.0 + 2.3)


func _spot(angle: float, out: float) -> Vector3:
	var reach := maxf(_edge(angle) + (out if island else -out), 0.0)
	return Vector3(cos(angle) * half_size.x * reach, 0, sin(angle) * half_size.y * reach)


func _build_surface() -> void:
	var rings: Array = RINGS + (SEA_RINGS if island else [])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for out in rings:
		for i in SEGMENTS + 1:
			var lift := 0.12 if out >= 0.0 else 0.05
			# The shader reads 0 as deep, 1 as the waterline and more than 1 as beach.
			tool.set_uv(Vector2(maxf(1.0 - out, 0.0), float(i) / SEGMENTS))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(_on_ground(_spot(TAU * i / SEGMENTS, out)) + Vector3.UP * lift)
	var row := SEGMENTS + 1
	for r in rings.size() - 1:
		for i in SEGMENTS:
			var a := r * row + i
			for index in [a, a + 1, a + row, a + 1, a + row + 1, a + row]:
				tool.add_index(index)
	var material := ShaderMaterial.new()
	material.shader = preload("res://water.gdshader")
	material.set_shader_parameter("ripple_tex", ground_material.get_shader_parameter("normal_tex"))
	_water = material
	_send_islands()
	var surface := MeshInstance3D.new()
	surface.mesh = tool.commit()
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)


func _build_shore() -> void:
	var faces := PackedVector3Array()
	for i in SEGMENTS:
		var from := TAU * i / SEGMENTS
		var to := TAU * (i + 1) / SEGMENTS
		_add_wall(faces, _spot(from, 0.0), _spot(to, 0.0))
		if island: # the far edge of the sea
			var a := Vector3(cos(from) * half_size.x, 0, sin(from) * half_size.y) * sea_limit
			var b := Vector3(cos(to) * half_size.x, 0, sin(to) * half_size.y) * sea_limit
			_add_wall(faces, a, b)
	for isle in small:
		_island_walls(faces, isle)
	_add_shore_body(faces)


func _island_walls(faces: PackedVector3Array, isle: Dictionary) -> void:
	for i in SMALL_SEGMENTS:
		_add_wall(faces, _small_spot(isle, TAU * i / SMALL_SEGMENTS, 0.0), _small_spot(isle, TAU * (i + 1) / SMALL_SEGMENTS, 0.0))


func _add_shore_body(faces: PackedVector3Array) -> void:
	var wall := ConcavePolygonShape3D.new()
	wall.backface_collision = true # solid from both sides
	wall.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = wall
	var body := StaticBody3D.new()
	body.collision_layer = SHORE_LAYER
	body.collision_mask = 0
	body.add_child(shape)
	add_child(body)


func _add_wall(faces: PackedVector3Array, from: Vector3, to: Vector3) -> void:
	var a := _on_ground(from) + Vector3.DOWN
	var b := _on_ground(to) + Vector3.DOWN
	var up := Vector3.UP * 6.0
	for corner in [a, b, a + up, b, b + up, a + up]:
		faces.append(corner)


func _on_ground(spot: Vector3) -> Vector3:
	var above := to_global(spot) + Vector3.UP * 40.0
	var ray := PhysicsRayQueryParameters3D.create(above, above + Vector3.DOWN * 100.0, GROUND_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return spot if hit.is_empty() else to_local(hit.position)
