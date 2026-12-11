extends RefCounted
## Cohesive Animation Lab reference-grid construction and visibility.
## Owns only the visual grid; it never touches poses, retargeting or publication.

const GRID_HALF_EXTENT_METRES := 4
const GRID_LINE_COLOR := Color(0.63, 0.70, 0.78, 0.30)
const GRID_AXIS_X_COLOR := Color(0.82, 0.42, 0.36, 0.68)
const GRID_AXIS_Z_COLOR := Color(0.40, 0.56, 0.84, 0.68)

var node: Node3D


func setup(stage: Node3D, initially_visible: bool) -> void:
	if node != null:
		return
	node = _build_reference_grid()
	stage.add_child(node)
	node.visible = initially_visible


func set_enabled(enabled: bool) -> void:
	if is_instance_valid(node):
		node.visible = enabled


func visible() -> bool:
	return is_instance_valid(node) and node.visible


func _build_reference_grid() -> Node3D:
	var reference := Node3D.new()
	reference.name = "ReferenceGrid"
	var lines := MeshInstance3D.new()
	lines.name = "GridLines"
	lines.mesh = _build_grid_lines()
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reference.add_child(lines)
	return reference


func _build_grid_lines() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var extent := float(GRID_HALF_EXTENT_METRES)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for offset: int in range(-GRID_HALF_EXTENT_METRES, GRID_HALF_EXTENT_METRES + 1):
		var position := float(offset)
		var along_z := GRID_AXIS_Z_COLOR if offset == 0 else GRID_LINE_COLOR
		_append_line(mesh, Vector3(position, 0, -extent), Vector3(position, 0, extent), along_z)
		var along_x := GRID_AXIS_X_COLOR if offset == 0 else GRID_LINE_COLOR
		_append_line(mesh, Vector3(-extent, 0, position), Vector3(extent, 0, position), along_x)
	mesh.surface_end()
	return mesh


func _append_line(mesh: ImmediateMesh, from: Vector3, to: Vector3, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(from)
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(to)
