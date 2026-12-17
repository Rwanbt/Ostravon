class_name ConstructionDebugOverlay
extends Node3D

## Optional F3 construction diagnostics: pivots, anchors (with normals,
## tangents and spans), logical collision boxes and the active preview box.
## Disabled by default; never alters gameplay or collision state.

const ANCHOR_COLOR := Color(1.0, 0.85, 0.25, 0.92)
const PIVOT_COLOR := Color(0.25, 0.85, 1.0, 0.95)
const COLLISION_COLOR := Color(1.0, 0.42, 0.26, 0.82)
const PREVIEW_COLOR := Color(0.35, 1.0, 0.52, 0.95)
const PIVOT_AXIS := 0.16
const ANCHOR_MARK := 0.045
const ANCHOR_NORMAL := 0.22
const ANCHOR_TANGENT := 0.14

var _anchor_mesh: ImmediateMesh
var _pivot_mesh: ImmediateMesh
var _collision_mesh: ImmediateMesh
var _preview_mesh: ImmediateMesh
var _buffers: Dictionary = {}
var _stats: Dictionary = {
	"pieces": 0,
	"anchors": 0,
	"pivots": 0,
	"collision_volumes": 0,
}


func _init() -> void:
	_pivot_mesh = _add_layer("Pivots", PIVOT_COLOR)
	_anchor_mesh = _add_layer("Anchors", ANCHOR_COLOR)
	_collision_mesh = _add_layer("CollisionVolumes", COLLISION_COLOR)
	_preview_mesh = _add_layer("PreviewVolume", PREVIEW_COLOR)
	visible = false


func _add_layer(node_name: String, color: Color) -> ImmediateMesh:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var immediate := ImmediateMesh.new()
	mesh_instance.mesh = immediate
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)
	return immediate


func rebuild(catalog: ConstructionCatalog, state: ConstructionState,
		profile_id: String, last_solution: Dictionary) -> void:
	_stats["pieces"] = 0
	_stats["anchors"] = 0
	_stats["pivots"] = 0
	_stats["collision_volumes"] = 0
	_buffers = {
		_pivot_mesh: PackedVector3Array(),
		_anchor_mesh: PackedVector3Array(),
		_collision_mesh: PackedVector3Array(),
		_preview_mesh: PackedVector3Array(),
	}
	if catalog != null and state != null:
		for piece: Dictionary in state.pieces():
			_rebuild_piece(catalog, piece)
	if catalog != null and not profile_id.is_empty() and catalog.contains(profile_id):
		_rebuild_preview(catalog.profile(profile_id), last_solution)
	for immediate: ImmediateMesh in [_pivot_mesh, _anchor_mesh, _collision_mesh, _preview_mesh]:
		_commit(immediate)


func get_stats() -> Dictionary:
	return _stats.duplicate()


func _rebuild_piece(catalog: ConstructionCatalog, piece: Dictionary) -> void:
	var profile := catalog.profile(str(piece.get("profile_id", "")))
	if profile.is_empty():
		return
	var transform_value: Transform3D = piece["transform"]
	_stats["pieces"] = int(_stats["pieces"]) + 1
	_stats["pivots"] = int(_stats["pivots"]) + 1
	_add_cross(_pivot_mesh, transform_value.origin, PIVOT_AXIS)
	for raw: Variant in profile.get("anchors", []):
		var anchor: Dictionary = raw
		var anchor_local: Vector3 = _vec3(anchor.get("position", []))
		var normal_local: Vector3 = _vec3(anchor.get("normal", [])).normalized()
		var tangent_local: Vector3 = _vec3(anchor.get("tangent", [1.0, 0.0, 0.0]))
		var anchor_world := transform_value * anchor_local
		var normal_world := (transform_value.basis * normal_local).normalized()
		var tangent_world := (transform_value.basis * tangent_local).normalized()
		_add_cross(_anchor_mesh, anchor_world, ANCHOR_MARK)
		_add_line(_anchor_mesh, anchor_world, anchor_world + normal_world * ANCHOR_NORMAL)
		_add_line(_anchor_mesh, anchor_world, anchor_world + tangent_world * ANCHOR_TANGENT)
		if anchor.has("span"):
			var raw_span: Variant = anchor["span"]
			if raw_span is Array and (raw_span as Array).size() == 2:
				var span_start := transform_value * _vec3((raw_span as Array)[0])
				var span_end := transform_value * _vec3((raw_span as Array)[1])
				_add_line(_anchor_mesh, span_start, span_end)
		_stats["anchors"] = int(_stats["anchors"]) + 1
	for box: Dictionary in ConstructionPieceFactory.collision_boxes(profile):
		_add_box_edges(_collision_mesh, transform_value, box["center"], box["size"])
		_stats["collision_volumes"] = int(_stats["collision_volumes"]) + 1


func _rebuild_preview(profile: Dictionary, last_solution: Dictionary) -> void:
	if not bool(last_solution.get("has_transform", false)):
		return
	var transform_value: Variant = last_solution.get("transform", null)
	if not transform_value is Transform3D:
		return
	var preview_transform: Transform3D = transform_value
	for box: Dictionary in ConstructionPieceFactory.collision_boxes(profile):
		_add_box_edges(_preview_mesh, preview_transform, box["center"], box["size"])
	var snap_point: Variant = last_solution.get("snap_point", null)
	if snap_point is Vector3:
		_add_cross(_preview_mesh, snap_point, ANCHOR_NORMAL * 0.7)


func _commit(immediate: ImmediateMesh) -> void:
	immediate.clear_surfaces()
	var points: PackedVector3Array = _buffers.get(immediate, PackedVector3Array())
	if points.is_empty():
		return
	immediate.surface_begin(Mesh.PRIMITIVE_LINES)
	for point: Vector3 in points:
		immediate.surface_add_vertex(point)
	immediate.surface_end()


func _add_line(immediate: ImmediateMesh, from: Vector3, to: Vector3) -> void:
	var points: PackedVector3Array = _buffers.get(immediate, PackedVector3Array())
	points.append(from)
	points.append(to)
	_buffers[immediate] = points


func _add_cross(immediate: ImmediateMesh, center: Vector3, radius: float) -> void:
	_add_line(immediate, center - Vector3.RIGHT * radius, center + Vector3.RIGHT * radius)
	_add_line(immediate, center - Vector3.UP * radius, center + Vector3.UP * radius)
	_add_line(immediate, center - Vector3.BACK * radius, center + Vector3.BACK * radius)


func _add_box_edges(immediate: ImmediateMesh, transform_value: Transform3D,
		center: Vector3, size: Vector3) -> void:
	var half := size * 0.5
	var corners: Array[Vector3] = []
	for x: float in [-half.x, half.x]:
		for y: float in [-half.y, half.y]:
			for z: float in [-half.z, half.z]:
				corners.append(transform_value * (center + Vector3(x, y, z)))
	for pair: Vector2i in [
		Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 3), Vector2i(2, 3),
		Vector2i(4, 5), Vector2i(4, 6), Vector2i(5, 7), Vector2i(6, 7),
		Vector2i(0, 4), Vector2i(1, 5), Vector2i(2, 6), Vector2i(3, 7),
	]:
		_add_line(immediate, corners[pair.x], corners[pair.y])


func _vec3(value: Variant) -> Vector3:
	if not value is Array or (value as Array).size() != 3:
		return Vector3.ZERO
	var array: Array = value
	return Vector3(float(array[0]), float(array[1]), float(array[2]))
