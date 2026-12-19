extends RefCounted

## Composes the Jalon A valley structures from the delivered architecture kit
## (assets/architecture/ostravon_01) and the existing VS01 Station 07:
##   - Refuge: rustic 12 x 8 m timber house with a real open doorway, windows,
##     counter, merchant spot, lamp and chimney smoke.
##   - Scierie: 8 x 8 m raised mill with loading dock (quai), hand-free ramp,
##     broken short stairs (ValleyBrokenSteps), shared 8-plank stock
##     (ValleyDepot) and Station 07 as maintenance post.
##   - Vallon: fork sign, two constructible camp footprints, and the old pipe
##     following the Scierie road.
## No demo facade is placed; every module comes from the shared kit scenes.

const ValleyLayout = preload("res://world/valley/valley_layout.gd")
const ValleyMaterials = preload("res://world/valley/valley_materials.gd")
const ValleyBrokenStepsScript = preload("res://systems/expedition/valley_broken_steps.gd")
const ValleyDepotScript = preload("res://systems/expedition/valley_depot.gd")

const KIT_SCENES := "res://assets/architecture/ostravon_01/scenes/%s.tscn"
const RUIN_SCENE := "res://assets/environment/vs01/industrial/industrial_ruin.glb"
const RUIN_MANIFEST := "res://assets/environment/vs01/industrial/industrial_ruin_manifest.json"
const BARREL_SCENE := "res://assets/environment/vs01/props/barrel.glb"
const STONE_MODEL := "res://assets/objects/lab_stone.glb"
const STYLE := "scierie"
const FLOOR_Y := 0.0
const ROOF_Y := 3.0
const WALL_STEP := 4.0
const DOOR_CHILD_OFFSET := Vector3(-0.59, 0.01, 0.16)
# Swung almost flat against the facade exterior, leaving the porch and doorway clear.
const DOOR_OPEN_ANGLE := 3.04
const GATE_LEAF_OFFSET_X := 1.59
const GATE_OPEN_ANGLE := 1.45
const RAIL_HEIGHT := 1.0
const RAIL_MID_HEIGHT := 0.52
const RAIL_POST_SIZE := 0.1
const RAIL_WIDTH := 0.09
const RAIL_COLLIDER_HEIGHT := 1.15
const PLATFORM_THICKNESS := 0.35
const PLATFORM_GUARD_POST_SPACING := 2.4
const PLINTH_SIZE := Vector3(8.7, 1.7, 8.7)
const PLINTH_DROP := 0.04
const PLATFORM_POST_SIZE := 0.24
const RAMP_THICKNESS := 0.32
const RAMP_OVERLAP := 0.12
const COUNTER_TOP_Y := 0.92
const COUNTER_BODY_SIZE := Vector3(1.75, 0.86, 0.68)
const COUNTER_TOP_SIZE := Vector3(1.95, 0.1, 0.86)
const COUNTER_COLLIDER_SIZE := Vector3(1.95, 1.0, 0.86)
const COIN_RADIUS := 0.045
const COIN_HEIGHT := 0.016
const COIN_POSITIONS: Array[Vector2] = [Vector2(0.42, -0.12), Vector2(0.56, -0.04),
	Vector2(0.48, 0.1), Vector2(0.64, 0.12), Vector2(0.36, 0.03)]
const SMOKE_AMOUNT := 26
const SMOKE_LIFETIME := 5.5
const PIPE_RADIUS := 0.19
const PIPE_OFFSET := -5.8
const PIPE_START_S := 8.0
const PIPE_END_S := 228.0
const PIPE_STEP_M := 6.0
const PIPE_LIFT := 0.62
const PIPE_SUPPORT_STEP := 12.0
const CAMP_RADIUS := 4.8
const CAMP_PATCH_HEIGHT := 0.07


static func build(lab: Node3D, manifest: Dictionary, terrain_data: Object) -> Dictionary:
	var materials := {
		"wood": ValleyMaterials.wood(),
		"dark_wood": ValleyMaterials.dark_wood(),
		"plank": ValleyMaterials.plank(),
		"concrete": ValleyMaterials.concrete(),
		"stone": ValleyMaterials.stone(),
		"steel": ValleyMaterials.steel(),
		"rust": ValleyMaterials.rust(),
		"gold": ValleyMaterials.gold(),
		"smoke": ValleyMaterials.smoke(),
		"dirt": ValleyMaterials.dirt(),
	}
	var result := {"materials": materials}
	var refuge_frame := _build_refuge(lab, manifest.get("refuge", {}), materials)
	result["refuge_frame"] = refuge_frame["frame"]
	result["merchant_transform"] = refuge_frame["merchant_transform"]
	result["refuge_door_transform"] = refuge_frame["door_transform"]
	var scierie_frame := _build_scierie(lab, manifest.get("scierie", {}), materials)
	result["scierie_frame"] = scierie_frame["frame"]
	result["steps"] = scierie_frame["steps"]
	result["depot"] = scierie_frame["depot"]
	result["platform_center"] = scierie_frame["platform_center"]
	result["scierie_frame_transform"] = scierie_frame["frame_transform"]
	_build_station07(lab, manifest.get("station07", {}), materials, terrain_data)
	_build_valley_dressing(lab, manifest, materials, terrain_data)
	return result


# --- Generic helpers ---------------------------------------------------------

static func _frame(parent: Node3D, node_name: String, center: Array, floor_top: float,
		yaw_deg: float) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	var cx := float(center[0])
	var cz := float(center[2]) if center.size() > 2 else float(center[1])
	node.position = Vector3(cx, floor_top, cz)
	node.rotation.y = deg_to_rad(yaw_deg)
	parent.add_child(node)
	return node


