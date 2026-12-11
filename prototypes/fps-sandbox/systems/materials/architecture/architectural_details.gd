extends RefCounted
## Local wall contract: +Z face at z=0; windows at x=±2, y=1.65.
## Visual details only; the owning wall retains collision and surface identity.

const SHADER := preload("res://systems/materials/architecture/architectural_trim.gdshader")
const ALBEDO := preload("res://assets/materials/architecture/trim_albedo.png")
const NORMAL := preload("res://assets/materials/architecture/trim_normal.png")
const ORM := preload("res://assets/materials/architecture/trim_orm.png")
const RUNOFF := preload("res://assets/materials/architecture/runoff_albedo.png")
const WINDOW_CENTERS := [-2.0, 2.0]
const WINDOW_Y := 1.65
const WINDOW_SIZE := Vector2(1.2, 1.2)
const TRIM_WIDTH := 1.42
const ROW_HEIGHT := 256.0
const ATLAS_HEIGHT := 512.0
const PADDING := 64.0

static func decorate(parent: Node3D) -> Node3D:
	var existing := parent.get_node_or_null("ArchitecturalDetails") as Node3D
	if existing != null:
		return existing
	var details := Node3D.new()
	details.name = "ArchitecturalDetails"
	parent.add_child(details)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("trim_albedo", ALBEDO)
	material.set_shader_parameter("trim_normal", NORMAL)
	material.set_shader_parameter("trim_orm", ORM)
	var sill := PackedVector2Array([Vector2(-0.09, -0.015), Vector2(-0.09, 0.12),
		Vector2(-0.06, 0.14), Vector2(-0.005, 0.14), Vector2(0.0, -0.015)])
	var lintel := PackedVector2Array([Vector2(0.0, -0.015), Vector2(0.0, 0.055),
		Vector2(0.025, 0.075), Vector2(0.13, 0.075), Vector2(0.15, 0.045),
		Vector2(0.15, -0.015)])
	for center: float in WINDOW_CENTERS:
		var bottom := WINDOW_Y - WINDOW_SIZE.y * 0.5
		var top := WINDOW_Y + WINDOW_SIZE.y * 0.5
		_add_trim(details, material, sill, center, bottom, 0)
		_add_trim(details, material, lintel, center, top, 1)
		_add_runoff(details, center, bottom - 0.10)
	return details

static func _add_trim(parent: Node3D, material: ShaderMaterial, profile: PackedVector2Array,
		center: float, y: float, row: int) -> void:
	var instance := MeshInstance3D.new()
	instance.name = "%s%s" % ["Sill" if row == 0 else "Lintel", "Left" if center < 0 else "Right"]
	instance.mesh = trim_mesh(profile, center - TRIM_WIDTH * 0.5, TRIM_WIDTH, row)
	instance.material_override = material
	instance.position = Vector3(center, y, 0)
	parent.add_child(instance)

## Cross section uses (Y, Z) clockwise when viewed from +X; U tracks wall X in meters.
static func trim_mesh(profile: PackedVector2Array, start_u: float, width: float, row: int) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var perimeter := 0.0
	for i: int in profile.size():
		perimeter += profile[i].distance_to(profile[(i + 1) % profile.size()])
	var distance := 0.0
	for i: int in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		var edge := b - a
		var normal := Vector3(0, -edge.y, edge.x).normalized()
		var va := atlas_v(row, distance / perimeter)
		distance += edge.length()
		var vb := atlas_v(row, distance / perimeter)
		var left := -width * 0.5
		var right := width * 0.5
		var uv_a := Vector2(start_u, va)
		var uv_b := Vector2(start_u + width, va)
		var uv_c := Vector2(start_u + width, vb)
		var uv_d := Vector2(start_u, vb)
		var pa := Vector3(left, a.x, a.y)
		var pb := Vector3(right, a.x, a.y)
		var pc := Vector3(right, b.x, b.y)
		var pd := Vector3(left, b.x, b.y)
		_vertex(surface, pa, uv_a, normal)
		_vertex(surface, pc, uv_c, normal)
		_vertex(surface, pb, uv_b, normal)
		_vertex(surface, pa, uv_a, normal)
		_vertex(surface, pd, uv_d, normal)
		_vertex(surface, pc, uv_c, normal)
	_add_caps(surface, profile, width, row, start_u)
	surface.generate_tangents()
	return surface.commit()

static func atlas_v(row: int, fraction: float) -> float:
	return (row * ROW_HEIGHT + PADDING + 0.5 + clampf(fraction, 0, 1) * (ROW_HEIGHT - 2 * PADDING - 1.0)) / ATLAS_HEIGHT

static func _vertex(surface: SurfaceTool, point: Vector3, uv: Vector2, normal: Vector3) -> void:
	surface.set_normal(normal)
	surface.set_uv(uv)
	surface.add_vertex(point)

static func _add_caps(surface: SurfaceTool, profile: PackedVector2Array, width: float,
		row: int, start_u: float) -> void:
	var low := profile[0].x
	var high := low
	for point: Vector2 in profile:
		low = minf(low, point.x)
		high = maxf(high, point.x)
	for side: int in [-1, 1]:
		var normal := Vector3(float(side), 0, 0)
		for index: int in range(1, profile.size() - 1):
			var corners := [0, index, index + 1] if side > 0 else [0, index + 1, index]
			for corner: int in corners:
				var p := profile[corner]
				var uv := Vector2(start_u + p.y, atlas_v(row, inverse_lerp(low, high, p.x)))
				_vertex(surface, Vector3(side * width * 0.5, p.x, p.y), uv, normal)

static func _add_runoff(parent: Node3D, center: float, top: float) -> void:
	var decal := Decal.new()
	decal.name = "RunoffLeft" if center < 0 else "RunoffRight"
	decal.texture_albedo = RUNOFF
	decal.size = Vector3(1.08, 0.04, 0.70)
	decal.position = Vector3(center, top - decal.size.z * 0.5, 0.006)
	# Local +Y faces the wall's outward normal; -Y projects into the wall.
	decal.rotation.x = PI * 0.5
	decal.normal_fade = 0.85
	decal.upper_fade = 0.15
	decal.lower_fade = 0.15
	parent.add_child(decal)
