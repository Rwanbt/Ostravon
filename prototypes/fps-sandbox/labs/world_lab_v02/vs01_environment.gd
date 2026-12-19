extends RefCounted

## Vertical Slice 01 environment dressing for the default V0.5.1 opening.
##
## Replaces the prototype look with real Poly Haven CC0 nature (ferns, grasses,
## mossy rocks, deadwood, fir and young broadleaf trees), a misty forest HDRI
## sky, and the original abandoned pumping station "Station 07" assembled from
## the Blender modular kit. Harvestable trees stay owned by PhysicalTimber under
## Resources; every tree created here belongs to the separate decorative visual
## layer (Vs01Forest + Vegetation) and carries `decorative_visual` metadata with
## no harvest contract, keeping the future conversion seam explicit.
##
## Gameplay responsibilities untouched: no resource, recipe, stock id,
## collision layer or input map is modified. Only new static box colliders are
## added for visible trunks, boulders, dead trunks and the station slab.

const Opening = preload("res://labs/world_lab_v02/first_playable_region.gd")
const Edge = preload("res://labs/world_lab_v02/forest_edge.gd")

const PACK_PATHS := {
	"conifers": "res://assets/environment/vs01/trees/conifers.glb",
	"young": "res://assets/environment/vs01/trees/birch_young.glb",
	"ferns": "res://assets/environment/vs01/foliage/ferns.glb",
	"undergrowth": "res://assets/environment/vs01/foliage/undergrowth.glb",
	"rocks": "res://assets/environment/vs01/rocks/rocks.glb",
	"deadwood": "res://assets/environment/vs01/deadwood/deadwood.glb",
	"barrel": "res://assets/environment/vs01/props/barrel.glb",
}
const RUIN_SCENE := "res://assets/environment/vs01/industrial/industrial_ruin.glb"
const RUIN_MANIFEST := "res://assets/environment/vs01/industrial/industrial_ruin_manifest.json"
const SKY_HDR := "res://assets/environment/vs01/sky/misty_pines_2k.hdr"
const MANIFEST_PATH := "res://labs/world_lab_v02/placement_manifest_v02.json"
const DECORATIVE_ROLE := "decorative_visual"

# Spawn-relative landmarks. Spawn is at world (0, 12); Station 07 is the muddy
# clearing prepared by terrain3d_builder.gd at world (-12.0, 35.5), clear of all
# harvestable edge pines and aligned in a forest opening left of the trail.
const TRAIL_POINTS: Array[Vector2] = [
	Vector2(0, 0), Vector2(16, 16), Vector2(38, 32), Vector2(50, 36)]
const APPROACH_POINTS: Array[Vector2] = [
	Vector2(7.0, 7.0), Vector2(1.5, 12.5), Vector2(-4.0, 16.5), Vector2(-10.0, 19.3)]
const RUIN_CENTER := Vector2(-12.0, 23.5)
const RUIN_SLAB_LIFT := 0.55
const RUIN_ROTATION_Y := PI
const RUIN_SLAB_MIN := Vector2(-18.1, 19.5)
const RUIN_SLAB_MAX := Vector2(-4.5, 27.5)
const CLEARING_CENTER := Vector2(38.0, 32.0)
const CLEARING_RADIUS := 13.0
const REFUGE_CENTER := Vector2(50.0, 36.0)
const RUIN_SIGHT_END := Vector2(-12.0, 19.5)
const SIGHT_WEDGE_HALF_WIDTH := 6.4
const FOREST_BOUNDS := Rect2(-30.0, -30.0, 60.0, 62.0)

# `Undergrowth` source variants were exported with different physical heights.
const FIR_HEIGHT := {"fir_a_lod0": 18.7, "fir_a_lod1": 18.5, "fir_b_lod0": 13.9, "fir_b_lod1": 13.7,
	"fir_c_lod0": 14.4, "fir_c_lod1": 12.4}
const FIR_TRUNK := {"a": 0.62, "b": 0.54, "c": 0.54}

var _origin := Vector3.ZERO
var _data: Object
var _meshes: Dictionary = {}
var _manifest_trees: Array[Vector2] = []
var _existing_trees: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()
var _colliders: StaticBody3D
var _decorative_records: Array[Dictionary] = []
var _cover_root: Node3D
var _forest_root: Node3D
var _industrial_y := 0.0
var _industrial_world := Vector3.ZERO


func apply(lab: Node3D) -> Node3D:
	_origin = (lab.get_node("Spawn") as Node3D).global_position
	_data = lab.get_node("Terrain3D").get("data")
	_load_packs()
	_load_manifest_trees()
	_ensure_colliders(lab)
	_apply_atmosphere(lab)
	_build_industrial(lab)
	_build_rocks(lab)
	_build_deadwood(lab)
	_build_extra_trees(lab)
	_cover_root = _build_ground_cover(lab)
	return _cover_root


# --- Atmospheric grade and sky ---------------------------------------------

func _apply_atmosphere(lab: Node3D) -> void:
	var world := lab.get_node("WorldEnvironment") as WorldEnvironment
	var env := world.environment.duplicate() as Environment
	var sky := Sky.new()
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = load(SKY_HDR) as Texture2D
	sky_material.energy_multiplier = 0.62
	sky.sky_material = sky_material
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 0.9
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color("3a4a44")
	env.ambient_light_sky_contribution = 0.62
	env.ambient_light_energy = 0.69
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.78
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_density = 0.0025
	env.fog_light_color = Color("879b97")
	env.fog_light_energy = 0.75
	env.fog_sky_affect = 0.28
	env.fog_aerial_perspective = 0.45
	env.fog_sun_scatter = 0.22
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 0.87
	env.glow_enabled = true
	env.glow_intensity = 0.10
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.3
	env.glow_strength = 0.85
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		env.ssao_enabled = true
		env.ssao_radius = 1.15
		env.ssao_intensity = 1.2
		env.ssao_power = 1.5
		env.ssao_detail = 0.6
		env.ssao_light_affect = 0.18
		env.ssao_ao_channel_affect = 0.25
	world.environment = env
	var sun := lab.get_node("Sun") as DirectionalLight3D
	sun.light_energy = 1.25
	sun.light_color = Color("ffe5c2")
	sun.light_angular_distance = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.3
	var fill := lab.get_node("Fill") as DirectionalLight3D
	fill.light_energy = 0.20
	fill.light_color = Color("9db7d4")