static func _kit(parent: Node3D, piece: String, tag: String, at: Vector3, yaw: float = 0.0) -> Node3D:
	var path := KIT_SCENES % ("%s_%s" % [STYLE, piece])
	if not ResourceLoader.exists(path):
		push_error("Missing architecture kit scene: %s" % path)
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Unreadable architecture kit scene: %s" % path)
		return null
	var node := packed.instantiate() as Node3D
	if node == null:
		push_error("Architecture kit scene is not a Node3D: %s" % path)
		return null
	node.name = "%s_%s" % [piece, tag]
	# Kit doors and gate leaves are AnimatableBody3D: physics sync would snap
	# them back to their enter-tree transform, so static placement disables it.
	if node is AnimatableBody3D:
		node.set("sync_to_physics", false)
	parent.add_child(node)
	node.position = at
	node.rotation.y = yaw
	return node


static func _mesh_box(parent: Node3D, node_name: String, at: Vector3, size: Vector3,
		material: Material, rotation_rad: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = at
	instance.rotation = rotation_rad
	parent.add_child(instance)
	return instance


static func _static_box(parent: Node3D, node_name: String, at: Vector3, size: Vector3,
		material: Material, yaw: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = at
	body.rotation.y = yaw
	parent.add_child(body)
	if material != null:
		var instance := MeshInstance3D.new()
		instance.name = "Mesh"
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = material
		instance.mesh = mesh
		body.add_child(instance)
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body


static func _add_collision(parent: Node3D, node_name: String, at: Vector3, size: Vector3,
		yaw: float = 0.0) -> CollisionShape3D:
	var collision := CollisionShape3D.new()
	collision.name = node_name
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = at
	collision.rotation.y = yaw
	parent.add_child(collision)
	return collision


static func _add_rail_segment(parent: Node3D, from: Vector3, to: Vector3, material: Material,
		collide: bool) -> void:
	var delta := to - from
	var length := Vector2(delta.x, delta.z).length()
	if length < 0.05:
		return
	var mid := (from + to) * 0.5
	var yaw := atan2(-delta.z, delta.x)
	for height: float in [RAIL_HEIGHT, RAIL_MID_HEIGHT]:
		_mesh_box(parent, "Rail", Vector3(mid.x, from.y + height, mid.z),
			Vector3(length, RAIL_WIDTH, RAIL_WIDTH), material, Vector3(0.0, yaw, 0.0))
	var posts := maxi(2, int(ceil(length / 2.4)) + 1)
	for index in range(posts):
		var t := float(index) / float(posts - 1)
		var point := from.lerp(to, t)
		_mesh_box(parent, "RailPost", Vector3(point.x, from.y + RAIL_HEIGHT * 0.5, point.z),
			Vector3(RAIL_POST_SIZE, RAIL_HEIGHT, RAIL_POST_SIZE), material)
	if collide:
		_add_collision(parent, "RailShape", Vector3(mid.x, from.y + RAIL_COLLIDER_HEIGHT * 0.5, mid.z),
			Vector3(length + 0.1, RAIL_COLLIDER_HEIGHT, 0.18), yaw)


# --- Refuge -------------------------------------------------------------------

static func _build_refuge(lab: Node3D, data: Dictionary, materials: Dictionary) -> Dictionary:
	var frame := _frame(lab, "ValleyRefuge", data.get("center", []),
		float(data.get("floor_top", 68.15)), float(data.get("yaw_deg", -90.0)))
	var mx := int(data.get("modules_x", 3))
	var mz := int(data.get("modules_z", 2))
	var half_x := float(mx) * WALL_STEP * 0.5
	var half_z := float(mz) * WALL_STEP * 0.5
	var tags := 0
	# Floor tiles (4 x 4 m each), origin at walking level.
	for ix in range(mx):
		for iz in range(mz):
			var x := -half_x + WALL_STEP * (float(ix) + 0.5)
			var z := -half_z + WALL_STEP * (float(iz) + 0.5)
			_kit(frame, "plancher", "floor_%d_%d" % [ix, iz], Vector3(x, FLOOR_Y, z))
	# Front row (+Z, facade faces the yard).
	var front_xs: Array[float] = []
	for ix in range(mx):
		front_xs.append(-half_x + WALL_STEP * (float(ix) + 0.5))
	for ix in range(mx):
		var x := front_xs[ix]
		tags += 1
		var is_door := ix == mx / 2
		if is_door:
			var entry := _kit(frame, "entree", "front_%d" % ix, Vector3(x, FLOOR_Y, half_z))
			_kit_child(entry, "porte", "front_%d_door" % ix, DOOR_CHILD_OFFSET, -DOOR_OPEN_ANGLE)
			# Door panel lies open against the facade, so the porch stays clear.
			_kit(frame, "auvent", "front_%d_auvent" % ix, Vector3(x, 2.53, half_z + 0.06))
		elif ix % 2 == 0:
			var bay := _kit(frame, "baie", "front_%d" % ix, Vector3(x, FLOOR_Y, half_z))
			_kit_child(bay, "fenetre_vitree", "front_%d_window" % ix, Vector3(0.0, 0.9, 0.0))
		else:
			var bay2 := _kit(frame, "baie", "front_%d" % ix, Vector3(x, FLOOR_Y, half_z))
			_kit_child(bay2, "chassis", "front_%d_window" % ix, Vector3(0.0, 0.9, 0.0))
	# Back row (-Z), rotated PI.
	for ix in range(mx):
		var x := front_xs[ix]
		_kit(frame, "mur", "back_%d" % ix, Vector3(x, FLOOR_Y, -half_z), PI)
	# Side rows (rotated +/- PI/2).
	for iz in range(mz):
		var z := -half_z + WALL_STEP * (float(iz) + 0.5)
		if iz == mz - 1:
			var bay := _kit(frame, "baie", "left_%d" % iz, Vector3(-half_x, FLOOR_Y, z), -PI * 0.5)
			_kit_child(bay, "fenetre_vitree", "left_%d_window" % iz, Vector3(0.0, 0.9, 0.0))
		else:
			_kit(frame, "mur", "left_%d" % iz, Vector3(-half_x, FLOOR_Y, z), -PI * 0.5)
		_kit(frame, "mur", "right_%d" % iz, Vector3(half_x, FLOOR_Y, z), PI * 0.5)
	# Corner and side posts.
	for x: float in [-half_x, -half_x * 0.5, half_x * 0.5, half_x]:
		if absf(x) < half_x - 0.1:
			continue
		for z: float in [-half_z, half_z]:
			_kit(frame, "poteau", "post", Vector3(x, FLOOR_Y, z))
	for z: float in [-2.0, 0.0, 2.0]:
		_kit(frame, "poteau", "post_side", Vector3(-half_x, FLOOR_Y, z))
		_kit(frame, "poteau", "post_side", Vector3(half_x, FLOOR_Y, z))
	# Gable roof: one 4 m bay per module along X, ridge parallel to Z.
	for ix in range(mx):
		var x := front_xs[ix]
		for iz in range(mz):
			var z := -half_z + WALL_STEP * (float(iz) + 0.5)
			_kit(frame, "toiture", "roof_%d_%d" % [ix, iz], Vector3(x, ROOF_Y, z))
		_kit(frame, "pignon", "gable_front_%d" % ix, Vector3(x, ROOF_Y, half_z))
		_kit(frame, "pignon", "gable_back_%d" % ix, Vector3(x, ROOF_Y, -half_z), PI)
	# Entry slab flush with the floor: 0.14 m above the yard, reached by walking.
	var porch_top := FLOOR_Y - 0.01
	var porch_height := 0.5
	_static_box(frame, "RefugePorch", Vector3(0.0, porch_top - porch_height * 0.5, half_z + 1.05),
		Vector3(3.4, porch_height, 2.0), materials["wood"])
	# Counter with visible trade goods.
	var counter_local: Array = data.get("counter_local", [2.3, -0.8])
	var counter := Vector3(float(counter_local[0]), 0.0, float(counter_local[1]))
	_static_box(frame, "RefugeCounter", counter + Vector3(0.0, COUNTER_COLLIDER_SIZE.y * 0.5, 0.0),
		COUNTER_COLLIDER_SIZE, materials["dark_wood"])
	_mesh_box(frame, "CounterTop", counter + Vector3(0.0, COUNTER_TOP_Y, 0.0),
		COUNTER_TOP_SIZE, materials["plank"])
	_build_counter_goods(frame, counter, materials)
	# Warm interior lamp and hanging lantern mesh.
	var light := OmniLight3D.new()
	light.name = "RefugeLamp"
	light.position = Vector3(0.0, 2.45, 0.4)
	light.light_color = Color(1.0, 0.72, 0.42)
	light.light_energy = 1.25
	light.omni_range = 8.5
	frame.add_child(light)
	var lantern_material := StandardMaterial3D.new()
	lantern_material.albedo_color = Color("ffd9a0")
	lantern_material.emission_enabled = true
	lantern_material.emission = Color("ffb45a")
	lantern_material.emission_energy_multiplier = 2.2
	_mesh_box(frame, "RefugeLantern", Vector3(0.0, 2.55, 0.4), Vector3(0.18, 0.24, 0.18), lantern_material)
	# Chimney and thin smoke rising above the timber roof.
	var chimney_at := Vector3(half_x - 1.4, 4.25, -half_z + 2.8)
	_mesh_box(frame, "RefugeChimney", chimney_at, Vector3(0.72, 2.5, 0.72), materials["stone"])
	_mesh_box(frame, "RefugeChimneyCap", chimney_at + Vector3(0.0, 1.3, 0.0),
		Vector3(0.9, 0.16, 0.9), materials["concrete"])
	_add_smoke(frame, chimney_at + Vector3(0.0, 1.55, 0.0), materials["smoke"])
	# Front plaque above the door.
	_mesh_box(frame, "RefugePlaque", Vector3(0.0, 3.22, half_z + 0.24), Vector3(2.1, 0.52, 0.08),
		materials["dark_wood"])
	var plaque := Label3D.new()
	plaque.name = "RefugePlaqueLabel"
	plaque.text = "REFUGE"
	plaque.font_size = 72
	plaque.pixel_size = 0.0031
	plaque.outline_size = 8
	plaque.modulate = Color("ffe9c4")
	plaque.position = Vector3(0.0, 3.23, half_z + 0.3)
	frame.add_child(plaque)
	# Merchant marker in the frame's local space, facing the doorway.
	var merchant_local: Array = data.get("merchant_local", [2.6, -2.2])
	var merchant_point := Vector3(float(merchant_local[0]), FLOOR_Y, float(merchant_local[1]))
	var door_local: Array = data.get("door_local", [0.0, half_z])
	var to_door := Vector2(float(door_local[0]) - merchant_point.x, float(door_local[1]) - merchant_point.z)
	var merchant_yaw := atan2(to_door.x, to_door.y)
	var local_merchant := Transform3D(Basis(Vector3.UP, merchant_yaw), merchant_point)
	var door_world := Transform3D(Basis(Vector3.UP, float(data.get("yaw_deg", -90.0)) * 0.0),
		Vector3(float(door_local[0]), FLOOR_Y, float(door_local[1])))
	return {
		"frame": frame,
		"merchant_transform": frame.transform * local_merchant,
		"door_transform": frame.transform * door_world,
	}


static func _kit_child(parent: Node3D, piece: String, tag: String, at: Vector3,
		yaw: float = 0.0) -> Node3D:
	if parent == null:
		return null
	return _kit(parent, piece, tag, at, yaw)


static func _build_counter_goods(frame: Node3D, counter: Vector3, materials: Dictionary) -> void:
	var top_y := COUNTER_TOP_Y + COUNTER_TOP_SIZE.y * 0.5
	_mesh_box(frame, "GoodsPlankA", counter + Vector3(-0.52, top_y + 0.035, 0.06),
		Vector3(0.56, 0.055, 0.17), materials["plank"], Vector3(0.0, 0.18, 0.0))
	_mesh_box(frame, "GoodsPlankB", counter + Vector3(-0.45, top_y + 0.09, -0.08),
		Vector3(0.52, 0.055, 0.17), materials["plank"], Vector3(0.0, -0.22, 0.0))
	if ResourceLoader.exists(STONE_MODEL):
		var stone_scene := load(STONE_MODEL) as PackedScene
		if stone_scene != null:
			var stone := stone_scene.instantiate() as Node3D
			if stone != null:
				stone.name = "GoodsStone"
				frame.add_child(stone)
				stone.position = counter + Vector3(0.02, top_y + 0.11, 0.02)
				stone.scale = Vector3.ONE * 0.55
	else:
		var rock_mesh := SphereMesh.new()
		rock_mesh.radius = 0.12
		rock_mesh.height = 0.2
		rock_mesh.material = materials["stone"]
		var rock := MeshInstance3D.new()
		rock.mesh = rock_mesh
		rock.position = counter + Vector3(0.02, top_y + 0.11, 0.02)
		frame.add_child(rock)
	for index in range(COIN_POSITIONS.size()):
		var offset: Vector2 = COIN_POSITIONS[index]
		var coin_mesh := CylinderMesh.new()
		coin_mesh.top_radius = COIN_RADIUS
		coin_mesh.bottom_radius = COIN_RADIUS
		coin_mesh.height = COIN_HEIGHT
		coin_mesh.material = materials["gold"]
		var coin := MeshInstance3D.new()
		coin.name = "GoodsCoin%d" % index
		coin.mesh = coin_mesh
		coin.position = counter + Vector3(offset.x, top_y + 0.012 + float(index % 2) * 0.012, offset.y)
		frame.add_child(coin)


static func _add_smoke(parent: Node3D, at: Vector3, material: Material) -> void:
	var particles := CPUParticles3D.new()
	particles.name = "ChimneySmoke"
	particles.position = at
	particles.amount = SMOKE_AMOUNT
	particles.lifetime = SMOKE_LIFETIME
	particles.emitting = true
	particles.local_coords = false
	particles.direction = Vector3(0.12, 1.0, -0.06)
	particles.spread = 10.0
	particles.gravity = Vector3(0.16, 0.06, 0.0)
	particles.initial_velocity_min = 0.55
	particles.initial_velocity_max = 1.05
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.15
	particles.color = Color(0.8, 0.82, 0.84, 0.36)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = material
	particles.mesh = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)


# --- Scierie ------------------------------------------------------------------

static func _build_scierie(lab: Node3D, data: Dictionary, materials: Dictionary) -> Dictionary:
	var floor_top := float(data.get("floor_top", 66.2))
	var frame := _frame(lab, "ValleyScierie", data.get("center", []), floor_top,
		float(data.get("yaw_deg", 90.0)))
	var mx := int(data.get("modules_x", 2))
	var mz := int(data.get("modules_z", 2))
	var half_x := float(mx) * WALL_STEP * 0.5
	var half_z := float(mz) * WALL_STEP * 0.5
	var center_xs: Array[float] = []
	for ix in range(mx):
		center_xs.append(-half_x + WALL_STEP * (float(ix) + 0.5))
	# Stone plinth under the raised mill floor.
	_static_box(frame, "ScieriePlinth", Vector3(0.0, -PLINTH_SIZE.y * 0.5 - PLINTH_DROP + 0.02, 0.0),
		PLINTH_SIZE, materials["stone"])
	# Floor tiles.
	for ix in range(mx):
		for iz in range(mz):
			var x := center_xs[ix]
			var z := -half_z + WALL_STEP * (float(iz) + 0.5)
			_kit(frame, "plancher", "floor_%d_%d" % [ix, iz], Vector3(x, FLOOR_Y, z))
	# Front wall (+Z): open portal on the left bay, window on the right bay.
	var portal := _kit(frame, "portail", "front_gate", Vector3(center_xs[0], FLOOR_Y, half_z))
	if portal != null:
		_kit_child(portal, "battant", "gate_left", Vector3(-GATE_LEAF_OFFSET_X, 0.01, 0.02),
			GATE_OPEN_ANGLE)
		_kit_child(portal, "battant", "gate_right", Vector3(GATE_LEAF_OFFSET_X, 0.01, 0.02),
			PI - GATE_OPEN_ANGLE)
	var bay := _kit(frame, "baie", "front_window", Vector3(center_xs[1], FLOOR_Y, half_z))
	_kit_child(bay, "chassis", "front_window_frame", Vector3(0.0, 0.9, 0.0))
	# Back wall (-Z).
	for ix in range(mx):
		_kit(frame, "mur", "back_%d" % ix, Vector3(center_xs[ix], FLOOR_Y, -half_z), PI)
	# Side walls.
	for iz in range(mz):
		var z := -half_z + WALL_STEP * (float(iz) + 0.5)
		_kit(frame, "mur", "left_%d" % iz, Vector3(-half_x, FLOOR_Y, z), -PI * 0.5)
		if iz == mz - 1:
			var side_bay := _kit(frame, "baie", "right_window", Vector3(half_x, FLOOR_Y, z), PI * 0.5)
			_kit_child(side_bay, "fenetre_vitree", "right_window_frame", Vector3(0.0, 0.9, 0.0))
		else:
			_kit(frame, "mur", "right_%d" % iz, Vector3(half_x, FLOOR_Y, z), PI * 0.5)
	# Posts.
	for x: float in [-half_x, 0.0, half_x]:
		_kit(frame, "poteau", "post_front", Vector3(x, FLOOR_Y, half_z))
		_kit(frame, "poteau", "post_back", Vector3(x, FLOOR_Y, -half_z))
	for z: float in [-2.0, 2.0]:
		_kit(frame, "poteau", "post_left", Vector3(-half_x, FLOOR_Y, z))
		_kit(frame, "poteau", "post_right", Vector3(half_x, FLOOR_Y, z))
	# Gable roof, ridge parallel to Z.
	for ix in range(mx):
		for iz in range(mz):
			var z := -half_z + WALL_STEP * (float(iz) + 0.5)
			_kit(frame, "toiture", "roof_%d_%d" % [ix, iz], Vector3(center_xs[ix], ROOF_Y, z))
		_kit(frame, "pignon", "gable_front_%d" % ix, Vector3(center_xs[ix], ROOF_Y, half_z))
		_kit(frame, "pignon", "gable_back_%d" % ix, Vector3(center_xs[ix], ROOF_Y, -half_z), PI)
	# Loading platform (quai) flush with the mill floor.
	var platform_data: Dictionary = data.get("platform", {})
	var platform_local: Array = platform_data.get("local_center", [0.0, 5.7])
	var platform_size_raw: Array = platform_data.get("size", [10.0, 0.35, 3.4])
	var platform_size := Vector3(float(platform_size_raw[0]), float(platform_size_raw[1]), float(platform_size_raw[2]))
	var platform_z := float(platform_local[1])
	var platform_center_local := Vector3(float(platform_local[0]), 0.0, platform_z)
	var platform_top_offset := float(platform_data.get("top_y", floor_top)) - floor_top
	var platform_body := _static_box(frame, "ScieriePlatform",
		platform_center_local + Vector3(0.0, platform_top_offset - PLATFORM_THICKNESS * 0.5, 0.0),
		Vector3(platform_size.x, PLATFORM_THICKNESS, platform_size.z), materials["wood"])
	# Visual deck planks (thin strips) on top of the platform.
	var strip_count := 10
	var strip_width := (platform_size.x - 0.1) / float(strip_count)
	for strip in range(strip_count):
		var strip_x := -platform_size.x * 0.5 + 0.05 + (float(strip) + 0.5) * strip_width
		_mesh_box(frame, "PlatformStrip%02d" % strip,
			platform_center_local + Vector3(strip_x, platform_top_offset + 0.015, 0.0),
			Vector3(strip_width - 0.03, 0.05, platform_size.z - 0.04), materials["plank"])
	# Support posts under the dock, reaching the terrain.
	for px: float in [-4.5, -1.5, 1.5, 4.5]:
		for pz: float in [platform_z - platform_size.z * 0.5 + 0.25, platform_z + platform_size.z * 0.5 - 0.25]:
			var world_x := _frame_local_to_world_x(frame, px, pz)
			var world_z := _frame_local_to_world_z(frame, px, pz)
			var ground := _world_ground(frame, world_x, world_z)
			var top_local := platform_top_offset - PLATFORM_THICKNESS
			var bottom_local := minf(ground - frame.position.y - 0.4, top_local - 0.5)
			var height := maxf(0.5, top_local - bottom_local)
			_mesh_box(frame, "PlatformPost", Vector3(px, top_local - height * 0.5, pz),
				Vector3(PLATFORM_POST_SIZE, height, PLATFORM_POST_SIZE), materials["dark_wood"])
	# Guard rails around the platform, leaving the stair and ramp openings free.
	var front_edge := platform_z + platform_size.z * 0.5
	var left_edge := -platform_size.x * 0.5
	var right_edge := platform_size.x * 0.5
	var stairs_data: Dictionary = data.get("stairs", {})
	var stairs_center_x := float(stairs_data.get("local_center_x", -3.25))
	var stairs_width := float(stairs_data.get("width", 1.7))
	var stair_left := stairs_center_x - stairs_width * 0.5 - 0.08
	var stair_right := stairs_center_x + stairs_width * 0.5 + 0.08
	var rail_y := platform_top_offset
	_add_rail_segment(frame, Vector3(left_edge + 0.08, rail_y, front_edge - 0.08),
		Vector3(stair_left, rail_y, front_edge - 0.08), materials["rust"], true)
	_add_rail_segment(frame, Vector3(stair_right, rail_y, front_edge - 0.08),
		Vector3(right_edge - 0.08, rail_y, front_edge - 0.08), materials["rust"], true)
	_add_rail_segment(frame, Vector3(right_edge - 0.08, rail_y, platform_z - platform_size.z * 0.5 + 0.1),
		Vector3(right_edge - 0.08, rail_y, front_edge - 0.08), materials["rust"], true)
	var ramp_data: Dictionary = data.get("ramp", {})
	var ramp_local_end: Array = ramp_data.get("local_end", [-5.0, platform_z])
	var ramp_z := float(ramp_local_end[1])
	var ramp_width := float(ramp_data.get("width", 2.4))
	var ramp_open_lo := ramp_z - ramp_width * 0.5
	var ramp_open_hi := ramp_z + ramp_width * 0.5
	_add_rail_segment(frame, Vector3(left_edge + 0.08, rail_y, platform_z - platform_size.z * 0.5 + 0.1),
		Vector3(left_edge + 0.08, rail_y, ramp_open_lo), materials["rust"], true)
	_add_rail_segment(frame, Vector3(left_edge + 0.08, rail_y, ramp_open_hi),
		Vector3(left_edge + 0.08, rail_y, front_edge - 0.08), materials["rust"], true)
	# Close the two dock wings behind the mill facade (outside the building width).
	_add_rail_segment(frame, Vector3(left_edge + 0.08, rail_y, platform_z - platform_size.z * 0.5 + 0.1),
		Vector3(-half_x - 0.1, rail_y, platform_z - platform_size.z * 0.5 + 0.1), materials["rust"], true)
	_add_rail_segment(frame, Vector3(half_x + 0.1, rail_y, platform_z - platform_size.z * 0.5 + 0.1),
		Vector3(right_edge - 0.08, rail_y, platform_z - platform_size.z * 0.5 + 0.1), materials["rust"], true)
	_build_ramp(frame, ramp_data, rail_y, materials)
	# Broken steps node lives in the Scierie frame so local +Z is the yard side.
	var steps := ValleyBrokenStepsScript.new()
	steps.name = "ValleyBrokenSteps"
	frame.add_child(steps)
	# Shared plank stock node at its world pile position.
	var depot := ValleyDepotScript.new()
	depot.name = "ValleyDepot"
	lab.add_child(depot)
	var depot_data: Dictionary = data.get("depot", {})
	var depot_world_raw: Array = depot_data.get("world_position", [-560.1, 310.2])
	depot.position = Vector3(float(depot_world_raw[0]),
		float(depot_data.get("top_y", floor_top)), float(depot_world_raw[1]))
	depot.rotation.y = deg_to_rad(float(data.get("yaw_deg", 0.0)))
	# Interior saw bench silhouette (visual, reuses planks and kit wood).
	_mesh_box(frame, "SawBench", Vector3(1.4, 0.45, -1.6), Vector3(2.2, 0.9, 0.8), materials["dark_wood"])
	_mesh_box(frame, "SawBenchPlank", Vector3(1.4, 0.96, -1.6), Vector3(2.5, 0.08, 0.5), materials["plank"])
	return {
		"frame": frame,
		"steps": steps,
		"depot": depot,
		"platform_center": frame.transform * (platform_center_local + Vector3(0.0, platform_top_offset, 0.0)),
		"frame_transform": frame.transform,
	}


static func _build_ramp(frame: Node3D, ramp_data: Dictionary, rail_y: float,
		materials: Dictionary) -> void:
	var local_start: Array = ramp_data.get("local_start", [-14.0, 5.7])
	var local_end: Array = ramp_data.get("local_end", [-5.0, 5.7])
	var width := float(ramp_data.get("width", 2.4))
	var top_y := rail_y
	var start_x := float(local_start[0])
	var end_x := float(local_end[0])
	var center_z := float(local_start[1]) if local_start.size() > 1 else float(local_end[1])
	var ground_y := float(ramp_data.get("ground_y", 65.0)) - frame.position.y
	var run := end_x - start_x
	var rise := top_y - ground_y
	var angle := atan2(rise, run)
	var length := sqrt(run * run + rise * rise) + RAMP_OVERLAP
	var normal := Vector3(-sin(angle), cos(angle), 0.0)
	var midpoint := Vector3((start_x + end_x) * 0.5, (ground_y + top_y) * 0.5, center_z)
	var center := midpoint - normal * RAMP_THICKNESS * 0.5
	var ramp_body := StaticBody3D.new()
	ramp_body.name = "ScierieRamp"
	ramp_body.position = center
	ramp_body.rotation.z = angle
	frame.add_child(ramp_body)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(length, RAMP_THICKNESS, width)
	mesh.material = materials["wood"]
	mesh_instance.mesh = mesh
	ramp_body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, RAMP_THICKNESS, width)
	collision.shape = shape
	ramp_body.add_child(collision)
	# Visual side curbs along the ramp (no collision so bare-hand access stays wide).
	for side: float in [-1.0, 1.0]:
		var curb := MeshInstance3D.new()
		curb.name = "RampCurb"
		var curb_mesh := BoxMesh.new()
		curb_mesh.size = Vector3(length, 0.22, 0.1)
		curb_mesh.material = materials["dark_wood"]
		curb.mesh = curb_mesh
		curb.position = center + Vector3(0.0, 0.12, side * (width * 0.5 - 0.05))
		curb.rotation.z = angle
		frame.add_child(curb)


