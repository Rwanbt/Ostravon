class_name ConstructionRecipeP015
extends RefCounted

## P0.1.5 experimental comparison recipe (axis grid 2.00 m, Option B proposal).
## Builds one coherent two-level cabin plus isolated stations for multiple
## foundations, post/beam junctions, walls with posts, walls without posts and
## post-free L/T/cross junctions, leaving a free-build area. This scene is an
## experiment and does not replace the P0.1.4 contract.

const GROUND_FLOOR_Y := 0.30
const FLOOR_TOP_Y := 0.44
const UPPER_FLOOR_Y := 2.94
const UPPER_TOP_Y := 3.08
const BEAM_ORIGIN_Y := 2.72
const EW_BASIS := Basis(Vector3.UP, -PI * 0.5)


static func build(world: ConstructionWorld) -> Dictionary:
	if world == null:
		return {}
	var counts: Dictionary = {}
	_remove_obstacles(world)
	_build_axis_cabin(world, counts)
	_build_foundation_station(world, counts)
	_build_frame_station(world, counts)
	_build_wall_station_with_posts(world, counts)
	_build_wall_station_without_posts(world, counts)
	_build_junction_station(world, counts)
	_add_label(world, "CABANE AXE 2 m — poteaux aux angles, murs alignés, 2 niveaux", Vector3(1.0, 6.5, 3.0))
	_add_label(world, "FONDATIONS — rives exposées 0,11 m, empilement", Vector3(-7.5, 1.4, -8.2))
	_add_label(world, "CHARPENTE — trame 2 m, T en milieu de poutre, 1 m", Vector3(9.0, 4.1, -8.4))
	_add_label(world, "MURS AVEC POTEAUX — utile 1,78 m", Vector3(6.2, 4.4, 0.7))
	_add_label(world, "MURS SANS POTEAUX — 2,00 m, L/T/croix", Vector3(11.8, 2.6, 0.7))
	_add_label(world, "JONCTIONS — L, T, croix, demi-murs", Vector3(-8.0, 3.0, -0.1))
	_add_label(world, "ZONE LIBRE — assemblage au choix (B, M, R, F3)", Vector3(-8.0, 1.1, 10.5))
	return counts


static func _remove_obstacles(world: ConstructionWorld) -> void:
	for obstacle_name: String in ["ObstacleA", "ObstacleB"]:
		var obstacle := world.get_node_or_null(obstacle_name)
		if obstacle != null:
			world.remove_child(obstacle)
			obstacle.queue_free()