# --- Asset loading ----------------------------------------------------------

func _load_packs() -> void:
	for key: String in PACK_PATHS:
		var packed := load(PACK_PATHS[key]) as PackedScene
		if packed == null:
			push_error("VS01 missing asset pack: %s" % PACK_PATHS[key])
			continue
		var scene := packed.instantiate()
		for child: Node in scene.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				_meshes[str(child.name)] = (child as MeshInstance3D).mesh
		scene.free()
	_tune_alpha_materials()


func _tune_alpha_materials() -> void:
	# The glTF exporter writes the matted fir card material as BLEND; scissor
	# alpha keeps MultiMesh conifers depth-correct without sorting artefacts.
	var tuned: Dictionary = {}
	for mesh: Mesh in _meshes.values():
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface) as StandardMaterial3D
			if material == null or not material.resource_name.contains("FirNeedles"):
				continue
			var key := material.get_instance_id()
			if not tuned.has(key):
				var cutout := material.duplicate() as StandardMaterial3D
				cutout.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				cutout.alpha_scissor_threshold = 0.38
				cutout.cull_mode = BaseMaterial3D.CULL_DISABLED
				cutout.roughness = 0.84
				cutout.metallic = 0.0
				cutout.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				tuned[key] = cutout
			mesh.surface_set_material(surface, tuned[key] as Material)


func _load_manifest_trees() -> void:
	_manifest_trees.clear()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if parsed is Dictionary:
		for row: Dictionary in (parsed as Dictionary).get("placements", []):
			if not str(row.get("kind", "")) in ["pine", "timber"]:
				continue
			var p: Array = row["position"]
			_manifest_trees.append(Vector2(float(p[0]) - _origin.x, float(p[2]) - _origin.z))
	_existing_trees = _manifest_trees.duplicate()
	for pin: Vector2 in Edge.PINS:
		_existing_trees.append(pin)


func _ensure_colliders(lab: Node3D) -> void:
	_colliders = StaticBody3D.new()
	_colliders.name = "Vs01Colliders"
	lab.add_child(_colliders)


func _add_box_collider(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	shape.rotation.y = yaw
	_colliders.add_child(shape)


# --- Shared geometric helpers ----------------------------------------------

func _terrain_y(world_x: float, world_z: float) -> float:
	var value: Variant = _data.call("get_height", Vector3(world_x, 0.0, world_z))
	return float(value)


func _world_point(rel: Vector2, sink := 0.0) -> Vector3:
	var x := _origin.x + rel.x
	var z := _origin.z + rel.y
	return Vector3(x, _terrain_y(x, z) - sink, z)


func _distance_to_segments(point: Vector2, points: Array[Vector2]) -> float:
	var best := INF
	for index in range(points.size() - 1):
		best = minf(best, point.distance_to(
			Geometry2D.get_closest_point_to_segment(point, points[index], points[index + 1])))
	return best


func _trail_clearance(point: Vector2) -> float:
	return _distance_to_segments(point, TRAIL_POINTS)


func _approach_clearance(point: Vector2) -> float:
	return _distance_to_segments(point, APPROACH_POINTS)


func _resource_clearance(point: Vector2) -> float:
	var best := INF
	for family: Array in Opening.POINTS.values():
		for drop: Vector2 in family:
			best = minf(best, point.distance_to(drop))
	return best


func _inside_ruin(point: Vector2, margin: float) -> bool:
	return point.x > RUIN_SLAB_MIN.x - margin and point.x < RUIN_SLAB_MAX.x + margin \
		and point.y > RUIN_SLAB_MIN.y - margin and point.y < RUIN_SLAB_MAX.y + margin


func _in_sight_wedge(point: Vector2, half_width: float) -> bool:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, Vector2.ZERO, RUIN_SIGHT_END)) < half_width


func _near_existing_tree(point: Vector2, distance: float) -> bool:
	for other: Vector2 in _existing_trees:
		if point.distance_squared_to(other) < distance * distance:
			return true
	return false


func _near_points(point: Vector2, points: Array[Vector2], distance: float) -> bool:
	for other: Vector2 in points:
		if point.distance_squared_to(other) < distance * distance:
			return true
	return false


func _multimesh_node(parent: Node3D, node_name: String, mesh: Mesh, transforms: Array,
		shadow: bool, range_end := 0.0, margin := 0.0) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	var bounds := AABB()
	var mesh_box := mesh.get_aabb()
	for index in transforms.size():
		var pose: Transform3D = transforms[index]
		batch.set_instance_transform(index, pose)
		var box := pose * mesh_box
		bounds = box if index == 0 else bounds.merge(box)
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = batch
	instance.custom_aabb = bounds.grow(1.0)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		instance.visibility_range_end = range_end
		instance.visibility_range_end_margin = margin
		instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(instance)
	return instance


func _pose_for(rel: Vector2, scale: float, yaw: float, sink := 0.0) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * scale)
	return Transform3D(basis, _world_point(rel, sink))


# --- Industrial station 07 --------------------------------------------------

