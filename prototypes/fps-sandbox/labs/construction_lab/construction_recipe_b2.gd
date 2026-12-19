class_name ConstructionRecipeB2
extends RefCounted

## P0.1.5/B.2 experimental pilot scene: the complete two-level axis-2m cabin
## plus the same stations as the P0.1.5 audit, built with the B.2 pilot kit
## and clearly provisional visuals for pieces not produced in B.2. Independent
## rope prototypes are placed as static technical props at selected post joints
## (no dynamic rope assembly).

const GROUND_FLOOR_Y := 0.30
const FLOOR_TOP_Y := 0.44
const UPPER_FLOOR_Y := 2.94
const UPPER_TOP_Y := 3.08
const BEAM_ORIGIN_Y := 2.72
const EW_BASIS := Basis(Vector3.UP, -PI * 0.5)
const ROPE_MODEL := "res://assets/environment/construction/b2/glb/ostravon-b2-rope-lashing-v1.glb"
const ROPE_MOUNT_Y := 0.094508
const ROPE_COLLAR_CENTER_Y := 2.62


static func build(world: ConstructionWorld) -> Dictionary:
	if world == null:
		return {}
	var counts: Dictionary = {"rope_props": 0}
	_remove_obstacles(world)
	_build_axis_cabin(world, counts)
	_build_foundation_station(world, counts)
	_build_frame_station(world, counts)
	_build_wall_station_with_posts(world, counts)
	_build_wall_station_without_posts(world, counts)
	_build_junction_station(world, counts)
	_add_label(world, "CABANE B.2 — kit pilote pin fumé + cordages (trame 2,00 m)", Vector3(1.0, 6.5, 3.0))
	_add_label(world, "FONDATIONS & PLANCHERS B.2 — rives exposées 0,11 m", Vector3(-7.5, 1.4, -8.2))
	_add_label(world, "CHARPENTE B.2 — poteaux/poutres 1 m et 2 m, T milieu, cordage", Vector3(9.0, 4.1, -8.4))
	_add_label(world, "MURS AVEC POTEAUX — B vertical (ouverture provisoire)", Vector3(6.4, 4.7, 0.9))
	_add_label(world, "MURS SANS POTEAUX — C rondins (ouverture provisoire)", Vector3(11.6, 2.4, 0.9))
	_add_label(world, "JONCTIONS — variantes A/B/C, L/T/croix, demi-murs provisoires", Vector3(-8.0, 3.0, -0.1))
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
	# Ground walls: north/south keep horizontal planks A; west uses half-logs C;
	# east uses vertical board-and-batten B. Door/window stay provisional.
	_place(world, "wall", Vector3(0.0, FLOOR_TOP_Y, -1.0), Basis.IDENTITY, counts)
	_place(world, "door_frame", Vector3(2.0, FLOOR_TOP_Y, -1.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(0.0, FLOOR_TOP_Y, 7.0), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(2.0, FLOOR_TOP_Y, 7.0), Basis.IDENTITY, counts)
	for z: float in [0.0, 2.0, 4.0, 6.0]:
		_place(world, "wall_halflog", Vector3(-1.0, FLOOR_TOP_Y, z), EW_BASIS, counts)
		_place(world, "wall_vertical", Vector3(3.0, FLOOR_TOP_Y, z), EW_BASIS, counts)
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
		_place(world, "wall_halflog", Vector3(-1.0, UPPER_TOP_Y, z), EW_BASIS, counts)
	for z: float in [0.0, 2.0, 6.0]:
		_place(world, "wall_vertical", Vector3(3.0, UPPER_TOP_Y, z), EW_BASIS, counts)
	_place(world, "window_wall", Vector3(3.0, UPPER_TOP_Y, 4.0), EW_BASIS, counts)
	# Static independent rope prototypes at the four corner posts below the loft.
	for corner: Vector2 in [Vector2(-1, -1), Vector2(3, -1), Vector2(-1, 7), Vector2(3, 7)]:
		_add_rope_prop(world, Vector3(corner.x, ROPE_COLLAR_CENTER_Y - ROPE_MOUNT_Y, corner.y), counts)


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
	for z: float in [-7.0, -3.0]:
		_place(world, "beam_2m", Vector3(8.0, BEAM_ORIGIN_Y, z), Basis.IDENTITY, counts)
		_place(world, "beam_2m", Vector3(10.0, BEAM_ORIGIN_Y, z), Basis.IDENTITY, counts)
	for x: float in [7.0, 11.0]:
		_place(world, "beam_2m", Vector3(x, BEAM_ORIGIN_Y, -6.0), EW_BASIS, counts)
		_place(world, "beam_2m", Vector3(x, BEAM_ORIGIN_Y, -4.0), EW_BASIS, counts)
	_place(world, "beam_2m", Vector3(8.0, BEAM_ORIGIN_Y, -6.0), EW_BASIS, counts)
	_place(world, "beam_1m", Vector3(11.5, BEAM_ORIGIN_Y, -5.0), Basis.IDENTITY, counts)
	for corner: Vector2 in [Vector2(7, -7), Vector2(11, -7), Vector2(7, -3), Vector2(11, -3)]:
		_add_rope_prop(world, Vector3(corner.x, ROPE_COLLAR_CENTER_Y - ROPE_MOUNT_Y, corner.y), counts)


static func _build_wall_station_with_posts(world: ConstructionWorld, counts: Dictionary) -> void:
	var center := Vector3(7.0, 0.0, 3.0)
	_place(world, "foundation", center, Basis.IDENTITY, counts)
	_place(world, "floor", center + Vector3(0.0, GROUND_FLOOR_Y, 0.0), Basis.IDENTITY, counts)
	for corner: Vector2 in [Vector2(6, 2), Vector2(8, 2), Vector2(6, 4), Vector2(8, 4)]:
		_place_post(world, Vector3(corner.x, FLOOR_TOP_Y, corner.y), counts)
	_place(world, "door_frame", Vector3(7.0, FLOOR_TOP_Y, 2.0), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(7.0, FLOOR_TOP_Y, 4.0), Basis.IDENTITY, counts)
	_place(world, "wall_vertical", Vector3(6.0, FLOOR_TOP_Y, 3.0), EW_BASIS, counts)
	_place(world, "wall_vertical", Vector3(8.0, FLOOR_TOP_Y, 3.0), EW_BASIS, counts)


static func _build_wall_station_without_posts(world: ConstructionWorld, counts: Dictionary) -> void:
	var center := Vector3(11.0, 0.0, 3.0)
	_place(world, "foundation", center, Basis.IDENTITY, counts)
	_place(world, "floor", center + Vector3(0.0, GROUND_FLOOR_Y, 0.0), Basis.IDENTITY, counts)
	_place(world, "wall_halflog", Vector3(11.0, FLOOR_TOP_Y, 2.0), Basis.IDENTITY, counts)
	_place(world, "door_frame", Vector3(11.0, FLOOR_TOP_Y, 4.0), Basis.IDENTITY, counts)
	_place(world, "window_wall", Vector3(10.0, FLOOR_TOP_Y, 3.0), EW_BASIS, counts)
	_place(world, "wall_halflog", Vector3(12.0, FLOOR_TOP_Y, 3.0), EW_BASIS, counts)


static func _build_junction_station(world: ConstructionWorld, counts: Dictionary) -> void:
	for x: float in [-9.0, -7.0]:
		for z: float in [2.0, 4.0]:
			_place(world, "foundation", Vector3(x, 0.0, z), Basis.IDENTITY, counts)
			_place(world, "floor", Vector3(x, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-9.0, FLOOR_TOP_Y, 1.0), Basis.IDENTITY, counts)
	_place(world, "wall_vertical", Vector3(-7.0, FLOOR_TOP_Y, 1.0), Basis.IDENTITY, counts)
	_place(world, "wall_halflog", Vector3(-10.0, FLOOR_TOP_Y, 2.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(-10.0, FLOOR_TOP_Y, 4.0), EW_BASIS, counts)
	_place(world, "wall_vertical", Vector3(-6.0, FLOOR_TOP_Y, 2.0), EW_BASIS, counts)
	_place(world, "half_wall", Vector3(-6.0, FLOOR_TOP_Y, 3.5), EW_BASIS, counts)
	_place(world, "half_wall", Vector3(-6.0, FLOOR_TOP_Y, 4.5), EW_BASIS, counts)
	_place(world, "wall", Vector3(-9.0, FLOOR_TOP_Y, 5.0), Basis.IDENTITY, counts)
	_place(world, "wall_halflog", Vector3(-9.0, FLOOR_TOP_Y, 3.0), Basis.IDENTITY, counts)
	_place(world, "wall_halflog", Vector3(-7.0, FLOOR_TOP_Y, 3.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-8.0, FLOOR_TOP_Y, 2.0), EW_BASIS, counts)
	_place(world, "wall_vertical", Vector3(-8.0, FLOOR_TOP_Y, 4.0), EW_BASIS, counts)


static func _add_rope_prop(world: ConstructionWorld, origin: Vector3, counts: Dictionary) -> void:
	if not ResourceLoader.exists(ROPE_MODEL):
		return
	var packed := load(ROPE_MODEL) as PackedScene
	if packed == null:
		return
	var instance := packed.instantiate()
	if not instance is Node3D:
		if instance != null:
			instance.free()
		return
	var node := instance as Node3D
	var index := int(counts.get("rope_props", 0)) + 1
	counts["rope_props"] = index
	node.name = "B2RopeProp_%d" % index
	node.position = origin
	world.add_child(node)
	if world.has_method("apply_b2_materials"):
		world.call("apply_b2_materials", node)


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
	label.modulate = Color(0.72, 0.95, 0.84, 1.0)
	label.outline_modulate = Color(0.05, 0.05, 0.05, 0.9)
	label.outline_size = 8
	world.add_child(label)
