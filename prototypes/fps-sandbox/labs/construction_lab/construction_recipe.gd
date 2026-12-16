class_name ConstructionRecipe
extends RefCounted

## Prebuilt two-level cabin for the human recipe scene. Logical pieces are
## created through ConstructionWorld's normal state/node registry so they can
## be aimed at, dismantled, extended and collided with like hand-placed pieces.

const FOUNDATION_Y := 0.0
const FLOOR_BASE_Y := 0.30
const FLOOR_TOP_Y := 0.44
const UPPER_FLOOR_Y := 2.94
const UPPER_WALL_Y := 3.08
const WEST_X := -0.93
const EAST_X := 2.93
const NORTH_Z := -0.93
const SOUTH_Z := 6.93
const DOOR_X := 2.0
const PORCH_STEP_CENTER := Vector3(2.0, 0.11, -1.45)
const PORCH_STEP_SIZE := Vector3(1.6, 0.22, 0.9)
const EAST_WEST_WALL_BASIS := Basis(Vector3.UP, -PI * 0.5)


static func build(world: ConstructionWorld) -> Dictionary:
	var counts: Dictionary = {}
	_build_platform(world, counts)
	_build_ground_walls(world, counts)
	_place(world, "stair", Vector3(0.0, FLOOR_TOP_Y, 3.0), Basis.IDENTITY, counts)
	_build_upper_floor(world, counts)
	_build_upper_walls(world, counts)
	if world != null:
		world.add_recipe_step(PORCH_STEP_CENTER, PORCH_STEP_SIZE)
	return counts


static func _build_platform(world: ConstructionWorld, counts: Dictionary) -> void:
	for z: float in [0.0, 2.0, 4.0, 6.0]:
		for x: float in [0.0, 2.0]:
			_place(world, "foundation", Vector3(x, FOUNDATION_Y, z), Basis.IDENTITY, counts)
			_place(world, "floor", Vector3(x, FLOOR_BASE_Y, z), Basis.IDENTITY, counts)


static func _build_ground_walls(world: ConstructionWorld, counts: Dictionary) -> void:
	_place(world, "wall", Vector3(0.0, FLOOR_TOP_Y, NORTH_Z), Basis.IDENTITY, counts)
	_place(world, "door_frame", Vector3(DOOR_X, FLOOR_TOP_Y, NORTH_Z), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(0.0, FLOOR_TOP_Y, SOUTH_Z), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(DOOR_X, FLOOR_TOP_Y, SOUTH_Z), Basis.IDENTITY, counts)
	for z: float in [0.0, 2.0, 4.0, 6.0]:
		_place(world, "wall", Vector3(WEST_X, FLOOR_TOP_Y, z), EAST_WEST_WALL_BASIS, counts)
		_place(world, "wall", Vector3(EAST_X, FLOOR_TOP_Y, z), EAST_WEST_WALL_BASIS, counts)


static func _build_upper_floor(world: ConstructionWorld, counts: Dictionary) -> void:
	# West column keeps only its north and south landing tiles; the middle two
	# tiles are replaced by the 2 x 4 m floor opening aligned over the stair.
	for z: float in [0.0, 6.0]:
		_place(world, "floor", Vector3(0.0, UPPER_FLOOR_Y, z), Basis.IDENTITY, counts)
	for z: float in [0.0, 2.0, 4.0, 6.0]:
		_place(world, "floor", Vector3(2.0, UPPER_FLOOR_Y, z), Basis.IDENTITY, counts)
	_place(world, "floor_opening", Vector3(0.0, UPPER_FLOOR_Y, 3.0), Basis.IDENTITY, counts)


static func _build_upper_walls(world: ConstructionWorld, counts: Dictionary) -> void:
	_place(world, "wall", Vector3(0.0, UPPER_WALL_Y, NORTH_Z), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(DOOR_X, UPPER_WALL_Y, NORTH_Z), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(0.0, UPPER_WALL_Y, SOUTH_Z), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(DOOR_X, UPPER_WALL_Y, SOUTH_Z), Basis.IDENTITY, counts)
	for z: float in [0.0, 6.0]:
		_place(world, "wall", Vector3(WEST_X, UPPER_WALL_Y, z), EAST_WEST_WALL_BASIS, counts)
	for z: float in [2.0, 4.0]:
		# The middle west modules sit on the floor opening edge trims.
		_place(world, "wall", Vector3(WEST_X, UPPER_WALL_Y, z), EAST_WEST_WALL_BASIS, counts)
	for z: float in [0.0, 2.0, 6.0]:
		_place(world, "wall", Vector3(EAST_X, UPPER_WALL_Y, z), EAST_WEST_WALL_BASIS, counts)
	_place(world, "window_wall", Vector3(EAST_X, UPPER_WALL_Y, 4.0), EAST_WEST_WALL_BASIS, counts)


static func _place(world: ConstructionWorld, profile_id: String, origin: Vector3,
		basis: Basis, counts: Dictionary) -> void:
	if world == null:
		return
	var uid := world.place_for_recipe(profile_id, Transform3D(basis, origin))
	if uid > 0:
		counts[profile_id] = int(counts.get(profile_id, 0)) + 1
