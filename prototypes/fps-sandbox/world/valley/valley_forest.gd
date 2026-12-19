extends RefCounted

## Valley world population (Jalon A): opening resources, the 68 historical
## harvestable pines (same stock IDs 3101..3168 as VS01), decorative conifers,
## mossy boulders and non-harvestable ground cover. All positions come from
## world/valley/valley_manifest.json and are snapped on the Terrain3D data.

const ValleyLayout = preload("res://world/valley/valley_layout.gd")
const SurvivalProfileScript = preload("res://systems/primitive/survival_profile.gd")
const ForageScript = preload("res://systems/primitive/forage_node.gd")
const BushScript = preload("res://systems/primitive/woody_bush.gd")
const Timber = preload("res://systems/harvesting/physical_timber.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")

const PACK_PATHS := {
	"conifers": "res://assets/environment/vs01/trees/conifers.glb",
	"rocks": "res://assets/environment/vs01/rocks/rocks.glb",
	"ferns": "res://assets/environment/vs01/foliage/ferns.glb",
	"undergrowth": "res://assets/environment/vs01/foliage/undergrowth.glb",
}
const GROUND_OFFSET := 0.16
const FIBER_PATCH_CAPACITY_PICKS := 3
const FIR_TREE_CELL := 64.0
const COVER_CELL := 40.0
const CONIFER_TRUNK_HEIGHT := 4.0
const CONIFER_TRUNK_SIZE := 0.52
const ROCK_COLLIDER_MIN_SCALE := 0.8
const ROCK_COLLIDER_SIZE := Vector3(2.0, 1.35, 2.0)
const ROCK_COLLIDER_LIFT := 0.45
const FIRST_LOOSE_INSTANCE_ID := 5200
const PATCH_ALPHA_ROLE := "decorative_ground_cover"


# --- Primitive resources ------------------------------------------------------

