extends RefCounted

## First two road bridges of the Jalon A valley and the river sector visible on
## the traversed triangle. Decks, abutments, piers and guardrails carry real
## collisions; the water ribbon follows river_xyz instead of a horizontal plane.

const ValleyLayout = preload("res://world/valley/valley_layout.gd")
const ValleyMaterials = preload("res://world/valley/valley_materials.gd")

const DECK_PLANK_LANES := 5
const DECK_PLANK_THICKNESS := 0.08
const DECK_SLAB_DROP := 0.06
const GUARD_POST_SPACING := 3.0
const GUARD_POST_HEIGHT := 1.05
const GUARD_POST_SIZE := 0.12
const GUARD_RAIL_HEIGHT := 1.0
const GUARD_MID_RAIL_HEIGHT := 0.55
const GUARD_RAIL_SIZE := 0.09
const GUARD_COLLIDER_HEIGHT := 1.2
const ABUTMENT_LENGTH := 3.4
const ABUTMENT_HEIGHT := 7.0
const ABUTMENT_DROP := 0.12
const PIER_FRACTIONS: Array[float] = [0.3, 0.7]
const PIER_SIZE_X := 1.4
const PIER_CAP_HEIGHT := 0.35
const APRON_LENGTH := 4.0
const APRON_TOP_DROP := 0.03
const WATER_COLUMNS := 9
const WATER_HALF_WIDTH := 5.0
const WATER_SURFACE_LIFT := 0.035
const WATER_FADE_EDGE := 0.94
const BANK_EXIT_DZ := 8.0
const BANK_EXIT_CHANNEL_OFFSET_M := 4.5
const BANK_EXIT_RAMP_RUN_M := 22.0
const BANK_EXIT_OUTER_M := 30.0
const BANK_EXIT_WIDTH := 1.9
const BANK_EXIT_THICKNESS := 0.32
const BANK_EXIT_FOOT_SINK := 0.22
const BANK_EXIT_HIGH_LIFT := 0.10
const BANK_EXIT_HIGH_PAD_M := 0.3
const BANK_EXIT_UNDERSIDE_CLEARANCE := 0.06
const BANK_EXIT_FOOT_OPEN_RUN := 1.2
const BANK_EXIT_RAIL_HEIGHT := 0.92
const BANK_EXIT_MID_RAIL_HEIGHT := 0.5
const BANK_EXIT_COLLIDER_HEIGHT := 1.05
const BANK_EXIT_RAIL_INSET := 0.06
const BANK_EXIT_POST_SPACING := 2.6
const BANK_EXIT_SUPPORT_SPACING := 4.0
const BANK_EXIT_SAMPLES := 40
const BANK_EXIT_RAIL_LEVELS: Array[float] = [BANK_EXIT_RAIL_HEIGHT, BANK_EXIT_MID_RAIL_HEIGHT]


static func build(lab: Node3D, manifest: Dictionary, terrain_data: Object = null) -> Node3D:
	var root := Node3D.new()
	root.name = "ValleyBridges"
	lab.add_child(root)
	var materials := {
		"concrete": ValleyMaterials.concrete(),
		"stone": ValleyMaterials.stone(),
		"wood": ValleyMaterials.plank(),
		"rust": ValleyMaterials.rust(),
		"steel": ValleyMaterials.steel(),
		"water": ValleyMaterials.water(),
	}
	_build_river(root, manifest, materials["water"])
	for raw: Variant in manifest.get("bridges", []):
		if raw is Dictionary:
			_build_bridge(root, raw as Dictionary, materials)
			_build_bank_exits(root, raw as Dictionary, manifest, materials, terrain_data)
	return root


static func _build_bridge(root: Node3D, spec: Dictionary, materials: Dictionary) -> void:
	var start := ValleyLayout.vec3(spec.get("start", []))
	var end := ValleyLayout.vec3(spec.get("end", []))
	var center := ValleyLayout.vec3(spec.get("center", []))
	var length := float(spec.get("length", absf(end.x - start.x)))
	var width := float(spec.get("width", 5.0))
	var top := float(spec.get("deck_top_y", start.y))
	var thickness := float(spec.get("deck_thickness", 0.5))
	var water_y := float(spec.get("water_y", top - 14.0))
	var body := StaticBody3D.new()
	body.name = str(spec.get("id", "bridge"))
	root.add_child(body)
	_build_deck(body, center, length, width, top, thickness, materials)
	_build_guardrails(body, center, length, width, top, materials,
		float(spec.get("south_entry_gap_m", 0.0)))
	_build_abutments(body, start, end, width, top, thickness, materials)
	_build_piers(body, start, end, width, top, thickness, water_y, materials)


