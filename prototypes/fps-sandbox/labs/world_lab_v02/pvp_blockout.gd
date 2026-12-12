extends Node3D

# The same placements and terrain samples are used by the solo scene and every peer.
const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
const JUMP_PAD := preload("res://labs/arena_lab/arena_jump_pad.tscn")
const DEPOT := Vector2(36, -18)
const OUTPOST := Vector2(34, 36)
const BUNKER := Vector2(36, 46)
const TOWER := Vector2(-21, 46)
const OVERLOOK := Vector2(72, 39)
const COVERS := [
	Vector2(-5, 23), Vector2(8, 24), Vector2(-11, 34), Vector2(-13, 47),
	Vector2(9, -1), Vector2(19, -6), Vector2(27, -10), Vector2(28, 12),
	Vector2(52, 22), Vector2(61, 25), Vector2(65, 36), Vector2(78, 42),
]

var _data: Object
var _steel: Material
var _concrete: Material
var _cover: Material


func build(data: Object, placements: Array) -> void:
	_data = data
	var templates := ARENA.instantiate()
	var warehouse := templates.get_node("Warehouse") as Node3D
	var container := templates.get_node("Courtyard/NorthContainer") as CSGBox3D
	var barricade := templates.get_node("PvpRoutes/NorthBarricade") as CSGBox3D
	_steel = container.material
	_concrete = (warehouse.get_node("NorthWestWall") as CSGBox3D).material
	_cover = barricade.material
	_build_depot(warehouse)
	_build_outpost(container)
	_build_bunker()
	_build_platform("Watchtower", TOWER, 3.5, 2)
	_build_platform("Overlook", OVERLOOK, 2.8, 1)
	_spawn_screen()
	_build_covers(barricade, placements)
	templates.free()


func _build_depot(template: Node3D) -> void:
	var depot := template.duplicate() as Node3D
	depot.name = "Depot"
	var base := _high_ground(DEPOT, Vector2(4, 5))
	depot.position = _at(DEPOT, base)
	depot.rotation_degrees.y = 90.0
	for ramp_name in ["WestRamp", "EastRamp"]:
		depot.get_node(ramp_name).free()
	add_child(depot)
	_foundation("DepotFloor", DEPOT, Vector2(7.8, 9.8), base)
	var deck := base + 3.2
	for side in [-1, 1]:
		var entry := DEPOT + Vector2(0, 15 * side)
		var upper := DEPOT + Vector2(0, 4.85 * side)
		_ramp("DepotRamp", _at(entry, _height(entry)), _at(upper, deck))
	_pad("DepotLift", DEPOT + Vector2(5.8, 1.0), DEPOT)


func _build_outpost(template: CSGBox3D) -> void:
	for offset in [Vector2(-3.2, -2.7), Vector2(3.2, 2.7)]:
		var at: Vector2 = OUTPOST + offset
		var base := _high_ground(at, Vector2(2.7, 1.275))
		var block := template.duplicate() as CSGBox3D
		block.name = "OutpostContainer"
		block.position = _at(at, base + block.size.y * 0.5)
		add_child(block, true)
		_foundation("ContainerBase", at, Vector2(block.size.x, block.size.z), base)


func _build_bunker() -> void:
	var base := _high_ground(BUNKER, Vector2(3.6, 2.3))
	_foundation("BunkerFloor", BUNKER, Vector2(7.2, 4.6), base)
	for side in [-1, 1]:
		var wall := BUNKER + Vector2(0, 2.15 * side)
		_box("BunkerWall", _at(wall, base + 1.15), Vector3(7.2, 2.3, 0.3), _concrete)
	_box("BunkerRoof", _at(BUNKER, base + 2.45), Vector3(7.2, 0.3, 4.6), _steel)
	# Opposing open ends permit a retreat when the middle is contested.
	var entry := BUNKER + Vector2(-7.0, 0)
	_ramp("BunkerRoofRamp", _at(entry, _height(entry)), _at(BUNKER + Vector2(-3.5, 0), base + 2.6))


