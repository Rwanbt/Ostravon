extends RefCounted

const ROW_SPACING := 0.032
## Rows are refined near the cut band: follows the trunk's own chop zone.
var _dense_height := TrunkDamageGrid.TRUNK_TOP + 0.22
const SEAM_OFFSET := 0.085

var _heights: Array[float] = []
var _rings: Array[PackedVector3Array] = []
var _bark: ShaderMaterial
var _end_grain: Material


# Surface indices come from the tree contract: a variant may order its
# materials differently, and positional guesses would paint the cut wrong.
func _init(source: Mesh, fresh_grain: Material, bark_index: int = 0, end_index: int = 1) -> void:
	var rows := {}
	var vertices: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for vertex in vertices:
		if not rows.has(vertex.y):
			rows[vertex.y] = {}
		rows[vertex.y][vertex] = true
	_heights.assign(rows.keys())
	_heights.sort()
	for height in _heights:
		var row: Array = rows[height].keys()
		var center := _average(row)
		row.sort_custom(func(a: Vector3, b: Vector3) -> bool:
			return _angle(a - center) < _angle(b - center))
		_rings.append(PackedVector3Array(row))
	var bark := source.surface_get_material(bark_index) as StandardMaterial3D
	var grain := fresh_grain as StandardMaterial3D
	_end_grain = source.surface_get_material(end_index)
	_bark = ShaderMaterial.new()
	_bark.shader = preload("res://systems/harvesting/timber_surface.gdshader")
	_bark.set_shader_parameter("bark", bark.albedo_texture)
	_bark.set_shader_parameter("bark_normal", bark.normal_texture)
	_bark.set_shader_parameter("grain", grain.albedo_texture)


func _average(row: Array) -> Vector3:
	var center := Vector3.ZERO
	for point: Vector3 in row:
		center += point
	return center / row.size()


func _angle(direction: Vector3) -> float:
	return fposmod(atan2(direction.z, direction.x) + SEAM_OFFSET, TAU)


func top() -> float:
	return _heights.back()


## Structure of the source trunk, checked against the contract before any cut:
## a different ring layout would make the rebuilt meshes meaningless.
func topology() -> Dictionary:
	var sectors := 0
	var uniform := true
	for row in _rings:
		if sectors == 0:
			sectors = row.size()
		elif row.size() != sectors:
			uniform = false
	return {"rings": _heights.size(), "sectors": sectors, "uniform": uniform}


func ring(height: float) -> PackedVector3Array:
	var upper := clampi(_heights.bsearch(height), 1, _heights.size() - 1)
	var weight := inverse_lerp(_heights[upper - 1], _heights[upper], height)
	var result := _rings[upper - 1].duplicate()
	for sector in result.size():
		result[sector] = result[sector].lerp(_rings[upper][sector], weight)
	return result


func center(height: float) -> Vector3:
	return _average(Array(ring(height)))


## Real bark distance from the trunk axis at that height: the aim tolerance
## follows the actual profile instead of a single shipped radius.
func bark_radius(height: float) -> float:
	var row := ring(clampf(height, _heights.front(), _heights.back()))
	var middle := _average(Array(row))
	var radius := 0.0
	for point in row:
		radius = maxf(radius, Vector2(point.x - middle.x, point.z - middle.z).length())
	return radius


func build(bottom: float, limit: float, origin: Vector3, grid: TrunkDamageGrid) -> ArrayMesh:
	_dense_height = grid.top + 0.22
	var heights := PackedFloat32Array([bottom])
	for height in _heights:
		if height > bottom + 0.0001 and height < limit - 0.0001:
			heights.append(height)
	heights.append(limit)
	var points: Array[PackedVector3Array] = []
	var exposure: Array[PackedFloat32Array] = []
	var wounds := _wounds(grid)
	for index in range(heights.size() - 1):
		var height := heights[index]
		var span := heights[index + 1] - height
		var steps := ceili(span / ROW_SPACING) if height < _dense_height and not wounds.is_empty() else 1
		for step in steps:
			_add_row(height + span * step / steps, wounds, points, exposure)
	_add_row(limit, wounds, points, exposure)
	var mesh := ArrayMesh.new()
	_add_side(mesh, points, exposure, origin)
	_add_caps(mesh, points.front(), points.back(), origin)
	return mesh