static func _build_deck(body: StaticBody3D, center: Vector3, length: float,
		width: float, top: float, thickness: float, materials: Dictionary) -> void:
	var deck_size := Vector3(length + 0.8, thickness, width)
	var slab_center := Vector3(center.x, top - thickness * 0.5 - DECK_SLAB_DROP * 0.0, center.z)
	_add_mesh_box(body, "DeckSlab", slab_center - Vector3(0.0, DECK_SLAB_DROP, 0.0),
		deck_size, materials["concrete"])
	_add_collision_box(body, "DeckShape", Vector3(center.x, top - thickness * 0.5, center.z),
		deck_size)
	var lane_width := (width - 0.12) / float(DECK_PLANK_LANES)
	for lane in range(DECK_PLANK_LANES):
		var z := center.z - (width - 0.3) * 0.5 + (float(lane) + 0.5) * lane_width
		_add_mesh_box(body, "DeckPlanks%02d" % lane,
			Vector3(center.x, top - DECK_PLANK_THICKNESS * 0.5, z),
			Vector3(length + 0.9, DECK_PLANK_THICKNESS, lane_width - 0.03), materials["wood"])
	for side: float in [-1.0, 1.0]:
		_add_mesh_box(body, "SideBeam", Vector3(center.x, top - thickness - 0.26,
			center.z + side * (width * 0.5 - 0.12)), Vector3(length + 0.8, 0.5, 0.3),
			materials["rust"])


static func _build_guardrails(body: StaticBody3D, center: Vector3, length: float,
		width: float, top: float, materials: Dictionary, south_entry_gap: float = 0.0) -> void:
	var edge := width * 0.5 - GUARD_POST_SIZE * 0.5 - 0.03
	var start_x := center.x - length * 0.5
	var end_x := center.x + length * 0.5
	for side: float in [-1.0, 1.0]:
		var z := center.z + side * edge
		# A south-side gap is the road mouth joining the deck diagonally.
		var rail_start := start_x
		if side > 0.0 and south_entry_gap > 0.0:
			rail_start = minf(end_x - 1.0, start_x + south_entry_gap)
		var rail_length := end_x - rail_start
		if rail_length <= 0.5:
			continue
		var rail_mid := (rail_start + end_x) * 0.5
		var count := int(round(rail_length / GUARD_POST_SPACING)) + 1
		for index in range(count):
			var t := float(index) / float(maxi(1, count - 1))
			var x := rail_start + rail_length * t
			_add_mesh_box(body, "GuardPost", Vector3(x, top + GUARD_POST_HEIGHT * 0.5, z),
				Vector3(GUARD_POST_SIZE, GUARD_POST_HEIGHT, GUARD_POST_SIZE), materials["rust"])
		_add_mesh_box(body, "TopRail", Vector3(rail_mid, top + GUARD_RAIL_HEIGHT, z),
			Vector3(rail_length + 0.24, GUARD_RAIL_SIZE, GUARD_RAIL_SIZE), materials["rust"])
		_add_mesh_box(body, "MidRail", Vector3(rail_mid, top + GUARD_MID_RAIL_HEIGHT, z),
			Vector3(rail_length + 0.24, GUARD_RAIL_SIZE, GUARD_RAIL_SIZE * 0.8), materials["steel"])
		_add_collision_box(body, "RailShape", Vector3(rail_mid, top + GUARD_COLLIDER_HEIGHT * 0.5, z),
			Vector3(rail_length + 0.4, GUARD_COLLIDER_HEIGHT, GUARD_POST_SIZE + 0.08))
		# Corner post closing the road mouth against the remaining guardrail.
		if south_entry_gap > 0.0 and side > 0.0:
			_add_mesh_box(body, "RailMouthPost", Vector3(end_x, top + GUARD_POST_HEIGHT * 0.5, z),
				Vector3(GUARD_POST_SIZE, GUARD_POST_HEIGHT, GUARD_POST_SIZE), materials["rust"])
			_add_mesh_box(body, "RailMouthCap", Vector3(rail_start, top + GUARD_POST_HEIGHT * 0.5, z),
				Vector3(GUARD_POST_SIZE, GUARD_POST_HEIGHT, GUARD_POST_SIZE), materials["rust"])