func _build_platform(label: String, at: Vector2, height: float, lift_count: int) -> void:
	var deck := _high_ground(at, Vector2(2.2, 2.0)) + height
	_box(label, _at(at, deck - 0.15), Vector3(4.4, 0.3, 4.0), _steel)
	for x in [-1.85, 1.85]:
		for z in [-1.65, 1.65]:
			var foot := at + Vector2(x, z)
			var ground := _height(foot) - 0.1
			_box("PlatformLeg", _at(foot, (ground + deck) * 0.5),
				Vector3(0.35, deck - ground, 0.35), _steel)
	var approach := at + Vector2(0, 11)
	_ramp("PlatformRamp", _at(approach, _height(approach)), _at(at + Vector2(0, 1.9), deck))
	_box("Parapet", _at(at + Vector2(1.95, -0.8), deck + 0.45), Vector3(0.25, 0.9, 2.0), _cover)
	_pad(label + "LiftWest", at + Vector2(-4.3, 0), at)
	if lift_count == 2:
		_pad(label + "LiftEast", at + Vector2(4.3, 0), at)


func _spawn_screen() -> void:
	var at := Vector2(1.5, 12)
	var top := _high_ground(at, Vector2(0.2, 2.2)) + 2.5
	var bottom := _height(at) - 0.5
	_box("SpawnScreen", _at(at, (top + bottom) * 0.5), Vector3(0.35, top - bottom, 4.4), _concrete)


func _build_covers(template: CSGBox3D, placements: Array) -> void:
	for index in COVERS.size():
		var at: Vector2 = COVERS[index]
		if not _clear(at, placements):
			continue
		var block := template.duplicate() as CSGBox3D
		block.name = "TrailCover%02d" % (index + 1)
		var height := _high_ground(at, Vector2(1.05, 0.6))
		var bottom := _height(at) - 0.35
		var top := height + 1.0
		block.size.y = top - bottom
		block.position = _at(at, (top + bottom) * 0.5)
		add_child(block)


func _clear(at: Vector2, placements: Array) -> bool:
	for item: Dictionary in placements:
		var point: Array = item["position"]
		if at.distance_to(Vector2(point[0], point[2])) < 2.6:
			return false
	return true


func _pad(label: String, at: Vector2, target: Vector2) -> void:
	var top := _high_ground(at, Vector2(0.85, 0.85)) + 0.025
	_foundation("LiftFooting", at, Vector2(1.7, 1.7), top)
	var lift := JUMP_PAD.instantiate() as ArenaJumpPad
	lift.name = label
	lift.position = _at(at, top)
	lift.direction = Vector3(target.x - at.x, 0, target.y - at.y)
	add_child(lift)


func _ramp(label: String, from: Vector3, to: Vector3) -> void:
	var rise := to - from
	var surface := _box(label, (from + to) * 0.5 - Vector3.UP * 0.11,
		Vector3(2.4, 0.20, rise.length() + 0.35), _steel)
	surface.basis = Basis.looking_at(rise.normalized(), Vector3.UP)


func _foundation(label: String, at: Vector2, size: Vector2, top: float) -> void:
	var bottom := top
	for x in [-1.0, 0.0, 1.0]:
		for z in [-1.0, 0.0, 1.0]:
			bottom = minf(bottom, _height(at + Vector2(size.x * x, size.y * z) * 0.5))
	bottom -= 0.22
	_box(label, _at(at, (bottom + top) * 0.5), Vector3(size.x, top - bottom, size.y), _concrete)


func _high_ground(at: Vector2, extents: Vector2) -> float:
	var top := _height(at)
	for x in [-1.0, 0.0, 1.0]:
		for z in [-1.0, 0.0, 1.0]:
			top = maxf(top, _height(at + extents * Vector2(x, z)))
	return top


func _height(at: Vector2) -> float:
	return float(_data.call("get_height", _at(at, 0.0)))


func _at(at: Vector2, height: float) -> Vector3:
	return Vector3(at.x, height, at.y)


func _box(label: String, at: Vector3, size: Vector3, material: Material) -> CSGBox3D:
	var box := CSGBox3D.new()
	box.name = label
	box.size = size
	box.position = at
	box.material = material
	box.use_collision = true
	add_child(box, true)
	return box
