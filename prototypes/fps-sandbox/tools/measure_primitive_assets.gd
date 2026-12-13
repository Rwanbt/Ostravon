extends SceneTree

# Asset Factory contract probe: prints the authored bounds of the models the
# primitive loop can already reuse. Run headless before producing a replacement
# so the import contract quotes the real size, pivot and collision source.

const MODELS: Array[String] = [
	"res://assets/objects/lab_stone.glb",
	"res://assets/objects/lab_axe.glb",
	"res://assets/objects/lab_pickaxe.glb",
	"res://assets/objects/lab_wood.glb",
]


func _initialize() -> void:
	for path: String in MODELS:
		_report(path)
	quit(0)


func _report(path: String) -> void:
	if not ResourceLoader.exists(path):
		print("%s | missing" % path)
		return
	var scene := load(path) as PackedScene
	if scene == null:
		print("%s | not a scene" % path)
		return
	var instance := scene.instantiate() as Node3D
	var box := _bounds(instance, Transform3D.IDENTITY)
	var size := box.size
	print("%s | size=%.3f,%.3f,%.3f m | centre=%.3f,%.3f,%.3f | meshes=%d" % [
		path, size.x, size.y, size.z, box.get_center().x, box.get_center().y,
		box.get_center().z, _mesh_count(instance)])
	instance.free()


func _bounds(node: Node, parent: Transform3D) -> AABB:
	var transform := parent
	if node is Node3D:
		transform = parent * (node as Node3D).transform
	var box := AABB()
	var first := true
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = transform * (node as MeshInstance3D).mesh.get_aabb()
		first = false
	for child: Node in node.get_children():
		var child_box := _bounds(child, transform)
		if child_box.size == Vector3.ZERO:
			continue
		box = child_box if first else box.merge(child_box)
		first = false
	return box


func _mesh_count(node: Node) -> int:
	var count := 1 if node is MeshInstance3D else 0
	for child: Node in node.get_children():
		count += _mesh_count(child)
	return count