static func _build_abutments(body: StaticBody3D, start: Vector3, end: Vector3, width: float,
		top: float, thickness: float, materials: Dictionary) -> void:
	var abutment_top := top - thickness - ABUTMENT_DROP
	var size := Vector3(ABUTMENT_LENGTH, ABUTMENT_HEIGHT, width + 1.4)
	for side_end: Array in [[start, -1.0], [end, 1.0]]:
		var point: Vector3 = side_end[0]
		var direction: float = side_end[1]
		var center_x: float = point.x + direction * ABUTMENT_LENGTH * 0.5
		_add_mesh_box(body, "Abutment", Vector3(center_x, abutment_top - ABUTMENT_HEIGHT * 0.5, point.z),
			size, materials["concrete"])
		_add_mesh_box(body, "AbutmentCap", Vector3(center_x, abutment_top + 0.1, point.z),
			Vector3(ABUTMENT_LENGTH + 0.4, 0.28, width + 1.7), materials["stone"])
		# Approach apron slightly embedded in the bank so the deck meets terrain.
		var apron_center := Vector3(point.x + direction * (ABUTMENT_LENGTH - 1.1),
			top - 0.5 - APRON_TOP_DROP, point.z)
		_add_mesh_box(body, "ApproachApron", apron_center - Vector3(0.0, 0.0, 0.0),
			Vector3(APRON_LENGTH, 0.5, width + 0.6), materials["concrete"])
		_add_collision_box(body, "ApproachShape", apron_center,
			Vector3(APRON_LENGTH, 0.5, width + 0.6))


static func _build_piers(body: StaticBody3D, start: Vector3, end: Vector3, width: float,
		top: float, thickness: float, water_y: float, materials: Dictionary) -> void:
	var pier_top := top - thickness - 0.25
	var pier_bottom := water_y - 2.8
	var height := pier_top - pier_bottom
	for fraction: float in PIER_FRACTIONS:
		var x := lerpf(start.x, end.x, fraction)
		var z := lerpf(start.z, end.z, fraction)
		_add_mesh_box(body, "PierColumn", Vector3(x, pier_bottom + height * 0.5, z),
			Vector3(PIER_SIZE_X, height, width - 0.5), materials["stone"])
		_add_mesh_box(body, "PierCap", Vector3(x, pier_top - PIER_CAP_HEIGHT * 0.5, z),
			Vector3(PIER_SIZE_X + 0.5, PIER_CAP_HEIGHT, width - 0.1), materials["concrete"])
		_add_collision_box(body, "PierShape", Vector3(x, pier_bottom + height * 0.5, z),
			Vector3(PIER_SIZE_X, height, width - 0.5))


