class_name ConstructionRecipeP016
extends RefCounted

## P0.1.6 experimental roof recipe.
##
## Builds six review zones on the P0.1.5 axis-2m base contract:
## A monopitch cabin (26 deg), B two-pane gable cabin (26 deg),
## C L-shaped house with two orthogonal roof volumes, D open post shelter
## (45 deg, exposed inclined rafters), E accessible attic with stair/opening
## and F an empty free-build area. Pieces are placed by recipe transform;
## snapping/collision behaviour is covered by construction_p016_test.gd.

const GROUND_FLOOR_Y := 0.30
const FLOOR_TOP_Y := 0.44
const UPPER_FLOOR_Y := 2.94
const UPPER_WALL_Y := 3.08
const WALL_HEIGHT := 2.5
const WALL_TOP := FLOOR_TOP_Y + WALL_HEIGHT
const UPPER_WALL_TOP := UPPER_WALL_Y + WALL_HEIGHT
const BEAM_ORIGIN_Y := 2.72
const EW_BASIS := Basis(Vector3.UP, -PI * 0.5)
const ROT_180 := Basis(Vector3.UP, PI)
const ROT_90 := Basis(Vector3.UP, PI * 0.5)


static func build(world: ConstructionWorld) -> Dictionary:
	if world == null:
		return {}
	var counts: Dictionary = {}
	_remove_obstacles(world)
	_build_monopitch_cabin(world, counts)
	_build_two_pane_cabin(world, counts)
	_build_l_house(world, counts)
	_build_open_post_shelter(world, counts)
	_build_accessible_attic(world, counts)
	_add_label(world, "A — CABANE MONOPENTE 26° (débord de toit)", Vector3(-10.0, 6.2, -4.0))
	_add_label(world, "B — CABANE DEUX PENTES 26° (faîtière, pignons)", Vector3(-5.0, 6.3, -9.0))
	_add_label(world, "C — MAISON EN L (volumes orthogonaux, coins)", Vector3(3.0, 6.3, -9.0))
	_add_label(world, "D — ABRI SUR POTEAUX 45° (sans mur, chevrons)", Vector3(9.0, 7.1, -9.0))
	_add_label(world, "E — COMBLES ACCESSIBLES 26° (escalier + trémie)", Vector3(-7.0, 8.7, 4.0))
	_add_label(world, "F — ZONE LIBRE (assemblage au choix)", Vector3(5.5, 1.8, 8.5))
	return counts


static func _remove_obstacles(world: ConstructionWorld) -> void:
	for obstacle_name: String in ["ObstacleA", "ObstacleB"]:
		var obstacle := world.get_node_or_null(obstacle_name)
		if obstacle != null:
			world.remove_child(obstacle)
			obstacle.queue_free()