## Spawns the valley's loose branches, loose stones, fiber patches and woody
## bushes using the same nodes as the First Playable opening, at manifest
## positions instead of the legacy ring. Returns the next free instance id.
static func populate_resources(manifest: Dictionary, terrain_data: Object,
		profile: SurvivalProfileScript, survival: Node3D, world_field: WorldItemField,
		catalog: ItemCatalog, next_instance_id: int) -> int:
	var next_id := next_instance_id
	var bush_index := 0
	var patch_index := 0
	for raw: Variant in manifest.get("resources", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var kind := str(entry.get("kind", ""))
		var at_manifest := ValleyLayout.vec3(entry.get("position", []))
		var ground := ValleyLayout.height_at(terrain_data, at_manifest.x, at_manifest.z)
		match kind:
			"branch":
				if _spawn_loose(world_field, catalog, "primitive_branch",
						Vector3(at_manifest.x, ground + GROUND_OFFSET, at_manifest.z), next_id):
					next_id += 1
			"stone":
				if _spawn_loose(world_field, catalog, "lab_stone",
						Vector3(at_manifest.x, ground + GROUND_OFFSET, at_manifest.z), next_id):
					next_id += 1
			"fiber":
				var patch := ForageScript.new()
				patch.name = "ValleyFiberPatch%02d" % patch_index
				if patch.configure(catalog, "primitive_fiber", profile.fiber_yield(),
						profile.fiber_yield() * FIBER_PATCH_CAPACITY_PICKS,
						profile.fiber_respawn_seconds()) != OK:
					patch.free()
					continue
				survival.add_child(patch)
				patch.position = Vector3(at_manifest.x, ground, at_manifest.z)
				patch.rotation.y = fmod(float(patch_index) * 1.7, TAU)
				survival.register_patch(patch)
				patch_index += 1
			"bush":
				var bush := BushScript.new()
				bush.name = "ValleyWoodyBush%02d" % bush_index
				if bush.configure(profile.bush_hits(), profile.bush_yields(),
						profile.bush_respawn_seconds()) != OK:
					bush.free()
					continue
				survival.add_child(bush)
				bush.position = Vector3(at_manifest.x, ground, at_manifest.z)
				bush.rotation.y = fmod(float(bush_index) * 2.1, TAU)
				survival.register_bush(bush)
				bush_index += 1
	return next_id


static func _spawn_loose(world_field: WorldItemField, catalog: ItemCatalog, item_id: String,
		position: Vector3, instance_id: int) -> bool:
	if world_field == null or catalog == null:
		return false
	var carrier := Bag.new()
	if carrier.configure(catalog, 1, Bag.MAX_WEIGHT_GRAMS) != OK:
		return false
	if carrier.insert(0, instance_id, item_id, 1) != Bag.Result.ACCEPTED:
		return false
	return world_field.request_drop(carrier, instance_id, position) > 0


# --- Harvestable timber -------------------------------------------------------

## Creates the 68 PhysicalTimber nodes with the legacy identities extracted
## from the VS01 plan (stock_instance_id 3101..3168, original contract id).
static func populate_timber(manifest: Dictionary, terrain_data: Object,
		resources: Node, world_field: WorldItemField, catalog: ItemCatalog,
		player_rid: RID) -> int:
	var spawned := 0
	for raw: Variant in manifest.get("trees", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var tree := Timber.new()
		tree.name = str(entry["id"])
		var contract_id := str(entry.get("tree_contract", Timber.DEFAULT_CONTRACT_ID))
		if tree.configure_tree(contract_id) != OK or tree.setup(world_field, catalog, player_rid) != OK:
			tree.free()
			continue
		tree.stock_instance_id = int(entry["stock_instance_id"])
		resources.add_child(tree)
		var raw_position := ValleyLayout.vec3(entry.get("position", []))
		var ground := ValleyLayout.height_at(terrain_data, raw_position.x, raw_position.z)
		tree.position = Vector3(raw_position.x, ground, raw_position.z)
		tree.rotation_degrees.y = float(entry.get("rotation_y_deg", 0.0))
		var label: Variant = tree.get("_label")
		if label is Label3D:
			(label as Label3D).visible = false
		spawned += 1
	return spawned


# --- Decorative environment ---------------------------------------------------

## Builds decorative conifers, mossy boulders and low ground cover. These are
## visual only: no node here answers harvest gestures, and no nettle/nut-like
## lookalike of a harvestable family is placed along the routes.
static func populate_decoration(lab: Node3D, manifest: Dictionary, terrain_data: Object) -> Node3D:
	var root := Node3D.new()
	root.name = "ValleyVegetation"
	lab.add_child(root)
	var meshes := _load_pack_meshes()
	if meshes.is_empty():
		push_error("Valley decoration packs unavailable")
		return root
	var colliders := StaticBody3D.new()
	colliders.name = "ValleyNatureColliders"
	colliders.collision_layer = 1
	colliders.collision_mask = 0
	lab.add_child(colliders)
	_build_conifers(root, colliders, manifest, meshes, terrain_data)
	_build_rocks(root, colliders, manifest, meshes, terrain_data)
	_build_cover(root, manifest, meshes, terrain_data)
	return root


static func _load_pack_meshes() -> Dictionary:
	var meshes := {}
	for key: String in PACK_PATHS:
		if not ResourceLoader.exists(PACK_PATHS[key]):
			push_error("Missing VS01 packing asset: %s" % PACK_PATHS[key])
			continue
		var packed := load(PACK_PATHS[key]) as PackedScene
		if packed == null:
			continue
		var scene := packed.instantiate()
		for child: Node in scene.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				meshes[str(child.name)] = (child as MeshInstance3D).mesh
		scene.free()
	_tune_conifer_materials(meshes)
	return meshes


# Same cutout conversion as VS01: glTF exports the fir card material as BLEND;
# alpha scissor keeps MultiMesh conifers depth-correct without sorting issues.
static func _tune_conifer_materials(meshes: Dictionary) -> void:
	var tuned := {}
	for mesh: Mesh in meshes.values():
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
				tuned[key] = cutout
			mesh.surface_set_material(surface, tuned[key] as Material)


static func _build_conifers(root: Node3D, colliders: StaticBody3D, manifest: Dictionary,
		meshes: Dictionary, terrain_data: Object) -> void:
	var batches := {}
	for raw: Variant in manifest.get("conifers", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var mesh_name := str(entry.get("mesh", ""))
		if not meshes.has(mesh_name) and mesh_name.begins_with("fir_"):
			mesh_name = "fircard_" + mesh_name.trim_prefix("fir_")
		if not meshes.has(mesh_name):
			continue
		var point := ValleyLayout.vec3(entry.get("position", []))
		var scale := float(entry.get("scale", 0.85))
		var yaw := deg_to_rad(float(entry.get("rotation_y_deg", 0.0)))
		var ground := ValleyLayout.height_at(terrain_data, point.x, point.z)
		var pose := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale),
			Vector3(point.x, ground - 0.05, point.z))
		var key := "%s@%d_%d" % [mesh_name, int(floor(point.x / FIR_TREE_CELL)),
			int(floor(point.z / FIR_TREE_CELL))]
		if not batches.has(key):
			batches[key] = {"mesh": meshes[mesh_name] as Mesh, "poses": [] as Array[Transform3D]}
		(batches[key]["poses"] as Array[Transform3D]).append(pose)
		var trunk_width := float(entry.get("trunk_radius", 0.24)) * 2.0 / 0.56 * CONIFER_TRUNK_SIZE
		_add_box_collider(colliders, "ConiferTrunk",
			Vector3(point.x, ground + CONIFER_TRUNK_HEIGHT * 0.5, point.z),
			Vector3(maxf(0.34, trunk_width), CONIFER_TRUNK_HEIGHT, maxf(0.34, trunk_width)))
	for key: String in batches:
		var batch: Dictionary = batches[key]
		_multimesh_node(root, "Conifers_%s" % key, batch["mesh"], batch["poses"], true)


static func _build_rocks(root: Node3D, colliders: StaticBody3D, manifest: Dictionary,
		meshes: Dictionary, terrain_data: Object) -> void:
	var index := 0
	for raw: Variant in manifest.get("rocks", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var mesh_name := str(entry.get("mesh", ""))
		if not meshes.has(mesh_name):
			continue
		var point := ValleyLayout.vec3(entry.get("position", []))
		var scale := float(entry.get("scale", 1.0))
		var ground := ValleyLayout.height_at(terrain_data, point.x, point.z)
		var instance := MeshInstance3D.new()
		instance.name = "MossyRock%02d" % index
		instance.mesh = meshes[mesh_name] as Mesh
		instance.position = Vector3(point.x, ground - 0.25 * scale, point.z)
		instance.rotation.y = deg_to_rad(float(entry.get("rotation_y_deg", 0.0)))
		instance.scale = Vector3.ONE * scale
		root.add_child(instance)
		if bool(entry.get("collider", scale >= ROCK_COLLIDER_MIN_SCALE)):
			_add_box_collider(colliders, "RockBox",
				Vector3(point.x, ground + ROCK_COLLIDER_LIFT * scale, point.z),
				ROCK_COLLIDER_SIZE * scale, deg_to_rad(float(entry.get("rotation_y_deg", 0.0))))
		index += 1


static func _build_cover(root: Node3D, manifest: Dictionary, meshes: Dictionary,
		terrain_data: Object) -> void:
	var cover: Dictionary = manifest.get("cover", {})
	var batches := {}
	for category: String in ["ferns", "grass", "moss"]:
		for raw: Variant in cover.get(category, []):
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			var mesh_name := str(entry.get("mesh", ""))
			if not meshes.has(mesh_name):
				continue
			var point := ValleyLayout.vec3(entry.get("position", []))
			var ground := ValleyLayout.height_at(terrain_data, point.x, point.z)
			var scale := float(entry.get("scale", 1.0))
			var yaw := deg_to_rad(float(entry.get("rotation_y_deg", 0.0)))
			var pose := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale),
				Vector3(point.x, ground - 0.03, point.z))
			var key := "%s_%s@%d_%d" % [category, mesh_name, int(floor(point.x / COVER_CELL)),
				int(floor(point.z / COVER_CELL))]
			if not batches.has(key):
				batches[key] = {"mesh": meshes[mesh_name] as Mesh, "poses": [] as Array[Transform3D]}
			(batches[key]["poses"] as Array[Transform3D]).append(pose)
	for key: String in batches:
		var batch: Dictionary = batches[key]
		var node := _multimesh_node(root, "Cover_%s" % key, batch["mesh"], batch["poses"], false)
		node.set_meta("cover_layer", PATCH_ALPHA_ROLE)
		node.visibility_range_end = 62.0
		node.visibility_range_end_margin = 10.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func _multimesh_node(parent: Node3D, node_name: String, mesh: Mesh,
		poses: Array, cast_shadow: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = poses.size()
	var bounds := AABB()
	var first := true
	for index in range(poses.size()):
		var pose: Transform3D = poses[index]
		multimesh.set_instance_transform(index, pose)
		var pose_box: AABB = pose * mesh.get_aabb()
		if first:
			bounds = pose_box
			first = false
		else:
			bounds = bounds.merge(pose_box)
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not first:
		instance.custom_aabb = bounds.grow(1.0)
	parent.add_child(instance)
	return instance


static func _add_box_collider(parent: StaticBody3D, node_name: String, at: Vector3,
		size: Vector3, yaw: float = 0.0) -> void:
	var collision := CollisionShape3D.new()
	collision.name = node_name
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = at
	collision.rotation.y = yaw
	parent.add_child(collision)
