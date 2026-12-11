extends RefCounted
## Candidate geometry is never written to the document until explicit apply.
const FiberMesh = preload("res://systems/character/groom/rendering/fiber_preview_mesh.gd")
const COLORS: Array[Color] = [Color("#64d8f3"),Color("#f5a85c"),Color("#d6a5ff")]
var nodes: Array[MeshInstance3D] = []
var changes: Dictionary = {}
var source_snapshot: String = ""
var bundles: Array = []
var _hidden: Array[MeshInstance3D] = []
var _bounds: AABB
var _backend: RefCounted


func clear() -> void:
	for node: MeshInstance3D in nodes:
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	nodes.clear()
	for original: MeshInstance3D in _hidden:
		if is_instance_valid(original):
			original.show()
	_hidden.clear()
	if _backend!=null:
		_backend.set_accessories_suppressed(false)
		_backend = null
	changes.clear()
	source_snapshot = ""
	bundles.clear()


func show_candidate(backend: RefCounted, result: Dictionary, sections: Array, snapshot: String) -> bool:
	clear()
	if result.is_empty() or (sections.is_empty() or sections.size()>3):
		return false
	var posed: Dictionary = {}
	for section: Array in sections:
		for id: int in section:
			if not result.changes.has(id):
				return false
			posed[id] = backend.follicle_frame(id)*result.changes[id]
	if not _show_sections(backend,posed,sections):
		return false
	changes = result.changes.duplicate(true)
	bundles = sections.duplicate(true)
	source_snapshot = snapshot
	return true


func show_committed(backend: RefCounted, sections: Array) -> bool:
	clear()
	return _show_sections(backend,backend.posed_curves,sections)


func _show_sections(backend: RefCounted, posed: Dictionary, sections: Array) -> bool:
	if (sections.is_empty() or sections.size()>3):
		return false
	var initialized: bool = false
	for index: int in sections.size():
		var curves: Dictionary[int,PackedVector3Array] = {}
		for id: int in sections[index]:
			if not posed.has(id):
				clear()
				return false
			var points: PackedVector3Array = posed[id]
			curves[id] = points
			for point: Vector3 in points:
				if not initialized:
					_bounds = AABB(point,Vector3.ZERO)
					initialized = true
				else:
					_bounds = _bounds.expand(point)
		var mesh_data: Dictionary = FiberMesh.build(curves,8,0.00015,4.0)
		if mesh_data.is_empty() or mesh_data.skipped_roots!=0 or mesh_data.fibers!=curves.size()*8:
			clear()
			return false
		_add_mesh(backend,mesh_data.mesh,index)
	for original: MeshInstance3D in [backend.node,backend.fiber_node]:
		if is_instance_valid(original) and original.visible:
			_hidden.append(original)
			original.hide()
	_backend = backend
	backend.set_accessories_suppressed(true)
	return true


func _add_mesh(backend: RefCounted, mesh: ArrayMesh, index: int) -> void:
	var node := MeshInstance3D.new()
	node.name = "BundleBraidPreview%d"%index
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = COLORS[index]
	node.material_override = material
	backend.body.add_child(node)
	nodes.append(node)


func frame(backend: RefCounted, preview: RefCounted) -> void:
	if nodes.is_empty():
		return
	preview.view("Back")
	preview.frame(backend.body.to_global(_bounds.get_center()),maxf(0.25,_bounds.size.length()*1.8))
