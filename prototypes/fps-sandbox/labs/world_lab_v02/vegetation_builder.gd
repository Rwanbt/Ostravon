extends RefCounted

# Runtime vegetation. The placement manifest owns positions; this file only
# turns them into MultiMeshes.
#
# Why runtime: a MultiMesh stores its instance transforms in a buffer that the
# packed scene did not persist, so a scene-built forest reloaded as identity
# transforms and vanished. Building it from the manifest at load is both correct
# and cheap (a few hundred transforms).

const PINE_SCENES: Array[String] = [
	"res://assets/environment/forestry/ostravon-pine-intact.glb",
	"res://assets/environment/forestry/ostravon-pine-variant-a.glb",
	"res://assets/environment/forestry/ostravon-pine-variant-b.glb",
]
const SINGLE_SCENES := {
	"stone": "res://assets/objects/ostravon-rock-variant-a.glb",
	"log": "res://assets/environment/forestry/ostravon-pine-log.glb",
	"stump": "res://assets/environment/forestry/ostravon-pine-stump.glb",
}

## The whole map is one culling volume: without it a MultiMesh is treated as a
## zero-size box and never drawn.
const MAP_AABB := AABB(Vector3(-270.0, -60.0, -270.0), Vector3(540.0, 170.0, 540.0))
# VS01 decorative layer: the 338 far manifest pines become card conifers built
# from the CC0 Poly Haven twig atlas; harvestable trees never pass through here.
const VS01_CONIFERS_PATH := "res://assets/environment/vs01/trees/conifers.glb"
const VS01_SPAWN_XZ := Vector2(0.0, 12.0)
const VS01_CARD_SCALE := 0.62
const VS01_NEAR_LOD_DISTANCE := 48.0

var _cache: Dictionary = {}
var _conifer_meshes: Dictionary = {}


func populate(parent: Node3D, placements: Array, tiled := false) -> int:
	var created := 0
	var remaining := placements
	if tiled:
		var pines: Array = []
		remaining = []
		for placement: Dictionary in placements:
			if str(placement.get("kind", "")) == "pine":
				pines.append(placement)
			else:
				remaining.append(placement)
		created += _populate_vs01_pines(parent, pines)
	var groups := _group(remaining, tiled)
	for key: String in groups:
		var group: Dictionary = groups[key]
		var scene := _scene_for(key, int(group["variant"]))
		if scene == null:
			continue
		created += _multimesh_group(parent, key, scene, group["placements"], tiled)
	return created


func _load_conifer_meshes() -> void:
	if not _conifer_meshes.is_empty():
		return
	var packed := load(VS01_CONIFERS_PATH) as PackedScene
	if packed == null:
		push_error("VS01 missing card conifer pack")
		return
	var scene := packed.instantiate()
	var tuned: Dictionary = {}
	for child: Node in scene.get_children():
		if not child is MeshInstance3D or (child as MeshInstance3D).mesh == null:
			continue
		var mesh := (child as MeshInstance3D).mesh as Mesh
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
		_conifer_meshes[str(child.name)] = mesh
	scene.free()


func _populate_vs01_pines(parent: Node3D, pines: Array) -> int:
	_load_conifer_meshes()
	if _conifer_meshes.is_empty():
		return 0
	var groups := {}
	for placement: Dictionary in pines:
		var point: Array = placement["position"]
		var variant := clampi(int(placement.get("variant", 0)), 0, 2)
		var letter: String = ["a", "b", "c"][variant]
		var distance := Vector2(float(point[0]), float(point[2])).distance_to(VS01_SPAWN_XZ)
		var lod := "lod0" if distance < VS01_NEAR_LOD_DISTANCE else "lod1"
		var mesh_name := "fircard_%s_%s" % [letter, lod]
		if not _conifer_meshes.has(mesh_name):
			continue
		var cell := Vector2i(floori(float(point[0]) / 64.0), floori(float(point[2]) / 64.0))
		var key := "%d_%d_%d_%s" % [variant, cell.x, cell.y, lod]
		if not groups.has(key):
			groups[key] = {"mesh": mesh_name, "placements": []}
		(groups[key]["placements"] as Array).append(placement)
	var created := 0
	for key: String in groups:
		var group: Dictionary = groups[key]
		var mesh := _conifer_meshes[str(group["mesh"])] as Mesh
		var placements: Array = group["placements"]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = placements.size()
		var bounds := AABB()
		for slot in placements.size():
			var pose := _card_pine_transform(placements[slot])
			batch.set_instance_transform(slot, pose)
			var box := pose * mesh.get_aabb()
			bounds = box if slot == 0 else bounds.merge(box)
		var instance := MultiMeshInstance3D.new()
		instance.name = "pine_%s_tree" % key
		instance.multimesh = batch
		instance.custom_aabb = bounds.grow(0.8)
		instance.extra_cull_margin = 0.5
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(instance)
		created += 1
	return created


