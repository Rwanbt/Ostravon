extends RefCounted
## Diagnostic lines only, no skin material, hair cards or collision claims.
const Guide=preload("res://systems/character/groom/curves/guide_curve.gd")
const STRIDE: int=4
var _curves: Array[Guide]=[]
var node: MeshInstance3D

func bind(body: MeshInstance3D) -> void:
	node=MeshInstance3D.new()
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=Color("#e9b468")
	node.material_override=material
	body.add_child(node)
	node.hide()

func reset(fitted: Dictionary,length: float) -> bool:
	var result: Array[Guide]=[]
	for index: int in range(0,fitted.positions.size(),STRIDE):
		var guide:=Guide.new()
		var points: PackedVector3Array=Guide.natural(fitted.positions[index],fitted.normals[index],length,24)
		if not guide.initialize(points):
			return false
		result.append(guide)
	_curves=result
	_rebuild()
	return true

func comb(direction: Vector3) -> bool:
	for guide: Guide in _curves:
		if not guide.comb(direction,0.8,0.0):
			return false
	_rebuild()
	return true

func count() -> int:
	return _curves.size()

func _rebuild() -> void:
	var geometry:=ImmediateMesh.new()
	if not _curves.is_empty():
		geometry.surface_begin(Mesh.PRIMITIVE_LINES)
		for guide: Guide in _curves:
			for index: int in range(1,guide.points.size()):
				geometry.surface_add_vertex(guide.points[index-1])
				geometry.surface_add_vertex(guide.points[index])
		geometry.surface_end()
	node.mesh=geometry