func _ruin_world_from_manifest(local_blender: Vector2, lift := 0.0) -> Vector3:
	# Manifest uses Blender local +X width, +Y depth, +Z up with the front at -Y.
	# The ruin node is rotated 180 deg around Y so that its front faces spawn (-Z).
	var local_godot := Vector3(local_blender.x, lift, -local_blender.y)
	return _industrial_world + Basis(Vector3.UP, RUIN_ROTATION_Y) * local_godot


func _build_industrial(lab: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Vs01Industrial"
	lab.add_child(root)
	var center_rel := RUIN_CENTER
	_industrial_world = _world_point(center_rel, 0.0) + Vector3(0.0, RUIN_SLAB_LIFT, 0.0)
	_industrial_y = _industrial_world.y
	var packed := load(RUIN_SCENE) as PackedScene
	if packed == null:
		push_error("VS01 missing station scene")
		return
	var ruin := packed.instantiate() as Node3D
	ruin.name = "PumpingStation07"
	ruin.position = _industrial_world
	ruin.rotation.y = RUIN_ROTATION_Y
	root.add_child(ruin)
	_add_ruin_collisions()
	_add_station_approach_steps(root)
	_add_station_details(root)


func _add_ruin_collisions() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RUIN_MANIFEST))
	if not parsed is Dictionary:
		push_error("VS01 ruin manifest unreadable")
		return
	for item: Dictionary in (parsed as Dictionary).get("collision_boxes", []):
		var size: Array = item["size"]
		var center: Array = item["center"]
		var local_b := Vector3(float(center[0]), float(center[1]), float(center[2]))
		var local_godot := Vector3(local_b.x, local_b.z, -local_b.y)
		var world_center := _industrial_world + Basis(Vector3.UP, RUIN_ROTATION_Y) * local_godot
		_add_box_collider(world_center, Vector3(float(size[0]), float(size[2]), float(size[1])),
			RUIN_ROTATION_Y)


func _add_station_approach_steps(root: Node3D) -> void:
	# Two broad worn concrete steps bridge the terrain to the slab front (south).
	var front_z := _industrial_world.z - 4.0
	var step_x := _industrial_world.x + 1.2
	var lower_ground := _terrain_y(step_x, front_z - 0.95)
	var lower_top := _industrial_y - 0.18
	var lower_height := maxf(0.18, lower_top - (lower_ground - 0.15))
	var upper_top := _industrial_y - 0.02
	var upper_height := maxf(0.16, upper_top - (lower_top - 0.18))
	var specs := [
		{"center": Vector3(step_x, lower_top - lower_height * 0.5, front_z - 0.95),
			"size": Vector3(2.6, lower_height, 0.75)},
		{"center": Vector3(step_x, upper_top - upper_height * 0.5, front_z - 0.34),
			"size": Vector3(2.6, upper_height, 0.55)},
	]
	var material: Material = null
	for child: Node in root.get_children():
		for sub: Node in child.get_children():
			if sub is MeshInstance3D and str(sub.name).contains("ConcreteWorn") and (sub as MeshInstance3D).mesh != null:
				material = (sub as MeshInstance3D).mesh.surface_get_material(0)
	for spec: Dictionary in specs:
		var body := StaticBody3D.new()
		body.name = "StationStep"
		var size: Vector3 = spec["size"]
		var mesh_instance := MeshInstance3D.new()
		var step_mesh := BoxMesh.new()
		step_mesh.size = size
		step_mesh.material = material
		mesh_instance.mesh = step_mesh
		body.add_child(mesh_instance)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
		body.position = spec["center"]
		root.add_child(body)


func _add_station_details(root: Node3D) -> void:
	# Poly Haven barrel_03: two standing, one fallen near the loading slab.
	var barrel_mesh: Mesh = _meshes.get("barrel_03")
	if barrel_mesh == null:
		return
	var placements := [
		{"local": Vector2(0.6, -3.05), "lift": 0.0, "yaw": 12.0, "fallen": false},
		{"local": Vector2(2.05, -3.25), "lift": 0.0, "yaw": -38.0, "fallen": false},
		{"local": Vector2(1.25, -2.55), "lift": 0.34, "yaw": 68.0, "fallen": true},
	]
	for index in placements.size():
		var item: Dictionary = placements[index]
		var world := _ruin_world_from_manifest(item["local"], float(item["lift"]))
		var instance := MeshInstance3D.new()
		instance.name = "Barrel%02d" % index
		instance.mesh = barrel_mesh
		instance.position = world
		if bool(item["fallen"]):
			instance.rotation = Vector3(deg_to_rad(90.0), deg_to_rad(float(item["yaw"])), 0.0)
		else:
			instance.rotation.y = deg_to_rad(float(item["yaw"]))
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(instance)


# --- Rocks ------------------------------------------------------------------