static func _frame_local_to_world_x(frame: Node3D, local_x: float, local_z: float) -> float:
	var b := Basis(Vector3.UP, frame.rotation.y)
	return frame.position.x + b.x.x * local_x + b.x.z * local_z


static func _frame_local_to_world_z(frame: Node3D, local_x: float, local_z: float) -> float:
	var b := Basis(Vector3.UP, frame.rotation.y)
	return frame.position.z + b.z.x * local_x + b.z.z * local_z


static func _world_ground(_frame_node: Node3D, _x: float, _z: float) -> float:
	# Support posts reach below the platform; a generous fixed extension hides
	# them in the terrain around the flat mill yard.
	return 64.6


# --- Station 07 maintenance post ---------------------------------------------

static func _build_station07(lab: Node3D, data: Dictionary, materials: Dictionary,
		terrain_data: Object) -> Node3D:
	var root := Node3D.new()
	root.name = "Station07Maintenance"
	lab.add_child(root)
	var center := ValleyLayout.vec3(data.get("center", [-540.0, 65.55, 278.0]))
	var yaw := deg_to_rad(float(data.get("yaw_deg", 0.0)))
	if ResourceLoader.exists(RUIN_SCENE):
		var packed := load(RUIN_SCENE) as PackedScene
		var ruin := packed.instantiate() as Node3D if packed != null else null
		if ruin != null:
			ruin.name = "PumpingStation07"
			ruin.position = center
			ruin.rotation.y = yaw
			root.add_child(ruin)
	else:
		push_error("Station 07 scene missing: %s" % RUIN_SCENE)
	var collision_body := StaticBody3D.new()
	collision_body.name = "StationCollision"
	root.add_child(collision_body)
	if FileAccess.file_exists(RUIN_MANIFEST):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RUIN_MANIFEST))
		if parsed is Dictionary:
			for item: Dictionary in (parsed as Dictionary).get("collision_boxes", []):
				var size: Array = item["size"]
				var box_center: Array = item["center"]
				var local_b := Vector3(float(box_center[0]), float(box_center[1]), float(box_center[2]))
				var local_godot := Vector3(local_b.x, local_b.z, -local_b.y)
				var world_center := center + Basis(Vector3.UP, yaw) * local_godot
				_add_collision(collision_body, "StationBox", world_center,
					Vector3(float(size[0]), float(size[2]), float(size[1])), yaw)
	# Two broad concrete steps bridge the yard to the slab front (+Z side).
	var front_z := center.z + 4.0
	var step_x := center.x + 1.0
	var lower_ground := ValleyLayout.height_at(terrain_data, step_x, front_z + 0.95)
	var lower_top := center.y - 0.18
	var lower_height := maxf(0.18, lower_top - (lower_ground - 0.15))
	var upper_top := center.y - 0.02
	var upper_height := maxf(0.16, upper_top - (lower_top - 0.18))
	var steps_body := StaticBody3D.new()
	steps_body.name = "StationApproachSteps"
	root.add_child(steps_body)
	_add_collision(steps_body, "LowerStep", Vector3(step_x, lower_top - lower_height * 0.5, front_z + 0.95),
		Vector3(2.6, lower_height, 0.75))
	_mesh_box(root, "LowerStepMesh", Vector3(step_x, lower_top - lower_height * 0.5, front_z + 0.95),
		Vector3(2.6, lower_height, 0.75), materials["concrete"])
	_add_collision(steps_body, "UpperStep", Vector3(step_x, upper_top - upper_height * 0.5, front_z + 0.34),
		Vector3(2.6, upper_height, 0.55))
	_mesh_box(root, "UpperStepMesh", Vector3(step_x, upper_top - upper_height * 0.5, front_z + 0.34),
		Vector3(2.6, upper_height, 0.55), materials["concrete"])
	# Barrels reuse the VS01 prop scene.
	if ResourceLoader.exists(BARREL_SCENE):
		var barrel_scene := load(BARREL_SCENE) as PackedScene
		if barrel_scene != null:
			for index in range(2):
				var barrel := barrel_scene.instantiate() as Node3D
				if barrel == null:
					continue
				barrel.name = "StationBarrel%d" % index
				barrel.position = center + Basis(Vector3.UP, yaw) * Vector3(3.4 + float(index) * 0.85, 0.0, 3.5 + float(index) * 0.35)
				barrel.rotation.y = 0.4 + float(index) * 0.9
				root.add_child(barrel)
	# Maintenance post plaque on the facade.
	var plaque := Label3D.new()
	plaque.name = "MaintenancePlaque"
	plaque.text = str(data.get("label", "STATION 07 · POSTE DE MAINTENANCE"))
	plaque.font_size = 52
	plaque.pixel_size = 0.0032
	plaque.outline_size = 8
	plaque.modulate = Color("ffdca8")
	plaque.position = center + Vector3(0.0, 2.7, 4.18)
	root.add_child(plaque)
	return root


