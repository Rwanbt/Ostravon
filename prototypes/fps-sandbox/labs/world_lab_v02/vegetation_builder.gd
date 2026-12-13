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

var _cache: Dictionary = {}


func populate(parent: Node3D, placements: Array) -> int:
	var groups := _group(placements)
	var created := 0
	for key: String in groups:
		var group: Dictionary = groups[key]
		var scene := _scene_for(key, int(group["variant"]))
		if scene == null:
			continue
		created += _multimesh_group(parent, key, scene, group["placements"])
	return created


func _group(placements: Array) -> Dictionary:
	var groups := {}
	for placement: Dictionary in placements:
		var kind := str(placement.get("kind", ""))
		if kind == "deposit" or kind == "timber" or kind == "":
			continue
		var variant := int(placement.get("variant", 0)) if kind == "pine" else 0
		var key := "%s_%d" % [kind, variant]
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
		placements: Array) -> int:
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
		for slot in placements.size():
			multimesh.set_instance_transform(slot,
				_transform_of(placements[slot]) * relative)
		multimesh.custom_aabb = MAP_AABB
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