func _build_rocks(lab: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Vs01Rocks"
	lab.add_child(root)
	_rng.seed = 51027
	var big_names: Array[String] = ["rock_moss_01", "rock_moss_02", "rock_moss_03", "rock_moss_04",
		"rock_moss_05", "rock_moss_06", "rock_face_02", "boulder_01"]
	var placed: Array[Vector2] = []
	var groups := {}
	# Trail-flank gateway rocks: leave >2.2 m of tread around the centre line.
	var trail_candidates := [
		{"s": 4.4, "offset": 2.75, "side": 1.0, "mesh": "rock_moss_06", "scale": 0.92},
		{"s": 5.2, "offset": 2.65, "side": -1.0, "mesh": "rock_moss_03", "scale": 0.78},
		{"s": 9.4, "offset": 2.85, "side": 1.0, "mesh": "rock_face_02", "scale": 0.86},
		{"s": 10.2, "offset": 2.95, "side": -1.0, "mesh": "boulder_01", "scale": 0.82},
		{"s": 14.2, "offset": 2.8, "side": 1.0, "mesh": "rock_moss_02", "scale": 0.80},
		{"s": 15.0, "offset": 3.1, "side": -1.0, "mesh": "rock_moss_01", "scale": 0.72},
	]
	var direction := Vector2(1.0, 1.0).normalized()
	var normal := Vector2(-direction.y, direction.x)
	for candidate: Dictionary in trail_candidates:
		var center: Vector2 = direction * float(candidate["s"])
		var rel: Vector2 = center + normal * float(candidate["offset"]) * float(candidate["side"])
		_try_place_rock(groups, placed, rel, str(candidate["mesh"]), float(candidate["scale"]), candidate, true)
	# Scattered boulders around the station's sunken footings.
	var ruin_rocks := [
		{"rel": Vector2(-18.7, 20.1), "mesh": "rock_moss_01", "scale": 0.82},
		{"rel": Vector2(-18.6, 27.0), "mesh": "rock_moss_05", "scale": 0.86},
		{"rel": Vector2(-3.6, 26.8), "mesh": "rock_moss_04", "scale": 0.72},
		{"rel": Vector2(-3.9, 28.3), "mesh": "rock_moss_02", "scale": 0.78},
		{"rel": Vector2(-15.2, 29.7), "mesh": "rock_moss_06", "scale": 0.68},
		{"rel": Vector2(-5.0, 18.2), "mesh": "rock_moss_03", "scale": 0.72},
		{"rel": Vector2(-16.8, 18.8), "mesh": "boulder_01", "scale": 0.72},
	]
	for index in ruin_rocks.size():
		var item: Dictionary = ruin_rocks[index]
		_try_place_rock(groups, placed, item["rel"], str(item["mesh"]), float(item["scale"]),
			{"yaw": 35.0 + index * 47.0, "sink": 0.22, "force": true}, true)
	# Natural forest scatter.
	var scatter_patches := [
		{"center": Vector2(-12.0, 8.0), "radius": 11.0, "tries": 26, "count": 5},
		{"center": Vector2(12.0, 23.0), "radius": 7.0, "tries": 18, "count": 2},
		{"center": Vector2(-4.0, -12.0), "radius": 10.0, "tries": 18, "count": 3},
		{"center": Vector2(20.0, 2.0), "radius": 8.0, "tries": 16, "count": 2},
	]
	for patch: Dictionary in scatter_patches:
		var added := 0
		for attempt in int(patch["tries"]):
			if added >= int(patch["count"]):
				break
			var rel: Vector2 = (patch["center"] as Vector2) \
				+ Vector2.from_angle(_rng.randf() * TAU) * float(patch["radius"]) * sqrt(_rng.randf())
			var mesh_name: String = big_names[_rng.randi_range(0, 5)]
			if _try_place_rock(groups, placed, rel, mesh_name, _rng.randf_range(0.52, 0.82), {}, true):
				added += 1
	# Small pebbles: high instance counts, no collisions.
	var pebbles := {"rock_07": [], "rock_09": []}
	for attempt in 380:
		if pebbles["rock_07"].size() + pebbles["rock_09"].size() >= 72:
			break
		var rel := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 27.0
		if _trail_clearance(rel) < 0.95 or _resource_clearance(rel) < 1.3 \
				or _inside_ruin(rel, 0.35) or rel.distance_to(Vector2.ZERO) < 1.0:
			continue
		if rel.distance_to(CLEARING_CENTER) < CLEARING_RADIUS or _near_points(rel, [REFUGE_CENTER], 8.0):
			continue
		var key := "rock_07" if _rng.randf() < 0.55 else "rock_09"
		(pebbles[key] as Array).append(_pose_for(rel, _rng.randf_range(0.85, 1.75), _rng.randf() * TAU, 0.02))
	for key: String in pebbles:
		if not (pebbles[key] as Array).is_empty():
			_cover_batch(root, "Pebbles_%s" % key, _meshes[key] as Mesh, pebbles[key], 46.0, 6.0, "lab_stone")
	for mesh_name: String in groups:
		var entry: Dictionary = groups[mesh_name]
		if (entry["transforms"] as Array).is_empty():
			continue
		_multimesh_node(root, "Rocks_%s" % mesh_name, _meshes[mesh_name] as Mesh,
			entry["transforms"], true, 110.0, 15.0)
	root.set_meta("rock_collider_count", _collider_count())


func _try_place_rock(groups: Dictionary, placed: Array[Vector2], rel: Vector2, mesh_name: String,
		scale: float, options: Dictionary, collide: bool) -> bool:
	if not bool(options.get("force", false)):
		if not FOREST_BOUNDS.has_point(rel) or rel.distance_to(Vector2.ZERO) < 3.4:
			return false
		if _trail_clearance(rel) < 2.15 or _approach_clearance(rel) < 2.1:
			return false
		if _resource_clearance(rel) < 2.3 or _inside_ruin(rel, 0.45):
			return false
		if rel.distance_to(CLEARING_CENTER) < CLEARING_RADIUS + 0.5 or _near_points(rel, [REFUGE_CENTER], 8.5):
			return false
		for other: Vector2 in placed:
			if rel.distance_squared_to(other) < 2.1 * 2.1:
				return false
	placed.append(rel)
	var yaw := deg_to_rad(float(options.get("yaw", _rng.randf_range(0.0, 360.0))))
	var sink := float(options.get("sink", 0.16 + 0.12 * scale))
	var pose := _pose_for(rel, scale, yaw, sink)
	if not groups.has(mesh_name):
		groups[mesh_name] = {"transforms": []}
	(groups[mesh_name]["transforms"] as Array).append(pose)
	if collide:
		var mesh := _meshes[mesh_name] as Mesh
		var box := mesh.get_aabb()
		var world_center: Vector3 = pose * box.get_center()
		var world_size := Vector3(box.size.x * scale, box.size.y * scale, box.size.z * scale)
		_add_box_collider(Vector3(world_center.x, world_center.y, world_center.z),
			Vector3(world_size.x * 0.78, world_size.y * 0.95, world_size.z * 0.78), yaw)
	return true


func _collider_count() -> int:
	return _colliders.get_child_count() if _colliders != null else 0


# --- Deadwood ---------------------------------------------------------------

func _build_deadwood(lab: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Vs01Deadwood"
	lab.add_child(root)
	_rng.seed = 51028
	var trunks := [
		{"mesh": "dead_trunk_thick", "rel": Vector2(-9.0, 4.8), "yaw": 28.0, "scale": 0.86, "collide": true},
		{"mesh": "dead_trunk_thin", "rel": Vector2(5.9, 12.0), "yaw": -52.0, "scale": 1.0, "collide": true},
		{"mesh": "dead_trunk_thick", "rel": Vector2(-15.0, 18.0), "yaw": 112.0, "scale": 0.78, "collide": true},
		{"mesh": "dead_trunk_thin", "rel": Vector2(13.1, 13.6), "yaw": 18.0, "scale": 0.9, "collide": true},
	]
	for index in trunks.size():
		var item: Dictionary = trunks[index]
		var rel: Vector2 = item["rel"]
		var yaw := deg_to_rad(float(item["yaw"]))
		var scale := float(item["scale"])
		var pose := _pose_for(rel, scale, yaw, 0.035)
		var holder := Node3D.new()
		holder.name = "DeadTrunk%02d" % index
		holder.transform = pose
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = _meshes[str(item["mesh"])] as Mesh
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(mesh_instance)
		root.add_child(holder)
		if bool(item["collide"]):
			var box := (mesh_instance.mesh as Mesh).get_aabb()
			var center := pose * box.get_center()
			_add_box_collider(center, box.size * scale * Vector3(0.9, 0.9, 0.9), yaw)
	var branches := {"dead_branch_a": [], "dead_branch_b": [], "dead_branch_c": []}
	var branch_names := ["dead_branch_a", "dead_branch_b", "dead_branch_c"]
	for attempt in 160:
		var total := (branches["dead_branch_a"] as Array).size() \
			+ (branches["dead_branch_b"] as Array).size() + (branches["dead_branch_c"] as Array).size()
		if total >= 18:
			break
		var rel := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 27.0
		if _resource_clearance(rel) < 1.8 or _inside_ruin(rel, 0.3) or rel.distance_to(Vector2.ZERO) < 3.0:
			continue
		if rel.distance_to(CLEARING_CENTER) < CLEARING_RADIUS or _near_points(rel, [REFUGE_CENTER], 8.0):
			continue
		if _trail_clearance(rel) < 1.4 and _rng.randf() < 0.7:
			continue
		var key: String = branch_names[_rng.randi_range(0, 2)]
		(branches[key] as Array).append(_pose_for(rel, _rng.randf_range(1.1, 1.75), _rng.randf() * TAU, 0.02))
	for key: String in branches:
		if not (branches[key] as Array).is_empty():
			_multimesh_node(root, "DeadBranches_%s" % key, _meshes[key] as Mesh, branches[key], true, 52.0, 8.0)


# --- Decorative trees (distinct from harvestable PhysicalTimber) ------------

func _build_extra_trees(lab: Node3D) -> void:
	_forest_root = Node3D.new()
	_forest_root.name = "Vs01Forest"
	_forest_root.set_meta("tree_role", DECORATIVE_ROLE)
	_forest_root.set_meta("harvest_contract", "")
	lab.add_child(_forest_root)
	_rng.seed = 51026
	var firs: Array[Vector2] = []
	var fir_groups := {}
	var patch_plan := [
		{"center": Vector2(-20.5, 7.0), "radius": 9.5, "count": 10},
		{"center": Vector2(-24.0, 23.0), "radius": 6.0, "count": 7},
		{"center": Vector2(-12.0, 34.0), "radius": 4.8, "count": 7},
		{"center": Vector2(1.5, 27.5), "radius": 4.5, "count": 4},
		{"center": Vector2(16.5, 22.0), "radius": 8.0, "count": 7},
		{"center": Vector2(21.0, 4.5), "radius": 9.5, "count": 10},
		{"center": Vector2(-3.0, -19.0), "radius": 10.0, "count": 9},
		{"center": Vector2(-21.0, -10.0), "radius": 8.0, "count": 6},
		{"center": Vector2(25.0, -9.0), "radius": 6.5, "count": 5},
	]
	for patch: Dictionary in patch_plan:
		var added := 0
		for attempt in int(patch["count"]) * 28:
			if added >= int(patch["count"]):
				break
			var rel: Vector2 = (patch["center"] as Vector2) \
				+ Vector2.from_angle(_rng.randf() * TAU) * float(patch["radius"]) * sqrt(_rng.randf())
			if not _valid_new_tree(rel, 4.3, 6.8, 4.2, 3.4, 3.1, 2.9, 6.4, firs, []):
				continue
			firs.append(rel)
			added += 1
			var variant_index := _rng.randi_range(0, 2)
			var letter: String = ["a", "b", "c"][variant_index]
			var lod := "lod0" if rel.distance_to(Vector2.ZERO) < 26.0 else "lod1"
			var mesh_name := "fircard_%s_%s" % [letter, lod]
			var scale := _rng.randf_range(0.66, 0.92) if lod == "lod0" else _rng.randf_range(0.76, 1.02)
			var yaw := _rng.randf() * TAU
			_append_tree(fir_groups, mesh_name, rel, scale, yaw, 0.05)
			_add_box_collider(_world_point(rel, 0.0) + Vector3(0.0, 1.5, 0.0),
				Vector3(float(FIR_TRUNK[letter]) * scale, 3.0, float(FIR_TRUNK[letter]) * scale), yaw)
			_record_decorative("fir", "fir_tree_01_" + letter, rel, scale, mesh_name)
	for mesh_name: String in fir_groups:
		var node := _multimesh_node(_forest_root, "DecorativeFirs_%s" % mesh_name,
			_meshes[mesh_name] as Mesh, fir_groups[mesh_name], true, 115.0, 16.0)
		node.set_meta("tree_role", DECORATIVE_ROLE)

	# Young firs and broadleaf/birch-like understory trees.
	var young_groups := {}
	var young_plan := [
		{"center": Vector2(-8.5, 13.5), "radius": 5.0, "count": 5},
		{"center": Vector2(10.8, 14.0), "radius": 4.5, "count": 4},
		{"center": Vector2(-3.5, 4.5), "radius": 4.0, "count": 4},
		{"center": Vector2(12.5, 27.0), "radius": 4.5, "count": 4},
		{"center": Vector2(-13.0, 1.5), "radius": 5.5, "count": 4},
		{"center": Vector2(18.5, 10.0), "radius": 5.5, "count": 4},
		{"center": Vector2(-2.0, -10.0), "radius": 6.0, "count": 4},
		{"center": Vector2(-6.5, 16.5), "radius": 3.8, "count": 4},
		{"center": Vector2(16.5, 16.0), "radius": 4.2, "count": 4},
		{"center": Vector2(-18.0, 14.0), "radius": 4.5, "count": 4},
	]
	var young_total := 0
	for patch: Dictionary in young_plan:
		var added := 0
		for attempt in int(patch["count"]) * 46:
			if added >= int(patch["count"]) or young_total >= 28:
				break
			var rel: Vector2 = (patch["center"] as Vector2) \
				+ Vector2.from_angle(_rng.randf() * TAU) * float(patch["radius"]) * sqrt(_rng.randf())
			if not _valid_new_tree(rel, 2.7, 5.0, 2.9, 2.5, 2.3, 2.3, 5.4, firs, []):
				continue
			# Keep a denser occupancy list for young-tree spacing.
			var placed_young := _young_placed_list(young_groups)
			if _near_points(rel, placed_young, 2.2):
				continue
			added += 1
			young_total += 1
			var roll := _rng.randf()
			var mesh_name := ""
			var scale := 1.0
			var trunk := 0.24
			if roll < 0.46:
				mesh_name = "birch_young_lod0" if rel.distance_to(Vector2.ZERO) <= 22.0 else "birch_young_lod1"
				scale = _rng.randf_range(0.62, 0.95)
				trunk = 0.26
			else:
				var letter: String = ["a", "b", "c"][_rng.randi_range(0, 2)]
				mesh_name = "fircard_%s_lod0" % letter
				scale = _rng.randf_range(0.30, 0.45)
				trunk = 0.30
			var yaw := _rng.randf() * TAU
			_append_tree(young_groups, mesh_name, rel, scale, yaw, 0.05)
			_add_box_collider(_world_point(rel, 0.0) + Vector3(0.0, 0.95, 0.0),
				Vector3(trunk * scale, 1.9, trunk * scale), yaw)
			_record_decorative("young_tree", mesh_name.trim_suffix("_lod0").trim_suffix("_lod1"), rel, scale, mesh_name)
	for mesh_name: String in young_groups:
		var node := _multimesh_node(_forest_root, "DecorativeYoung_%s" % mesh_name,
			_meshes[mesh_name] as Mesh, young_groups[mesh_name], true, 82.0, 12.0)
		node.set_meta("tree_role", DECORATIVE_ROLE)
	_forest_root.set_meta("decorative_tree_records", _decorative_records)


func _young_placed_list(groups: Dictionary) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for key: String in groups:
		for pose: Transform3D in groups[key]:
			result.append(Vector2(pose.origin.x - _origin.x, pose.origin.z - _origin.z))
	return result


func _valid_new_tree(rel: Vector2, spacing_firs: float, spawn_radius: float, trail_clear: float,
		approach_clear: float, resource_clear: float, ruin_margin: float, wedge_half: float,
		firs: Array[Vector2], _extra: Array) -> bool:
	if not FOREST_BOUNDS.has_point(rel) or rel.distance_to(Vector2.ZERO) < spawn_radius:
		return false
	if _trail_clearance(rel) < trail_clear or _approach_clearance(rel) < approach_clear:
		return false
	if _resource_clearance(rel) < resource_clear or _inside_ruin(rel, ruin_margin):
		return false
	if rel.distance_to(CLEARING_CENTER) < CLEARING_RADIUS + 1.0 \
			or absf(rel.x - REFUGE_CENTER.x) < 8.0 and absf(rel.y - REFUGE_CENTER.y) < 7.0:
		return false
	if _in_sight_wedge(rel, wedge_half):
		return false
	if _near_existing_tree(rel, 2.7) or _near_points(rel, firs, spacing_firs):
		return false
	return true


func _append_tree(groups: Dictionary, mesh_name: String, rel: Vector2, scale: float,
		yaw: float, sink: float) -> void:
	if not groups.has(mesh_name):
		groups[mesh_name] = []
	(groups[mesh_name] as Array).append(_pose_for(rel, scale, yaw, sink))


func _record_decorative(kind: String, species: String, rel: Vector2, scale: float,
		mesh_name: String) -> void:
	var world := _world_point(rel, 0.0)
	_decorative_records.append({
		"id": "vs01_%s_%03d" % [kind, _decorative_records.size()],
		"tree_role": DECORATIVE_ROLE, "kind": kind, "species": species,
		"harvest_contract": "", "convertible": true,
		"position": [world.x, world.y, world.z], "scale": scale, "mesh": mesh_name,
	})


# --- Ground cover: real ferns, grasses, nettles, moss -----------------------

func _build_ground_cover(lab: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Vs01GroundCover"
	lab.add_child(root)
	_rng.seed = 51029
	var fern_meshes := ["fern_a", "fern_b", "fern_c", "fern_d"]
	var grass_meshes := ["grass_large_a", "grass_large_b", "grass_mid_a", "grass_mid_b",
		"grass_tall_a", "grass_tall_b", "grass_tall_c"]
	var nettle_meshes := ["nettle_tall_a", "nettle_medium_a"]
	var moss_meshes := ["moss_tall_a", "moss_b"]

	var fern_batches := {}
	var grass_batches := {}
	var nettle_batches := {}
	var moss_batches := {}
	# Anchor trees: existing manifest pines/timbers plus freshly planted decoration.
	var anchors: Array[Vector2] = []
	for tree_rel: Vector2 in _manifest_trees:
		if tree_rel.length() < 35.0:
			anchors.append(tree_rel)
	for record: Dictionary in _decorative_records:
		if str(record["kind"]) == "fir":
			var pos: Array = record["position"]
			anchors.append(Vector2(float(pos[0]) - _origin.x, float(pos[2]) - _origin.z))
	# Ferns hug trunks and rock shade, as radial clumps plus open clusters.
	for anchor: Vector2 in anchors:
		for index in _rng.randi_range(2, 4):
			var rel := _fern_candidate(anchor, _rng.randf_range(1.45, 3.9))
			_plant_fern(fern_batches, fern_meshes, rel, _rng.randf_range(0.95, 1.55))
	for center: Vector2 in [Vector2(-8.0, 8.0), Vector2(-15.0, 15.0), Vector2(-4.5, 14.0),
			Vector2(15.0, 21.5), Vector2(-18.0, -4.0), Vector2(14.0, 4.0), Vector2(-9.0, -12.0),
			Vector2(22.0, 13.0), Vector2(4.0, -7.0), Vector2(-24.0, 18.0),
			Vector2(-18.5, 17.0), Vector2(-6.0, 13.8), Vector2(10.5, 6.0)]:
		for member in 18:
			var rel := center + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.4, 4.4)
			_plant_fern(fern_batches, fern_meshes, rel, _rng.randf_range(0.95, 1.7))
	# Fern ring around the pumping station, spilling onto the debris edges.
	for side in 4:
		for member in 8:
			var along := _rng.randf_range(-1.0, 1.0)
			var outside := _rng.randf_range(0.25, 2.2)
			var rel := Vector2.ZERO
			match side:
				0:
					rel = Vector2(lerpf(RUIN_SLAB_MIN.x, RUIN_SLAB_MAX.x, along * 0.5 + 0.5), RUIN_SLAB_MAX.y - 1.2 + outside)
				1:
					rel = Vector2(RUIN_SLAB_MIN.x - 1.6 + outside, lerpf(RUIN_SLAB_MIN.y, RUIN_SLAB_MAX.y, along * 0.5 + 0.5))
				2:
					rel = Vector2(lerpf(RUIN_SLAB_MIN.x, RUIN_SLAB_MAX.x, along * 0.5 + 0.5), RUIN_SLAB_MIN.y + 0.9 - outside)
				_:
					rel = Vector2(RUIN_SLAB_MAX.x - 1.2 - outside, lerpf(RUIN_SLAB_MIN.y, RUIN_SLAB_MAX.y, along * 0.5 + 0.5))
			if _inside_ruin(rel, 0.16) or _resource_clearance(rel) < 1.6:
				continue
			_plant_fern(fern_batches, fern_meshes, rel, _rng.randf_range(0.95, 1.5))
	# Grasses and sedges brighten trail verges and forest openings.
	for center: Vector2 in [Vector2(4.0, 7.0), Vector2(9.0, 11.0), Vector2(13.0, 15.0),
			Vector2(4.5, 12.0), Vector2(-3.0, 8.0), Vector2(-9.0, 5.0), Vector2(-13.0, 14.0),
			Vector2(10.0, 22.0), Vector2(-5.0, 20.0), Vector2(17.0, 7.0), Vector2(1.0, -6.0),
			Vector2(-10.0, -9.0), Vector2(8.0, 30.0), Vector2(-18.0, 23.0)]:
		for member in 22:
			var rel := center + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.2, 2.8)
			_plant_grass(grass_batches, grass_meshes, rel)
	# Trail-edge strips, sparse enough not to hide the muddy tread.
	for attempt in 620:
		if _grass_total(grass_batches) >= 240:
			break
		var rel := _trail_flank_point(1.05, 3.3)
		_plant_grass(grass_batches, grass_meshes, rel)
	# Nettles near the station and richer forest edges.
	for attempt in 280:
		if _simple_total(nettle_batches) >= 96:
			break
		var rel: Vector2
		if attempt % 2 == 0:
			rel = _trail_flank_point(1.1, 2.9)
		else:
			rel = Vector2(_rng.randf_range(-24.0, 26.0), _rng.randf_range(-24.0, 31.0))
		_plant_nettle(nettle_batches, nettle_meshes, rel)
	# Moss clumps at tree bases, rock feet and slab edges (source plants are tiny).
	for anchor: Vector2 in anchors:
		for member in 2:
			var rel := anchor + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.45, 1.5)
			_plant_moss(moss_batches, moss_meshes, rel)
	for member in 70:
		var rel := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 28.0
		if _inside_ruin(rel, 0.15) or _resource_clearance(rel) < 1.5:
			continue
		_plant_moss(moss_batches, moss_meshes, rel)

	for key: String in fern_batches:
		_cover_batch(root, "Ferns_%s" % key, _meshes[key] as Mesh, fern_batches[key], 46.0, 6.0)
	for key: String in grass_batches:
		_cover_batch(root, "Grass_%s" % key, _meshes[key] as Mesh, grass_batches[key], 36.0, 6.0)
	for key: String in nettle_batches:
		_cover_batch(root, "Nettles_%s" % key, _meshes[key] as Mesh, nettle_batches[key], 34.0, 6.0, "primitive_fiber")
	for key: String in moss_batches:
		_cover_batch(root, "Moss_%s" % key, _meshes[key] as Mesh, moss_batches[key], 24.0, 4.0)
	root.set_meta("cover_layer", "vs01_real_flora")
	return root