# Water ribbon: a strip mesh following river_xyz for the traversed sector. Its
# surface height follows the provided water line at every cross-section, and
# its half width stays inside the carved channel (never a plane through banks).
static func _build_river(root: Node3D, manifest: Dictionary, water_material: Material) -> void:
	var raw_points: Array = manifest.get("river_sector", [])
	if raw_points.size() < 2:
		push_error("Valley river sector is empty")
		return
	var points: Array[Vector3] = []
	for raw: Variant in raw_points:
		points.append(ValleyLayout.vec3(raw))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := WATER_COLUMNS
	for index in range(points.size()):
		var current := points[index]
		var previous := points[maxi(0, index - 1)]
		var following := points[mini(points.size() - 1, index + 1)]
		var tangent := following - previous
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			tangent = Vector3(0, 0, 1)
		tangent = tangent.normalized()
		var right := Vector3(tangent.z, 0.0, -tangent.x)
		for column in range(columns):
			var u := (float(column) / float(columns - 1)) * 2.0 - 1.0
			var lateral := u * WATER_HALF_WIDTH
			var vertex := Vector3(current.x + right.x * lateral, current.y + WATER_SURFACE_LIFT - absf(u) * 0.01,
				current.z + right.z * lateral)
			surface.set_normal(Vector3.UP)
			surface.set_uv(Vector2(float(column) / float(columns - 1), float(index) * 0.25))
			surface.set_color(Color(1, 1, 1, 1.0 - smoothstep(WATER_FADE_EDGE, 1.0, absf(u)) * 0.35))
			surface.add_vertex(vertex)
	for index in range(points.size() - 1):
		for column in range(columns - 1):
			var a := index * columns + column
			var b := a + 1
			var c := a + columns
			var d := c + 1
			surface.add_index(a)
			surface.add_index(c)
			surface.add_index(b)
			surface.add_index(b)
			surface.add_index(c)
			surface.add_index(d)
	var mesh := surface.commit()
	var instance := MeshInstance3D.new()
	instance.name = "ValleyRiverWater"
	instance.mesh = mesh
	instance.material_override = water_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	# Thin darker submerged bed strip keeps the channel readable where the
	# transparent surface catches the sky at grazing angles.
	var bed_material := ValleyMaterials.stone()
	bed_material.albedo_color = Color("24332f")
	var bed_instance := MeshInstance3D.new()
	bed_instance.name = "ValleyRiverBedHint"
	bed_instance.mesh = mesh
	bed_instance.material_override = bed_material
	bed_instance.position = Vector3(0.0, -0.55, 0.0)
	bed_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bed_instance)


# Wooden river-access gangways on both banks next to each bridge. The carved
# channel walls are steeper than the walkable slope, so each exit is an
# L-shaped trestle: a ramp rises along the channel from the river bed to a
# square landing, then a straight gangway crosses the carved bank to the bank
# top. Both legs carry collisions and guardrails; the foot stays open so a
# player who slipped into the channel can climb back out.
static func _build_bank_exits(root: Node3D, spec: Dictionary, manifest: Dictionary,
		materials: Dictionary, terrain_data: Object) -> void:
	if terrain_data == null:
		return
	var center := ValleyLayout.vec3(spec.get("center", []))
	var exit_z := center.z + BANK_EXIT_DZ
	for side: float in [-1.0, 1.0]:
		var geometry := _bank_exit_geometry(manifest, terrain_data, exit_z, side)
		if geometry.is_empty():
			continue
		_build_bank_exit(root, spec, geometry, terrain_data, materials)


static func _bank_exit_geometry(manifest: Dictionary, terrain_data: Object, exit_z: float,
		side: float) -> Dictionary:
	var z_start := exit_z - BANK_EXIT_RAMP_RUN_M
	var end_river_x := _river_x_at(manifest, exit_z)
	var foot_x := _river_average_x(manifest, z_start, exit_z) + side * BANK_EXIT_CHANNEL_OFFSET_M
	if is_nan(foot_x) or is_nan(end_river_x):
		return {}
	var top_x := end_river_x + side * BANK_EXIT_OUTER_M
	if absf(top_x - foot_x) < BANK_EXIT_WIDTH * 2.0:
		return {}
	var half_width := BANK_EXIT_WIDTH * 0.5
	# The foot is sunk below the river bed so the ramp emerges flush from the
	# ground: Terrain3D collision can sit slightly under its heightmap, and a
	# raised lip would exceed the walker's step height there.
	var foot_ground := _exit_ground_max(terrain_data, foot_x, z_start, half_width - 0.05, 0.0)
	var foot_y := foot_ground - BANK_EXIT_FOOT_SINK
	var top_ground := _exit_ground_max(terrain_data, top_x, exit_z, BANK_EXIT_HIGH_PAD_M, half_width - 0.05)
	var top_y := top_ground + BANK_EXIT_HIGH_LIFT
	var corner_y := _bank_exit_corner_y(foot_x, z_start, exit_z, side, foot_y, top_x, top_y, terrain_data)
	return {
		"side": side, "z_start": z_start, "exit_z": exit_z, "foot_x": foot_x, "foot_y": foot_y,
		"corner_y": corner_y, "top_x": top_x, "top_y": top_y,
	}


