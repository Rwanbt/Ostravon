class_name ConstructionRecipeP014
extends RefCounted

## P0.1.4 audit scene: a coherent prebuilt two-level cabin plus separate
## stations for foundations, timber frame, wall fills, junctions, stairs and an
## empty free-build zone. Stations are built through the normal state registry
## so every piece can be aimed at, dismantled, extended and diagnosed.

const GROUND_FLOOR_Y := 0.30
const FLOOR_TOP_Y := 0.44
const UPPER_FLOOR_Y := 2.94
const EW_WALL_BASIS := Basis(Vector3.UP, -PI * 0.5)


static func build(world: ConstructionWorld) -> Dictionary:
	if world == null:
		return {}
	var counts: Dictionary = {}
	for obstacle_name: String in ["ObstacleA", "ObstacleB"]:
		var obstacle := world.get_node_or_null(obstacle_name)
		if obstacle != null:
			world.remove_child(obstacle)
			obstacle.queue_free()
	ConstructionRecipe.build(world)
	_build_foundation_station(world, counts)
	_build_frame_station(world, counts)
	_build_wall_fill_station(world, counts)
	_build_junction_station(world, counts)
	_build_stair_station(world, counts)
	_add_label(world, "CABANE 2 NIVEAUX — porte, fenêtres, escalier, ouverture", Vector3(1.0, 6.2, 3.0))
	_add_label(world, "FONDATIONS — pose, empilement, ordre", Vector3(-9.0, 1.1, -7.6))
	_add_label(world, "CHARPENTE — poteaux/poutres, ajouter +Z", Vector3(8.0, 1.5, -8.2))
	_add_label(world, "REMPLISSAGES — mur, porte, fenêtre entre poteaux", Vector3(8.0, 1.4, 4.1))
	_add_label(world, "JONCTIONS — mur en L, à compléter", Vector3(-9.0, 1.3, 5.9))
	_add_label(world, "ESCALIER — montée/descente sans saut", Vector3(6.0, 1.6, 5.0))
	_add_label(world, "CONSTRUCTION LIBRE — zone vide", Vector3(-10.0, 0.9, 11.0))
	return counts


static func _build_foundation_station(world: ConstructionWorld, counts: Dictionary) -> void:
	for x: float in [-10.0, -8.0]:
		for z: float in [-6.0, -4.0]:
			_place(world, "foundation", Vector3(x, 0.0, z), Basis.IDENTITY, counts)
	_place(world, "foundation", Vector3(-10.0, 0.30, -6.0), Basis.IDENTITY, counts)


static func _build_frame_station(world: ConstructionWorld, counts: Dictionary) -> void:
	var tiles: Array[Vector2] = [
		Vector2(8, -5), Vector2(6, -5), Vector2(10, -5), Vector2(8, -7), Vector2(8, -3),
	]
	for tile: Vector2 in tiles:
		_place(world, "foundation", Vector3(tile.x, 0.0, tile.y), Basis.IDENTITY, counts)
		_place(world, "floor", Vector3(tile.x, GROUND_FLOOR_Y, tile.y), Basis.IDENTITY, counts)
	# Center post and four posts two metres away on the two grid axes.
	_place(world, "post", Vector3(8.0, FLOOR_TOP_Y, -5.0), Basis.IDENTITY, counts)
	_place(world, "post", Vector3(6.0, FLOOR_TOP_Y, -5.0), Basis.IDENTITY, counts)
	_place(world, "post", Vector3(10.0, FLOOR_TOP_Y, -5.0), Basis.IDENTITY, counts)
	_place(world, "post", Vector3(8.0, FLOOR_TOP_Y, -7.0), Basis.IDENTITY, counts)
	_place(world, "post", Vector3(8.0, FLOOR_TOP_Y, -3.0), Basis.IDENTITY, counts)
	# Three beams prebuilt (+X, -X, -Z); the +Z beam is intentionally left for
	# the operator to add on the south face of the centre post.
	_place(world, "beam_2m", Vector3(9.0, 2.72, -5.0), Basis.IDENTITY, counts)
	_place(world, "beam_2m", Vector3(7.0, 2.72, -5.0), Basis.IDENTITY, counts)
	_place(world, "beam_2m", Vector3(8.0, 2.72, -6.0), EW_WALL_BASIS, counts)


static func _build_wall_fill_station(world: ConstructionWorld, counts: Dictionary) -> void:
	var bay_centers: Array[float] = [5.0, 7.0, 9.0, 11.0]
	for x: float in bay_centers:
		_place(world, "foundation", Vector3(x, 0.0, 2.0), Basis.IDENTITY, counts)
		_place(world, "floor", Vector3(x, GROUND_FLOOR_Y, 2.0), Basis.IDENTITY, counts)
	for post_x: float in [4.0, 6.0, 8.0, 10.0, 12.0]:
		_place(world, "post", Vector3(post_x, FLOOR_TOP_Y, 1.0), Basis.IDENTITY, counts)
	var wall_line_z := 2.0 - 0.93
	_place(world, "wall", Vector3(5.0, FLOOR_TOP_Y, wall_line_z), Basis.IDENTITY, counts)
	_place(world, "door_frame", Vector3(7.0, FLOOR_TOP_Y, wall_line_z), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(9.0, FLOOR_TOP_Y, wall_line_z), Basis.IDENTITY, counts)


static func _build_junction_station(world: ConstructionWorld, counts: Dictionary) -> void:
	for x: float in [-10.0, -8.0]:
		for z: float in [2.0, 4.0]:
			_place(world, "foundation", Vector3(x, 0.0, z), Basis.IDENTITY, counts)
			_place(world, "floor", Vector3(x, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	# Two-module north wall and two-module west wall forming an L corner.
	_place(world, "wall", Vector3(-10.0, FLOOR_TOP_Y, 1.07), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-8.0, FLOOR_TOP_Y, 1.07), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-10.93, FLOOR_TOP_Y, 2.0), EW_WALL_BASIS, counts)
	_place(world, "wall", Vector3(-10.93, FLOOR_TOP_Y, 4.0), EW_WALL_BASIS, counts)


static func _build_stair_station(world: ConstructionWorld, counts: Dictionary) -> void:
	for z: float in [7.0, 9.0, 11.0]:
		_place(world, "foundation", Vector3(6.0, 0.0, z), Basis.IDENTITY, counts)
		_place(world, "floor", Vector3(6.0, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	_place(world, "stair", Vector3(6.0, FLOOR_TOP_Y, 8.0), Basis.IDENTITY, counts)
	_place(world, "floor_opening", Vector3(6.0, UPPER_FLOOR_Y, 8.0), Basis.IDENTITY, counts)
	_place(world, "floor", Vector3(6.0, UPPER_FLOOR_Y, 11.0), Basis.IDENTITY, counts)
	for corner: Vector2 in [
		Vector2(5, 10), Vector2(7, 10), Vector2(5, 12), Vector2(7, 12),
	]:
		_place(world, "post", Vector3(corner.x, FLOOR_TOP_Y, corner.y), Basis.IDENTITY, counts)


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
	label.font_size = 32
	label.pixel_size = 0.008
	label.modulate = Color(1.0, 0.92, 0.65, 1.0)
	label.outline_modulate = Color(0.05, 0.05, 0.05, 0.9)
	label.outline_size = 8
	world.add_child(label)
