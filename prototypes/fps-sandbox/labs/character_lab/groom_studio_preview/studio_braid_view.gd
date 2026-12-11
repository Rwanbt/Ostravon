extends RefCounted
## Enlarged coloured guide tubes are explicitly diagnostic, not hair fibres.
const FiberMesh = preload("res://systems/character/groom/rendering/fiber_preview_mesh.gd")
const COLORS: Array[Color] = [Color("#64d8f3"),Color("#f5a85c"),Color("#d6a5ff")]
var nodes: Array[MeshInstance3D] = []
var ids: Array[int] = []

func clear() -> void:
	for node: MeshInstance3D in nodes:
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	nodes.clear()

func update(backend: RefCounted) -> void:
	clear()
	if ids.size()!=3 or backend.simulating():
		return
	for index: int in ids.size():
		var id: int = ids[index]
		if not backend.posed_curves.has(id):
			clear()
			return
		var curve: Dictionary[int,PackedVector3Array] = {id:backend.posed_curves[id]}
		var result: Dictionary = FiberMesh.build(curve,1,0.00015,4.0)
		if result.is_empty() or result.fibers!=1:
			clear()
			return
		var mesh := MeshInstance3D.new()
		mesh.name = "BraidDiagnostic%d"%index
		mesh.mesh = result.mesh
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = COLORS[index]
		mesh.material_override = material
		backend.body.add_child(mesh)
		nodes.append(mesh)

func frame_selection(backend: RefCounted, preview: RefCounted) -> void:
	if ids.size()!=3 or nodes.size()!=3:
		return
	var bounds := AABB(backend.posed_curves[ids[0]][0],Vector3.ZERO)
	for id: int in ids:
		for point: Vector3 in backend.posed_curves[id]:
			bounds = bounds.expand(point)
	preview.view("Back")
	preview.frame(backend.body.to_global(bounds.get_center()),maxf(0.25,bounds.size.length()*1.8))