# Raises the corner until both straight legs clear the carved terrain across
# their full width; the legs never tunnel into the slope.
static func _bank_exit_corner_y(foot_x: float, z_start: float, exit_z: float, side: float,
		foot_y: float, top_x: float, top_y: float, terrain_data: Object) -> float:
	var half_width := BANK_EXIT_WIDTH * 0.5
	var ramp_end_z := exit_z - half_width
	var corner_y := foot_y
	for index in range(1, BANK_EXIT_SAMPLES + 1):
		var t := float(index) / float(BANK_EXIT_SAMPLES)
		var z := lerpf(z_start, ramp_end_z, t)
		var ground := _exit_ground_max(terrain_data, foot_x, z, half_width - 0.05, 0.0)
		var needed := (ground + BANK_EXIT_UNDERSIDE_CLEARANCE - (1.0 - t) * foot_y) / t
		corner_y = maxf(corner_y, needed)
	var gangway_x := foot_x + side * half_width
	for index in range(BANK_EXIT_SAMPLES):
		var t := float(index) / float(BANK_EXIT_SAMPLES)
		var x := lerpf(gangway_x, top_x, t)
		var ground := _exit_ground_max(terrain_data, x, exit_z, 0.0, half_width - 0.05)
		var needed := (ground + BANK_EXIT_UNDERSIDE_CLEARANCE - t * top_y) / (1.0 - t)
		corner_y = maxf(corner_y, needed)
	return corner_y


static func _build_bank_exit(root: Node3D, spec: Dictionary, geometry: Dictionary,
		terrain_data: Object, materials: Dictionary) -> void:
	var side := float(geometry["side"])
	var body := StaticBody3D.new()
	body.name = "%s_bank_exit_%s" % [str(spec.get("id", "bridge")), "east" if side > 0.0 else "west"]
	root.add_child(body)
	var half := BANK_EXIT_WIDTH * 0.5
	var foot_x := float(geometry["foot_x"])
	var foot_y := float(geometry["foot_y"])
	var z_start := float(geometry["z_start"])
	var exit_z := float(geometry["exit_z"])
	var corner_y := float(geometry["corner_y"])
	var top_x := float(geometry["top_x"])
	var top_y := float(geometry["top_y"])
	var foot := Vector3(foot_x, foot_y, z_start)
	var ramp_end := Vector3(foot_x, corner_y, exit_z - half)
	_add_exit_deck(body, "Ramp", "RampShape", foot, ramp_end, Vector3(-1.0, 0.0, 0.0),
		BANK_EXIT_WIDTH, materials["wood"])
	var landing_center := Vector3(foot_x, corner_y, exit_z)
	var landing_size := Vector3(BANK_EXIT_WIDTH, BANK_EXIT_THICKNESS, BANK_EXIT_WIDTH)
	var landing_box_center := landing_center - Vector3.UP * BANK_EXIT_THICKNESS * 0.5
	_add_exit_mesh(body, "Landing", landing_size, materials["wood"], Basis.IDENTITY, landing_box_center)
	_add_exit_collider(body, "LandingShape", landing_size, Basis.IDENTITY, landing_box_center)
	var gangway_start := Vector3(foot_x + side * half, corner_y, exit_z)
	var gangway_end := Vector3(top_x, top_y, exit_z)
	_add_exit_deck(body, "Gangway", "GangwayShape", gangway_start, gangway_end,
		Vector3(0.0, 0.0, side), BANK_EXIT_WIDTH, materials["wood"])
	_build_bank_exit_supports(body, terrain_data, materials, foot, ramp_end, landing_center,
		gangway_start, gangway_end)
	_build_bank_exit_rails(body, materials, geometry, foot, ramp_end, gangway_start, gangway_end)