func _fern_candidate(center: Vector2, radius: float) -> Vector2:
	return center + Vector2.from_angle(_rng.randf() * TAU) * radius * sqrt(_rng.randf())


func _cover_allowed(rel: Vector2, trail_clear: float) -> bool:
	if rel.distance_to(Vector2.ZERO) < 1.8:
		return false
	if _trail_clearance(rel) < trail_clear or _approach_clearance(rel) < trail_clear * 0.92:
		return false
	if _resource_clearance(rel) < 1.6:
		return false
	if _inside_ruin(rel, 0.22):
		return false
	if rel.distance_to(CLEARING_CENTER) < CLEARING_RADIUS - 0.6:
		return false
	if _near_points(rel, [REFUGE_CENTER], 4.4):
		return false
	return true


func _plant_fern(batches: Dictionary, meshes: Array, rel: Vector2, scale: float) -> bool:
	if not _cover_allowed(rel, 1.12):
		return false
	var mesh_name: String = meshes[_weighted_pick([1, 4, 4, 1])]
	if not batches.has(mesh_name):
		batches[mesh_name] = []
	(batches[mesh_name] as Array).append(_pose_for(rel, scale, _rng.randf() * TAU, 0.035))
	return true


func _plant_grass(batches: Dictionary, meshes: Array, rel: Vector2) -> bool:
	if not _cover_allowed(rel, 1.02):
		return false
	var mesh_name: String = meshes[_weighted_pick([2, 2, 2, 2, 2, 2, 2])]
	if not batches.has(mesh_name):
		batches[mesh_name] = []
	(batches[mesh_name] as Array).append(_pose_for(rel, _rng.randf_range(1.35, 2.25), _rng.randf() * TAU, 0.03))
	return true