# --- Vallon dressing ----------------------------------------------------------

static func _build_valley_dressing(lab: Node3D, manifest: Dictionary, materials: Dictionary,
		terrain_data: Object) -> void:
	var root := Node3D.new()
	root.name = "ValleyDressing"
	lab.add_child(root)
	# Two clear, off-axis camp footprints around the Vallon spawn.
	for raw: Variant in manifest.get("camps", []):
		if not raw is Dictionary:
			continue
		var camp: Dictionary = raw
		var center := ValleyLayout.vec3(camp.get("center", []))
		var patch_mesh := CylinderMesh.new()
		patch_mesh.top_radius = CAMP_RADIUS
		patch_mesh.bottom_radius = CAMP_RADIUS + 0.25
		patch_mesh.height = CAMP_PATCH_HEIGHT
		patch_mesh.radial_segments = 28
		patch_mesh.material = materials["dirt"]
		var patch := MeshInstance3D.new()
		patch.name = str(camp.get("id", "camp"))
		patch.mesh = patch_mesh
		patch.position = Vector3(center.x, center.y + 0.02, center.z)
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(patch)
		# Four discreet corner stakes mark the clear footprint without walls.
		for index in range(4):
			var angle := PI * 0.25 + PI * 0.5 * float(index)
			var stake_at := Vector3(center.x + cos(angle) * (CAMP_RADIUS - 0.35), center.y,
				center.z + sin(angle) * (CAMP_RADIUS - 0.35))
			_mesh_box(root, "CampStake", stake_at + Vector3(0.0, 0.3, 0.0),
				Vector3(0.09, 0.6, 0.09), materials["dark_wood"])
	# Fork sign facing the Vallon spawn (south, +Z).
	var spawn := ValleyLayout.vec3(manifest.get("spawn", {}).get("position", [-182.0, 51.0, 546.0]))
	var fork := ValleyLayout.vec3(manifest.get("sites", {}).get("Vallon", [-182.0, 51.0, 528.0]))
	var sign_x := fork.x + 2.6
	var sign_z := fork.z + 1.2
	var sign_ground := ValleyLayout.height_at(terrain_data, sign_x, sign_z)
	_mesh_box(root, "ForkSignPost", Vector3(sign_x, sign_ground + 1.25, sign_z),
		Vector3(0.12, 2.5, 0.12), materials["dark_wood"])
	_mesh_box(root, "ForkSignBoard", Vector3(sign_x, sign_ground + 2.15, sign_z + 0.05),
		Vector3(2.9, 0.72, 0.08), materials["wood"])
	var fork_label := Label3D.new()
	fork_label.name = "ForkSignLabel"
	fork_label.text = "← SCIERIE        REFUGE →"
	fork_label.font_size = 58
	fork_label.pixel_size = 0.0032
	fork_label.outline_size = 8
	fork_label.modulate = Color("ffedc8")
	fork_label.position = Vector3(sign_x, sign_ground + 2.16, sign_z + 0.12)
	root.add_child(fork_label)
	# Old process pipe following the Scierie road on its south-west flank.
	var roads: Dictionary = manifest.get("roads", {})
	var route: Array = roads.get("vallon_scierie", [])
	if route.size() >= 2:
		_build_pipe(root, route, materials, terrain_data)
	# Put the two clear camp centers and sign in metadata for tests/diagnostics.
	root.set_meta("fork_sign_position", Vector3(sign_x, sign_ground, sign_z))
	root.set_meta("spawn", spawn)