static func _build_bank_exit_supports(body: Node3D, terrain_data: Object, materials: Dictionary,
		foot: Vector3, ramp_end: Vector3, landing_center: Vector3, gangway_start: Vector3,
		gangway_end: Vector3) -> void:
	var material: Material = materials["dark_wood"] if materials.has("dark_wood") else materials["rust"]
	var row_offset := BANK_EXIT_WIDTH * 0.5 - 0.08
	for segment: Array in [[foot, ramp_end], [gangway_start, gangway_end]]:
		var from: Vector3 = segment[0]
		var to: Vector3 = segment[1]
		var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
		var run := flat.length()
		if run < 0.01:
			continue
		var across := Vector3(-flat.z, 0.0, flat.x) / run
		var divisions := maxi(1, int(ceil(run / BANK_EXIT_SUPPORT_SPACING)))
		for row: float in [-1.0, 1.0]:
			for index in range(divisions + 1):
				var t := (float(index) + 0.25) / (float(divisions) + 0.5)
				var top := from.lerp(to, clampf(t, 0.0, 1.0))
				var column := top + across * row * row_offset
				_add_exit_post(body, Vector3(column.x, top.y - BANK_EXIT_THICKNESS, column.z),
					terrain_data, material)
	var corner_offset := BANK_EXIT_WIDTH * 0.5 - 0.08
	for corner_x: float in [-corner_offset, corner_offset]:
		for corner_z: float in [-corner_offset, corner_offset]:
			var column := landing_center + Vector3(corner_x, 0.0, corner_z)
			_add_exit_post(body, Vector3(column.x, column.y - BANK_EXIT_THICKNESS, column.z),
				terrain_data, material)


static func _add_exit_post(body: Node3D, top_center: Vector3, terrain_data: Object,
		material: Material) -> void:
	var bottom := ValleyLayout.height_at(terrain_data, top_center.x, top_center.z) - 0.35
	var height := maxf(0.4, top_center.y - bottom)
	_add_exit_mesh(body, "BankExitPost", Vector3(0.2, height, 0.2), material, Basis.IDENTITY,
		Vector3(top_center.x, bottom + height * 0.5, top_center.z))


static func _build_bank_exit_rails(body: Node3D, materials: Dictionary, geometry: Dictionary,
		foot: Vector3, ramp_end: Vector3, gangway_start: Vector3, gangway_end: Vector3) -> void:
	var side := float(geometry["side"])
	var inset := BANK_EXIT_WIDTH * 0.5 - BANK_EXIT_RAIL_INSET
	var foot_x := float(geometry["foot_x"])
	var exit_z := float(geometry["exit_z"])
	var corner_y := float(geometry["corner_y"])
	var top_y := float(geometry["top_y"])
	var ramp_z_hint := Vector3(-1.0, 0.0, 0.0)
	var side_z_hint := Vector3(0.0, 0.0, side)
	var open_t := BANK_EXIT_FOOT_OPEN_RUN / maxf(0.01, foot.distance_to(ramp_end))
	var open_point := foot.lerp(ramp_end, open_t)
	# Ramp rails stop at the landing north edge; the inner one opens onto the gangway.
	for row: float in [-1.0, 1.0]:
		var x := foot_x + side * row * inset
		_add_exit_rail(body, materials, Vector3(x, open_point.y, open_point.z),
			Vector3(x, corner_y, ramp_end.z), ramp_z_hint)
	# Outer landing edge, then the continuous south rail from the corner to the bank top.
	var outer_x := foot_x - side * inset
	var south_z := exit_z + inset
	_add_exit_rail(body, materials, Vector3(outer_x, corner_y, ramp_end.z),
		Vector3(outer_x, corner_y, exit_z + inset), ramp_z_hint)
	_add_exit_rail(body, materials, Vector3(outer_x, corner_y, south_z),
		Vector3(gangway_start.x, corner_y, south_z), side_z_hint)
	_add_exit_rail(body, materials, Vector3(gangway_start.x, corner_y, south_z),
		Vector3(gangway_end.x, top_y, south_z), side_z_hint)
	# Inner landing lip and north gangway rail join the inner ramp rail.
	var inner_x := foot_x + side * inset
	_add_exit_rail(body, materials, Vector3(inner_x, corner_y, exit_z - inset),
		Vector3(gangway_start.x, corner_y, exit_z - inset), side_z_hint)
	_add_exit_rail(body, materials, Vector3(gangway_start.x, corner_y, exit_z - inset),
		Vector3(gangway_end.x, top_y, exit_z - inset), side_z_hint)


