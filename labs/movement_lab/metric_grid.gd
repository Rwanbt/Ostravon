@tool
extends Node3D

const MAJOR_LINE_INTERVAL_METERS: int = 10
const MINOR_LINE_COLOR: Color = Color(0.065, 0.09, 0.115)
const MAJOR_LINE_COLOR: Color = Color(0.15, 0.19, 0.23)

@export_range(1, 200) var half_extent_meters: int = 50:
	set(value):
		half_extent_meters = value
		if is_node_ready():
			_rebuild()

var _grid_display: MeshInstance3D


func _ready() -> void:
	_grid_display = MeshInstance3D.new()
	_grid_display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grid_display, false, Node.INTERNAL_MODE_BACK)
	_rebuild()


func _rebuild() -> void:
	var line_material := StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.vertex_color_use_as_albedo = true
	var grid := ImmediateMesh.new()
	grid.surface_begin(Mesh.PRIMITIVE_LINES, line_material)

	for meter in range(-half_extent_meters, half_extent_meters + 1):
		var line_color := MINOR_LINE_COLOR
		if meter % MAJOR_LINE_INTERVAL_METERS == 0:
			line_color = MAJOR_LINE_COLOR
		_add_line(grid, Vector3(meter, 0, -half_extent_meters),
			Vector3(meter, 0, half_extent_meters), line_color)
		_add_line(grid, Vector3(-half_extent_meters, 0, meter),
			Vector3(half_extent_meters, 0, meter), line_color)

	grid.surface_end()
	_grid_display.mesh = grid


func _add_line(grid: ImmediateMesh, start: Vector3, end: Vector3, color: Color) -> void:
	grid.surface_set_color(color)
	grid.surface_add_vertex(start)
	grid.surface_set_color(color)
	grid.surface_add_vertex(end)