func _wounds(grid: TrunkDamageGrid) -> Array[Vector4]:
	var wounds: Array[Vector4] = []
	for cell in grid.cell_count():
		var damage := grid.damage(cell)
		if damage == 0.0:
			continue
		var point := grid.point(cell)
		var offset := point - center(point.y)
		wounds.append(Vector4(_angle(offset), point.y, damage, 0.0))
	return wounds


func _add_row(height: float, wounds: Array[Vector4], points: Array[PackedVector3Array],
		exposure: Array[PackedFloat32Array]) -> void:
	var row := ring(height)
	var center_point := _average(Array(row))
	var colors := PackedFloat32Array()
	colors.resize(row.size())
	for sector in row.size():
		var radial := row[sector] - center_point
		var depth := _depth(_angle(radial), height, wounds)
		row[sector] -= radial * depth
		colors[sector] = depth
	points.append(row)
	exposure.append(colors)


func _depth(angle: float, height: float, wounds: Array[Vector4]) -> float:
	var depth := 0.0
	for wound in wounds:
		var arc := absf(wrapf(angle - wound.x, -PI, PI)) / (0.70 + 0.075 * wound.z)
		var vertical := absf(height - wound.y) / (0.093 + 0.019 * wound.z)
		var opening := maxf(0.0, 1.0 - vertical - arc * arc)
		depth += opening * (0.27 + 0.15 * wound.z)
	return minf(depth, 0.84)


func _add_side(mesh: ArrayMesh, rows: Array[PackedVector3Array],
		exposure: Array[PackedFloat32Array], origin: Vector3) -> void:
	var sectors := rows[0].size()
	var stride := sectors + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	indices.resize((rows.size() - 1) * sectors * 6)
	for row in rows.size():
		for column in stride:
			var sector := column % sectors
			var point := rows[row][sector]
			var tangent := rows[row][(sector + 1) % sectors] - rows[row][wrapi(sector - 1, 0, sectors)]
			var vertical := rows[mini(row + 1, rows.size() - 1)][sector] - rows[maxi(0, row - 1)][sector]
			vertices.append(point - origin)
			normals.append(vertical.cross(tangent).normalized())
			uv.append(Vector2(float(column) / sectors, point.y / 1.2))
			colors.append(Color(exposure[row][sector], 0, 0))
			if row + 1 < rows.size() and column < sectors:
				var a := row * stride + column
				var b := a + stride
				var face := (row * sectors + column) * 6
				indices[face] = a
				indices[face + 1] = a + 1
				indices[face + 2] = b
				indices[face + 3] = a + 1
				indices[face + 4] = b + 1
				indices[face + 5] = b
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _bark)


func _add_caps(mesh: ArrayMesh, bottom: PackedVector3Array, limit: PackedVector3Array, origin: Vector3) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_end_grain)
	_add_cap(surface, bottom, origin, false)
	_add_cap(surface, limit, origin, true)
	surface.commit(mesh)


func _add_cap(surface: SurfaceTool, row: PackedVector3Array, origin: Vector3, upper: bool) -> void:
	var center_point := _average(Array(row))
	var radius := 0.0
	for point in row:
		radius = maxf(radius, point.distance_to(center_point))
	surface.set_normal(Vector3.UP if upper else Vector3.DOWN)
	for sector in row.size():
		var a := row[sector]
		var b := row[(sector + 1) % row.size()]
		for point: Vector3 in [center_point, a if upper else b, b if upper else a]:
			var position := (point - center_point) / (2.0 * radius)
			surface.set_uv(Vector2(0.5 + position.x, 0.5 + position.z))
			surface.add_vertex(point - origin)