func _plant_nettle(batches: Dictionary, meshes: Array, rel: Vector2) -> bool:
	if not _cover_allowed(rel, 1.1):
		return false
	var mesh_name: String = meshes[_rng.randi_range(0, meshes.size() - 1)]
	if not batches.has(mesh_name):
		batches[mesh_name] = []
	(batches[mesh_name] as Array).append(_pose_for(rel, _rng.randf_range(1.5, 2.3), _rng.randf() * TAU, 0.03))
	return true


func _plant_moss(batches: Dictionary, meshes: Array, rel: Vector2) -> void:
	if _inside_ruin(rel, 0.1):
		return
	var mesh_name: String = meshes[_rng.randi_range(0, meshes.size() - 1)]
	if not batches.has(mesh_name):
		batches[mesh_name] = []
	(batches[mesh_name] as Array).append(_pose_for(rel, _rng.randf_range(8.0, 14.0), _rng.randf() * TAU, 0.01))


func _weighted_pick(weights: Array) -> int:
	var total := 0
	for weight: int in weights:
		total += weight
	var roll := _rng.randi_range(0, total - 1)
	for index in weights.size():
		roll -= int(weights[index])
		if roll < 0:
			return index
	return weights.size() - 1


func _grass_total(batches: Dictionary) -> int:
	return _simple_total(batches)