static func _build_pipe(root: Node3D, route: Array, materials: Dictionary,
		terrain_data: Object) -> void:
	var points: Array[Vector3] = []
	for raw: Variant in route:
		points.append(ValleyLayout.vec3(raw))
	var previous := Vector3.ZERO
	var has_previous := false
	var step_index := 0
	var s := PIPE_START_S
	while s <= PIPE_END_S:
		var sample := _sample_route(points, s, PIPE_OFFSET)
		var ground := ValleyLayout.height_at(terrain_data, sample.x, sample.z)
		var point := Vector3(sample.x, ground + PIPE_LIFT, sample.z)
		if has_previous:
			var delta := point - previous
			var length := delta.length()
			if length > 0.05:
				var pipe_mesh := CylinderMesh.new()
				pipe_mesh.top_radius = PIPE_RADIUS
				pipe_mesh.bottom_radius = PIPE_RADIUS
				pipe_mesh.height = length + 0.06
				pipe_mesh.radial_segments = 12
				pipe_mesh.material = materials["rust"]
				var pipe := MeshInstance3D.new()
				pipe.name = "OldPipe%02d" % step_index
				pipe.mesh = pipe_mesh
				pipe.position = (point + previous) * 0.5
				var axis := delta.normalized()
				var up := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
				pipe.basis = Basis(Quaternion(up, axis))
				root.add_child(pipe)
				step_index += 1
				if step_index % 2 == 1:
					var support_ground := ValleyLayout.height_at(terrain_data, point.x, point.z)
					var top := point.y - PIPE_RADIUS * 0.6
					var bottom := support_ground - 0.35
					_mesh_box(root, "PipeSupport", Vector3(point.x, (top + bottom) * 0.5, point.z),
						Vector3(0.22, maxf(0.3, top - bottom), 0.22), materials["steel"])
				if step_index % 7 == 0:
					# Flange ring every seven segments.
					var flange_mesh := CylinderMesh.new()
					flange_mesh.top_radius = PIPE_RADIUS + 0.09
					flange_mesh.bottom_radius = PIPE_RADIUS + 0.09
					flange_mesh.height = 0.16
					flange_mesh.material = materials["steel"]
					var flange := MeshInstance3D.new()
					flange.name = "PipeFlange"
					flange.mesh = flange_mesh
					flange.position = point
					flange.basis = Basis(Quaternion(up, axis))
					root.add_child(flange)
		previous = point
		has_previous = true
		s += PIPE_STEP_M


static func _sample_route(points: Array[Vector3], distance: float, lateral: float) -> Vector3:
	var remaining := distance
	for index in range(points.size() - 1):
		var a := points[index]
		var b := points[index + 1]
		var dx := b.x - a.x
		var dz := b.z - a.z
		var length := sqrt(dx * dx + dz * dz)
		if length <= 0.0001:
			continue
		if remaining <= length or index == points.size() - 2:
			var t := clampf(remaining / length, 0.0, 1.0)
			var x := lerpf(a.x, b.x, t)
			var z := lerpf(a.z, b.z, t)
			var dir_x := dx / length
			var dir_z := dz / length
			return Vector3(x - dir_z * lateral, 0.0, z + dir_x * lateral)
		remaining -= length
	return points[points.size() - 1]