static func _add_exit_rail(body: Node3D, materials: Dictionary, deck_from: Vector3, deck_to: Vector3,
		z_hint: Vector3) -> void:
	var along := deck_to - deck_from
	var length := along.length()
	if length < 0.05:
		return
	var basis := _framed_basis(along, z_hint)
	var top_mid := (deck_from + deck_to) * 0.5
	for rail_height: float in BANK_EXIT_RAIL_LEVELS:
		_add_exit_mesh(body, "BankExitRail", Vector3(length + 0.12, 0.08, 0.08), materials["rust"],
			basis, top_mid + Vector3.UP * rail_height)
	_add_exit_collider(body, "BankExitRailShape",
		Vector3(length + 0.16, BANK_EXIT_COLLIDER_HEIGHT, 0.14), basis,
		top_mid + Vector3.UP * BANK_EXIT_COLLIDER_HEIGHT * 0.5)
	var divisions := maxi(1, int(ceil(length / BANK_EXIT_POST_SPACING)))
	for index in range(divisions + 1):
		var at := deck_from.lerp(deck_to, float(index) / float(divisions))
		_add_exit_mesh(body, "BankExitRailPost", Vector3(0.08, BANK_EXIT_RAIL_HEIGHT, 0.08),
			materials["rust"], Basis.IDENTITY, at + Vector3.UP * BANK_EXIT_RAIL_HEIGHT * 0.5)


static func _framed_basis(along: Vector3, z_hint: Vector3) -> Basis:
	var x := along.normalized()
	var z := z_hint - x * z_hint.dot(x)
	if z.length_squared() < 0.000001:
		z = x.cross(Vector3.UP)
	z = z.normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


static func _exit_ground_max(terrain_data: Object, x: float, z: float, half_x: float,
		half_z: float) -> float:
	var highest := -1.0e9
	for index_x in range(3):
		var sample_x := x if half_x <= 0.0 else x + lerpf(-half_x, half_x, float(index_x) * 0.5)
		for index_z in range(3):
			var sample_z := z if half_z <= 0.0 else z + lerpf(-half_z, half_z, float(index_z) * 0.5)
			highest = maxf(highest, ValleyLayout.height_at(terrain_data, sample_x, sample_z))
	return highest


static func _river_average_x(manifest: Dictionary, z_from: float, z_to: float) -> float:
	var samples := 12
	var total := 0.0
	for index in range(samples):
		var z := lerpf(z_from, z_to, float(index) / float(samples - 1))
		var x := _river_x_at(manifest, z)
		if is_nan(x):
			return NAN
		total += x
	return total / float(samples)


static func _add_exit_deck(body: Node3D, node_name: String, collision_name: String,
		deck_from: Vector3, deck_to: Vector3, z_hint: Vector3, width: float, material: Material) -> void:
	var along := deck_to - deck_from
	if along.length() < 0.01:
		return
	var basis := _framed_basis(along, z_hint)
	var center := (deck_from + deck_to) * 0.5 - basis.y * BANK_EXIT_THICKNESS * 0.5
	var size := Vector3(along.length(), BANK_EXIT_THICKNESS, width)
	_add_exit_mesh(body, node_name, size, material, basis, center)
	_add_exit_collider(body, collision_name, size, basis, center)


static func _add_exit_mesh(body: Node3D, node_name: String, size: Vector3, material: Material,
		basis: Basis, center: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.transform = Transform3D(basis, center)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(instance)


static func _add_exit_collider(body: Node3D, node_name: String, size: Vector3, basis: Basis,
		center: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.name = node_name
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.transform = Transform3D(basis, center)
	body.add_child(collision)


static func _river_x_at(manifest: Dictionary, z: float) -> float:
	var points: Array = manifest.get("river_sector", [])
	var previous := Vector3.INF
	for raw: Variant in points:
		var point := ValleyLayout.vec3(raw)
		if previous == Vector3.INF:
			previous = point
			continue
		if point.z >= previous.z and z >= previous.z and z <= point.z:
			var span := point.z - previous.z
			var t := 0.0 if absf(span) < 0.0001 else (z - previous.z) / span
			return lerpf(previous.x, point.x, t)
		previous = point
	return NAN


static func _add_mesh_box(parent: Node3D, node_name: String, at: Vector3, size: Vector3,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	return instance


static func _add_collision_box(parent: Node3D, node_name: String, at: Vector3,
		size: Vector3) -> CollisionShape3D:
	var collision := CollisionShape3D.new()
	collision.name = node_name
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = at
	parent.add_child(collision)
	return collision