static func _build_monopitch_cabin(world: ConstructionWorld, counts: Dictionary) -> void:
	var cx := -10.0
	var cz := -4.0
	_place(world, "foundation", Vector3(cx, 0.0, cz), Basis.IDENTITY, counts)
	_place(world, "floor", Vector3(cx, GROUND_FLOOR_Y, cz), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(cx, FLOOR_TOP_Y, -5.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(cx, FLOOR_TOP_Y, -3.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(-11.0, FLOOR_TOP_Y, cz), EW_BASIS, counts)
	_place(world, "wall", Vector3(-9.0, FLOOR_TOP_Y, cz), EW_BASIS, counts)
	var slope_id := "roof_slope_2m_26"
	var slope_profile := world.catalog.profile(slope_id)
	var first := Transform3D(Basis.IDENTITY, Vector3(cx, WALL_TOP, -4.0))
	_place_transform(world, slope_id, first, counts)
	var overhang_id := "roof_overhang_2m_26"
	_place_transform(world, overhang_id, _overhang_transform(world, slope_profile, first, overhang_id), counts)
	var ridge_bottom := WALL_TOP + float(slope_profile["roof"]["rise_m"])
	_place_transform(world, "roof_ridge_beam_2m",
		Transform3D(Basis.IDENTITY, Vector3(cx, ridge_bottom - 0.22, -3.0)), counts)
	for post_x: float in [cx - 0.75, cx + 0.75]:
		var post_origin_y := ridge_bottom - 0.22 - WALL_HEIGHT
		_place(world, "post", Vector3(post_x, post_origin_y, -3.0), Basis.IDENTITY, counts)


static func _build_two_pane_cabin(world: ConstructionWorld, counts: Dictionary) -> void:
	var cx := -5.0
	for z: float in [-10.0, -8.0]:
		_place(world, "foundation", Vector3(cx, 0.0, z), Basis.IDENTITY, counts)
		_place(world, "floor", Vector3(cx, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	_place(world, "door_frame", Vector3(cx, FLOOR_TOP_Y, -11.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(cx, FLOOR_TOP_Y, -7.0), Basis.IDENTITY, counts)
	for x: float in [-6.0, -4.0]:
		for z: float in [-10.0, -8.0]:
			_place(world, "wall", Vector3(x, FLOOR_TOP_Y, z), EW_BASIS, counts)
	var base := Transform3D(Basis.IDENTITY, Vector3(cx, WALL_TOP, -10.0))
	_build_gable_roof(world, 26, base, 2.0, counts, {
		"overhang": true,
		"gables": [-1.0, 1.0],
	})


static func _build_l_house(world: ConstructionWorld, counts: Dictionary) -> void:
	for bay: Vector2 in [Vector2(2, -10), Vector2(4, -10), Vector2(2, -8)]:
		_place(world, "foundation", Vector3(bay.x, 0.0, bay.y), Basis.IDENTITY, counts)
		_place(world, "floor", Vector3(bay.x, GROUND_FLOOR_Y, bay.y), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(2.0, FLOOR_TOP_Y, -11.0), Basis.IDENTITY, counts)
	_place(world, "door_frame", Vector3(4.0, FLOOR_TOP_Y, -11.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(2.0, FLOOR_TOP_Y, -7.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(4.0, FLOOR_TOP_Y, -9.0), Basis.IDENTITY, counts)
	_place(world, "wall", Vector3(1.0, FLOOR_TOP_Y, -10.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(1.0, FLOOR_TOP_Y, -8.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(3.0, FLOOR_TOP_Y, -8.0), EW_BASIS, counts)
	_place(world, "wall", Vector3(5.0, FLOOR_TOP_Y, -10.0), EW_BASIS, counts)
	# Main wing: ridge along X over x[1..3], z[-11..-7].
	var main_base := Transform3D(Basis.IDENTITY, Vector3(2.0, WALL_TOP, -10.0))
	_build_gable_roof(world, 26, main_base, 2.0, counts, {"gables": [-1.0]})
	# Perpendicular wing: ridge along Z over z[-11..-9], x[1..5].
	var wing_base := Transform3D(ROT_90, Vector3(2.0, WALL_TOP, -10.0))
	_build_gable_roof(world, 26, wing_base, 2.0, counts, {"gables": [1.0]})


static func _build_open_post_shelter(world: ConstructionWorld, counts: Dictionary) -> void:
	var cx := 9.0
	for z: float in [-10.0, -8.0]:
		_place(world, "foundation", Vector3(cx, 0.0, z), Basis.IDENTITY, counts)
		_place(world, "floor", Vector3(cx, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	for x: float in [8.0, 10.0]:
		for z: float in [-11.0, -7.0]:
			_place(world, "post", Vector3(x, FLOOR_TOP_Y, z), Basis.IDENTITY, counts)
	for z: float in [-11.0, -7.0]:
		_place(world, "beam_2m", Vector3(cx, BEAM_ORIGIN_Y, z), Basis.IDENTITY, counts)
	for x: float in [8.0, 10.0]:
		for z: float in [-10.0, -8.0]:
			_place(world, "beam_2m", Vector3(x, BEAM_ORIGIN_Y, z), EW_BASIS, counts)
	var base := Transform3D(Basis.IDENTITY, Vector3(cx, WALL_TOP, -10.0))
	_build_gable_roof(world, 45, base, 2.0, counts, {})
	var slope_profile := world.catalog.profile("roof_slope_2m_45")
	var second := _second_slope_transform(slope_profile, base)
	_place_rafters_under_slope(world, slope_profile, base, counts)
	_place_rafters_under_slope(world, slope_profile, second, counts)
	var rise := float(slope_profile["roof"]["rise_m"])
	_place_transform(world, "roof_ridge_beam_2m",
		Transform3D(Basis.IDENTITY, Vector3(cx, WALL_TOP + rise - 0.22, -9.0)), counts)


static func _build_accessible_attic(world: ConstructionWorld, counts: Dictionary) -> void:
	var x_centers := [-9.0, -7.0, -5.0]
	for z: float in [3.0, 5.0]:
		for x: float in x_centers:
			_place(world, "foundation", Vector3(x, 0.0, z), Basis.IDENTITY, counts)
			_place(world, "floor", Vector3(x, GROUND_FLOOR_Y, z), Basis.IDENTITY, counts)
	for x: float in x_centers:
		_place(world, "wall", Vector3(x, FLOOR_TOP_Y, 2.0), Basis.IDENTITY, counts)
		_place(world, "wall", Vector3(x, FLOOR_TOP_Y, 6.0), Basis.IDENTITY, counts)
	for z: float in [3.0, 5.0]:
		_place(world, "wall", Vector3(-4.0, FLOOR_TOP_Y, z), EW_BASIS, counts)
		if z > 4.0:
			_place(world, "wall", Vector3(-10.0, FLOOR_TOP_Y, z), EW_BASIS, counts)
		else:
			_place(world, "door_frame", Vector3(-10.0, FLOOR_TOP_Y, z), EW_BASIS, counts)
	# Ground stair climbs +X from the west door onto an upper landing at x=-6..-4.
	_place(world, "stair", Vector3(-8.0, FLOOR_TOP_Y, 3.0), ROT_90, counts)
	_place(world, "floor_opening", Vector3(-8.0, UPPER_FLOOR_Y, 3.0), ROT_90, counts)
	for x: float in x_centers:
		_place(world, "floor", Vector3(x, UPPER_FLOOR_Y, 5.0), Basis.IDENTITY, counts)
	_place(world, "floor", Vector3(-5.0, UPPER_FLOOR_Y, 3.0), Basis.IDENTITY, counts)
	for x: float in x_centers:
		_place(world, "wall", Vector3(x, UPPER_WALL_Y, 2.0), Basis.IDENTITY, counts)
		_place(world, "wall", Vector3(x, UPPER_WALL_Y, 6.0), Basis.IDENTITY, counts)
	for z: float in [3.0, 5.0]:
		_place(world, "wall", Vector3(-4.0, UPPER_WALL_Y, z), EW_BASIS, counts)
		_place(world, "wall", Vector3(-10.0, UPPER_WALL_Y, z), EW_BASIS, counts)
	for x: float in x_centers:
		var module_base := Transform3D(Basis.IDENTITY, Vector3(x, UPPER_WALL_TOP, 3.0))
		_build_gable_roof(world, 26, module_base, 2.0, counts, {})
	var central_base := Transform3D(Basis.IDENTITY, Vector3(-7.0, UPPER_WALL_TOP, 3.0))
	var slope_profile := world.catalog.profile("roof_slope_2m_26")
	var gable_profile := world.catalog.profile("roof_gable_4m_26")
	for edge_sign: float in [-1.0, 1.0]:
		var transform_value := _gable_transform(slope_profile, central_base, edge_sign, 6.0)
		_place_transform(world, str(gable_profile["id"]), transform_value, counts)


static func _build_gable_roof(world: ConstructionWorld, pitch: int, first: Transform3D,
		width_m: float, counts: Dictionary, options: Dictionary) -> Transform3D:
	var slope_id := "roof_slope_2m_%d" % pitch
	var slope_profile := world.catalog.profile(slope_id)
	_place_transform(world, slope_id, first, counts)
	var second := _second_slope_transform(slope_profile, first)
	_place_transform(world, slope_id, second, counts)
	var cap_id := "roof_ridge_2m_%d" % pitch
	var cap_profile := world.catalog.profile(cap_id)
	_place_transform(world, cap_id, _ridge_cap_transform(slope_profile, cap_profile, first), counts)
	if bool(options.get("overhang", false)):
		var overhang_id := "roof_overhang_2m_%d" % pitch
		_place_transform(world, overhang_id,
			_overhang_transform(world, slope_profile, first, overhang_id), counts)
		_place_transform(world, overhang_id,
			_overhang_transform(world, slope_profile, second, overhang_id), counts)
	var gable_profile := world.catalog.profile("roof_gable_4m_%d" % pitch)
	var gable_edges: Array = options.get("gables", [])
	for raw_sign: Variant in gable_edges:
		var transform_value := _gable_transform(slope_profile, first, float(raw_sign), width_m)
		_place_transform(world, str(gable_profile["id"]), transform_value, counts)
	return second


static func _second_slope_transform(slope_profile: Dictionary, first: Transform3D) -> Transform3D:
	var ridge_local := _anchor_position(slope_profile, "ridge_join")
	var target_position: Vector3 = first * ridge_local
	var second_basis := first.basis * ROT_180
	return Transform3D(second_basis, target_position - second_basis * ridge_local)


static func _ridge_cap_transform(slope_profile: Dictionary, cap_profile: Dictionary,
		first: Transform3D) -> Transform3D:
	var ridge_local := _anchor_position(slope_profile, "ridge_cap")
	var base_local := _anchor_position(cap_profile, "base")
	var target_position: Vector3 = first * ridge_local
	var cap_basis := first.basis
	return Transform3D(cap_basis, target_position - cap_basis * base_local)


static func _overhang_transform(world: ConstructionWorld, slope_profile: Dictionary,
		slope_transform: Transform3D, overhang_id: String) -> Transform3D:
	var overhang_profile := world.catalog.profile(overhang_id)
	var eave_local := _anchor_position(slope_profile, "eave_join")
	var attach_local := _anchor_position(overhang_profile, "attach_eave")
	var target_position: Vector3 = slope_transform * eave_local
	var overhang_basis := slope_transform.basis
	return Transform3D(overhang_basis, target_position - overhang_basis * attach_local)


static func _gable_transform(slope_profile: Dictionary, first: Transform3D,
		edge_sign: float, total_width_m: float) -> Transform3D:
	var ridge_local := _anchor_position(slope_profile, "ridge_cap")
	var origin_position: Vector3 = first * Vector3(edge_sign * total_width_m * 0.5, 0.0, ridge_local.z)
	var gable_basis := first.basis * EW_BASIS
	return Transform3D(gable_basis, Vector3(origin_position.x, first.origin.y, origin_position.z))


static func _place_rafters_under_slope(world: ConstructionWorld, slope_profile: Dictionary,
		slope_transform: Transform3D, counts: Dictionary) -> void:
	var pitch_rad := deg_to_rad(float(slope_profile["roof"]["pitch_degrees"]))
	var thickness := float(slope_profile["roof"]["thickness_m"])
	var normal := slope_transform.basis * Vector3(0.0, cos(pitch_rad), -sin(pitch_rad))
	var rafter_id := "roof_rafter_2m_%d" % int(round(float(slope_profile["roof"]["pitch_degrees"])))
	for local_x: float in [-0.70, 0.70]:
		var origin := slope_transform * Vector3(local_x, 0.0, 0.0) - normal * thickness
		_place_transform(world, rafter_id, Transform3D(slope_transform.basis, origin), counts)


static func _anchor_position(profile: Dictionary, anchor_id: String) -> Vector3:
	for anchor: Dictionary in profile.get("anchors", []):
		if str(anchor.get("id", "")) == anchor_id:
			var raw: Array = anchor["position"]
			return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return Vector3.ZERO


static func _place(world: ConstructionWorld, profile_id: String, origin: Vector3,
		basis: Basis, counts: Dictionary) -> void:
	_place_transform(world, profile_id, Transform3D(basis, origin), counts)


static func _place_transform(world: ConstructionWorld, profile_id: String,
		transform_value: Transform3D, counts: Dictionary) -> void:
	var uid := world.place_for_recipe(profile_id, transform_value)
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