func _simple_total(batches: Dictionary) -> int:
	var total := 0
	for key: String in batches:
		total += (batches[key] as Array).size()
	return total


func _trail_flank_point(min_offset: float, max_offset: float) -> Vector2:
	# Pick a point along the walkable trail segments, offset to either side.
	var segment_roll := _rng.randf()
	var start := TRAIL_POINTS[0]
	var end := TRAIL_POINTS[1]
	if segment_roll > 0.82:
		start = TRAIL_POINTS[1]
		end = TRAIL_POINTS[2]
	elif segment_roll > 0.64:
		start = TRAIL_POINTS[2]
		end = TRAIL_POINTS[3]
	var t := _rng.randf_range(0.08, 0.92)
	var center := start.lerp(end, t)
	var direction := (end - start).normalized()
	var normal := Vector2(-direction.y, direction.x)
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	return center + normal * side * _rng.randf_range(min_offset, max_offset)


func _cover_batch(parent: Node3D, node_name: String, mesh: Mesh, transforms: Array,
		range_end: float, margin: float, item_id := "") -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	var bounds := AABB()
	var mesh_box := mesh.get_aabb()
	var originals: Array = []
	var roots := PackedVector2Array()
	roots.resize(transforms.size())
	for index in transforms.size():
		var local: Transform3D = transforms[index]
		originals.append(local)
		roots[index] = Vector2(local.origin.x, local.origin.z)
		batch.set_instance_transform(index, local)
		var box := local * mesh_box
		bounds = box if index == 0 else bounds.merge(box)
	var field := MultiMeshInstance3D.new()
	field.name = node_name
	field.multimesh = batch
	field.custom_aabb = bounds.grow(1.5)
	field.extra_cull_margin = 0.25
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	field.visibility_range_end = range_end
	field.visibility_range_end_margin = margin
	field.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	field.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	field.set_meta("cover_local", originals)
	field.set_meta("cover_roots", roots)
	field.set_meta("cover_hidden", PackedByteArray())
	if not item_id.is_empty():
		field.set_meta("ground_item", item_id)
	parent.add_child(field)