static func _build_axis_cabin(world: ConstructionWorld, counts: Dictionary) -> void:
	for z: float in [0.0, 2.0, 4.0, 6.0]:
		for x: float in [0.0, 2.0]:
			_place(world, "foundation", Vector3(x, 0.0, z), Basis.IDENTITY, counts)
			_place(world, "floor", Vector3(x, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	# Structural posts on the 2.00 m grid: perimeter ground + upper nodes except
	# the west opening span where the stair keeps its clear headroom.
	for x: float in [-1.0, 3.0]:
		for z: float in [-1.0, 1.0, 3.0, 5.0, 7.0]:
			_place_post(world, Vector3(x, FLOOR_TOP_Y, z), counts)
	for z: float in [-1.0, 7.0]:
		_place_post(world, Vector3(1.0, FLOOR_TOP_Y, z), counts)
	for x: float in [-1.0, 1.0, 3.0]:
		for z: float in [-1.0, 7.0]:
			_place_post(world, Vector3(x, UPPER_TOP_Y, z), counts)
	for z: float in [1.0, 3.0, 5.0]:
		_place_post(world, Vector3(3.0, UPPER_TOP_Y, z), counts)
	# Ground walls sit on the structural axis lines (z = -1 / +7, x = -1 / +3).
	_place(world, "wall", Vector3(0.0, FLOOR_TOP_Y, -1.0), Basis.IDENTITY, counts)
	_place(world, "door_frame", Vector3(2.0, FLOOR_TOP_Y, -1.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(0.0, FLOOR_TOP_Y, 7.0), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(2.0, FLOOR_TOP_Y, 7.0), Basis.IDENTITY, counts)
	for z: float in [0.0, 2.0, 4.0, 6.0]:
		_place(world, "wall", Vector3(-1.0, FLOOR_TOP_Y, z), EW_BASIS, counts)
		_place(world, "wall", Vector3(3.0, FLOOR_TOP_Y, z), EW_BASIS, counts)
	_place(world, "stair", Vector3(0.0, FLOOR_TOP_Y, 3.0), Basis.IDENTITY, counts)
	for z: float in [0.0, 6.0]:
		_place(world, "floor", Vector3(0.0, UPPER_FLOOR_Y, z), Basis.IDENTITY, counts)
	for z: float in [0.0, 2.0, 4.0, 6.0]:
		_place(world, "floor", Vector3(2.0, UPPER_FLOOR_Y, z), Basis.IDENTITY, counts)
	_place(world, "floor_opening", Vector3(0.0, UPPER_FLOOR_Y, 3.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(0.0, UPPER_TOP_Y, -1.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(2.0, UPPER_TOP_Y, -1.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(0.0, UPPER_TOP_Y, 7.0), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(2.0, UPPER_TOP_Y, 7.0), Basis.IDENTITY, counts)
	for z: float in [0.0, 2.0, 4.0, 6.0]:
		_place(world, "wall", Vector3(-1.0, UPPER_TOP_Y, z), EW_BASIS, counts)
	for z: float in [0.0, 2.0, 6.0]:
		_place(world, "wall", Vector3(3.0, UPPER_TOP_Y, z), EW_BASIS, counts)
	_place(world, "window_wall", Vector3(3.0, UPPER_TOP_Y, 4.0), EW_BASIS, counts)


static func _build_foundation_station(world: ConstructionWorld, counts: Dictionary) -> void:
	for x: float in [-8.0, -6.0]:
		for z: float in [-6.0, -4.0]:
			_place(world, "foundation", Vector3(x, 0.0, z), Basis.IDENTITY, counts)
	_place(world, "foundation", Vector3(-8.0, 0.30, -4.0), Basis.IDENTITY, counts)
	for x: float in [-8.0, -6.0]:
		_place(world, "floor", Vector3(x, GROUND_FLOOR_Y, -6.0), Basis.IDENTITY, counts)
	for pos: Vector3 in [
		Vector3(-9.0, FLOOR_TOP_Y, -7.0), Vector3(-7.0, FLOOR_TOP_Y, -7.0),
		Vector3(-5.0, FLOOR_TOP_Y, -7.0), Vector3(-5.0, FLOOR_TOP_Y, -5.0),
	]:
		_place_post(world, pos, counts)


static func _build_frame_station(world: ConstructionWorld, counts: Dictionary) -> void:
	for x: float in [8.0, 10.0]:
		for z: float in [-6.0, -4.0]:
			_place(world, "foundation", Vector3(x, 0.0, z), Basis.IDENTITY, counts)
			_place(world, "floor", Vector3(x, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	for x: float in [7.0, 9.0, 11.0]:
		for z: float in [-7.0, -5.0, -3.0]:
			_place_post(world, Vector3(x, FLOOR_TOP_Y, z), counts)
	# Perimeter 2 m beams on the post axes.
	for z: float in [-7.0, -3.0]:
		_place(world, "beam_2m", Vector3(8.0, BEAM_ORIGIN_Y, z), Basis.IDENTITY, counts)
		_place(world, "beam_2m", Vector3(10.0, BEAM_ORIGIN_Y, z), Basis.IDENTITY, counts)
	for x: float in [7.0, 11.0]:
		_place(world, "beam_2m", Vector3(x, BEAM_ORIGIN_Y, -6.0), EW_BASIS, counts)
		_place(world, "beam_2m", Vector3(x, BEAM_ORIGIN_Y, -4.0), EW_BASIS, counts)
	# T junction at mid-span of the north-west 2 m beam, plus a 1 m extension
	# from the east middle post.
	_place(world, "beam_2m", Vector3(8.0, BEAM_ORIGIN_Y, -6.0), EW_BASIS, counts)
	_place(world, "beam_1m", Vector3(11.5, BEAM_ORIGIN_Y, -5.0), Basis.IDENTITY, counts)


static func _build_wall_station_with_posts(world: ConstructionWorld, counts: Dictionary) -> void:
	var center := Vector3(7.0, 0.0, 3.0)
	_place(world, "foundation", center, Basis.IDENTITY, counts)
	_place(world, "floor", center + Vector3(0.0, GROUND_FLOOR_Y, 0.0), Basis.IDENTITY, counts)
	for corner: Vector2 in [Vector2(6, 2), Vector2(8, 2), Vector2(6, 4), Vector2(8, 4)]:
		_place_post(world, Vector3(corner.x, FLOOR_TOP_Y, corner.y), counts)
	_place(world, "door_frame", Vector3(7.0, FLOOR_TOP_Y, 2.0), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(7.0, FLOOR_TOP_Y, 4.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(6.0, FLOOR_TOP_Y, 3.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(8.0, FLOOR_TOP_Y, 3.0), EW_BASIS, counts)


static func _build_wall_station_without_posts(world: ConstructionWorld, counts: Dictionary) -> void:
	var center := Vector3(11.0, 0.0, 3.0)
	_place(world, "foundation", center, Basis.IDENTITY, counts)
	_place(world, "floor", center + Vector3(0.0, GROUND_FLOOR_Y, 0.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(11.0, FLOOR_TOP_Y, 2.0), Basis.IDENTITY, counts)
	_place(world, "door_frame", Vector3(11.0, FLOOR_TOP_Y, 4.0), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(10.0, FLOOR_TOP_Y, 3.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(12.0, FLOOR_TOP_Y, 3.0), EW_BASIS, counts)


static func _build_junction_station(world: ConstructionWorld, counts: Dictionary) -> void:
	for x: float in [-9.0, -7.0]:
		for z: float in [2.0, 4.0]:
			_place(world, "foundation", Vector3(x, 0.0, z), Basis.IDENTITY, counts)
			_place(world, "floor", Vector3(x, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	# North run, west run, east run with two half-walls, south wall and interior
	# partition making T, L and cross junctions without any post.
	_place(world, "wall", Vector3(-9.0, FLOOR_TOP_Y, 1.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-7.0, FLOOR_TOP_Y, 1.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-10.0, FLOOR_TOP_Y, 2.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(-10.0, FLOOR_TOP_Y, 4.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(-6.0, FLOOR_TOP_Y, 2.0), EW_BASIS, counts)
	_place(world, "half_wall", Vector3(-6.0, FLOOR_TOP_Y, 3.5), EW_BASIS, counts)
	_place(world, "half_wall", Vector3(-6.0, FLOOR_TOP_Y, 4.5), EW_BASIS, counts)
	_place(world, "wall", Vector3(-9.0, FLOOR_TOP_Y, 5.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-9.0, FLOOR_TOP_Y, 3.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-7.0, FLOOR_TOP_Y, 3.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-8.0, FLOOR_TOP_Y, 2.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(-8.0, FLOOR_TOP_Y, 4.0), EW_BASIS, counts)


static func _place_post(world: ConstructionWorld, origin: Vector3, counts: Dictionary) -> void:
	_place(world, "post", origin, Basis.IDENTITY, counts)


static func _place(world: ConstructionWorld, profile_id: String, origin: Vector3,
		basis: Basis, counts: Dictionary) -> void:
	var uid := world.place_for_recipe(profile_id, Transform3D(basis, origin))
	if uid > 0:
		counts[profile_id] = int(counts.get(profile_id, 0)) + 1


static func _add_label(world: ConstructionWorld, text: String, position: Vector3) -> void:
	var label := Label3D.new()
	label.name = "ZoneLabel_%d" % world.get_child_count()
	label.text = text
	label.position = position
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 30
	label.pixel_size = 0.008
	label.modulate = Color(0.70, 0.93, 1.0, 1.0)
	label.outline_modulate = Color(0.05, 0.05, 0.05, 0.9)
	label.outline_size = 8
	world.add_child(label)