func _card_pine_transform(placement: Dictionary) -> Transform3D:
	var point: Array = placement["position"]
	var yaw := deg_to_rad(float(placement["rotation_y_deg"]))
	var scale := VS01_CARD_SCALE * float(placement["scale"])
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * scale)
	return Transform3D(basis, Vector3(float(point[0]), float(point[1]) - 0.05, float(point[2])))


func _group(placements: Array, tiled := false) -> Dictionary:
	var groups := {}
	for placement: Dictionary in placements:
		var kind := str(placement.get("kind", ""))
		if kind == "deposit" or kind == "timber" or kind == "":
			continue
		var variant := int(placement.get("variant", 0)) if kind == "pine" else 0
		var key := "%s_%d" % [kind, variant]
		if tiled and kind == "pine":
			var point: Array = placement["position"]
			key += "_%d_%d" % [floori(float(point[0])/64.0), floori(float(point[2])/64.0)]
		if not groups.has(key):
			groups[key] = {"variant": variant, "placements": []}
		(groups[key]["placements"] as Array).append(placement)
	return groups


func _scene_for(key: String, variant: int) -> PackedScene:
	var kind := key.split("_")[0]
	var path := PINE_SCENES[clampi(variant, 0, 2)] if kind == "pine" \
		else str(SINGLE_SCENES.get(kind, ""))
	if path.is_empty():
		return null
	return load(path) as PackedScene


func _multimesh_group(parent: Node3D, key: String, scene: PackedScene,
		placements: Array, tiled := false) -> int:
	var parts: Array[Dictionary] = []
	var source := scene.instantiate()
	_collect_parts(source, Transform3D.IDENTITY, parts)
	source.free()
	var created := 0
	for part: Dictionary in parts:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = part["mesh"]
		multimesh.instance_count = placements.size()
		var relative: Transform3D = part["transform"]
		var bounds := AABB()
		for slot in placements.size():
			var pose := _transform_of(placements[slot]) * relative
			multimesh.set_instance_transform(slot, pose)
			if tiled:
				var box := pose * multimesh.mesh.get_aabb()
				bounds = box if slot == 0 else bounds.merge(box)
		multimesh.custom_aabb = bounds.grow(0.5) if tiled else MAP_AABB
		var instance := MultiMeshInstance3D.new()
		instance.name = "%s_%s" % [key, part["name"]]
		instance.multimesh = multimesh
		instance.material_override = part["material"]
		parent.add_child(instance)
		created += 1
	return created


func _collect_parts(node: Node, transform: Transform3D,
		output: Array[Dictionary]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		output.append({
			"mesh": (node as MeshInstance3D).mesh,
			"transform": transform,
			"material": (node as MeshInstance3D).material_override,
			"name": str(node.name).replace(" ", "_"),
		})
	for child: Node in node.get_children():
		var child_transform := transform
		if child is Node3D:
			child_transform = transform * (child as Node3D).transform
		_collect_parts(child, child_transform, output)


func _transform_of(placement: Dictionary) -> Transform3D:
	var position: Array = placement["position"]
	var basis := Basis(Vector3.UP, deg_to_rad(float(placement["rotation_y_deg"])))
	basis = basis.scaled(Vector3.ONE * float(placement["scale"]))
	return Transform3D(basis, Vector3(float(position[0]), float(position[1]),
		float(position[2])))
