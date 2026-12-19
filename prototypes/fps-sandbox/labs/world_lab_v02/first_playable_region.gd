extends RefCounted

const RELAY_STEEL_COLOR := Color("1f2b2f")
const RELAY_BEACON_COLOR := Color("ff9a3c")

# World XZ offsets from Spawn, in metres. Only used by the solo adapter.
const POINTS := {
	"branch": [Vector2(2.6, 1.1), Vector2(4.8, 6.7), Vector2(11.9, 8.6), Vector2(14.1, 17.8)],
	"fiber": [Vector2(1.7, 4.1), Vector2(3.0, 6.9), Vector2(6.7, 11.1),
		Vector2(9.1, 15.6), Vector2(15.7, 12.8), Vector2(18.9, 22.4)],
	"stone": [Vector2(7.5, 5.3), Vector2(8.7, 5.1), Vector2(9.4, 6.4),
		Vector2(11.6, 7.1), Vector2(8.6, 12.6), Vector2(9.5, 13.6),
		Vector2(12.1, 15.8), Vector2(14.7, 11.6), Vector2(16.6, 11.8),
		Vector2(18.3, 14.2), Vector2(20.3, 14.9), Vector2(17.4, 20.7),
		Vector2(19.8, 21.3), Vector2(21.3, 21.6)],
	"bush": [Vector2(5.8, 2.4), Vector2(4.7, 9.5), Vector2(13.6, 9.4),
		Vector2(10.3, 16.8), Vector2(16.8, 22.4)]
}


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--legacy-opening")


static func dress(refuge: Node3D, resources: Node, plants: Node) -> void:
	var scope: Node = refuge.get_parent()
	if scope == null:
		scope = refuge
	for label: Node in scope.find_children("*", "Label3D", true, false):
		(label as Label3D).hide()
	for group: Node in [resources, plants]:
		for label: Node in group.find_children("*", "Label3D", true, false):
			(label as Label3D).hide()
	var relay := Node3D.new()
	relay.name = "RidgeRelay"
	refuge.add_child(relay)
	# Roof top sits at local y 2.95: seat the legs on it instead of inside it.
	relay.position = Vector3(0, 2.96, 0)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = RELAY_STEEL_COLOR
	steel.roughness = 0.78
	steel.metallic_specular = 0.25
	var amber := StandardMaterial3D.new()
	amber.albedo_color = RELAY_BEACON_COLOR
	amber.emission_enabled = true
	amber.emission = Color("ff8a2a")
	amber.emission_energy_multiplier = 3.0
	for i in range(3):
		var leg := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0)
		_beam(relay, leg * 1.32, leg * 0.14 + Vector3.UP * 6.3, 0.18, steel)
	_beam(relay, Vector3.UP * 5.9, Vector3.UP * 9.3, 0.26, steel)
	var side := Vector3(-0.6, 0, 0.8)
	for level: float in [4.1, 5.2, 6.3]:
		var center := Vector3.UP * level
		var arm := side * (4.1 - level * 0.4)
		_beam(relay, center - arm, center + arm, 0.18, steel)
	_beam(relay, Vector3.UP * 7.15, Vector3.UP * 8.3, 0.68, amber)


static func _beam(parent: Node3D, a: Vector3, b: Vector3, width: float,
		material: Material) -> void:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, a.distance_to(b), width)
	box.material = material
	part.mesh = box
	part.position = (a + b) * 0.5
	part.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	parent.add_child(part)


# One batch of short tapered blades. Never add colliders or cover a collectible.
static func verge(parent: Node3D, origin: Vector3, height: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 190512
	var grass := SurfaceTool.new()
	grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(10):
		var direction := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var base := direction * rng.randf_range(0.02, 0.18)
		var width := direction.cross(Vector3.UP) * 0.022
		var tip := base + direction * 0.10 + Vector3.UP * rng.randf_range(0.13, 0.30)
		var dry := float((i * 7) % 5) / 4.0
		var base_color := Color("1b2114").lerp(Color("242016"), dry * 0.35)
		var tip_color := Color("3f3e26").lerp(Color("2f3d22"), 0.35 + dry * 0.45)
		var uv_origin := Vector2(float((i * 37) % 23) / 23.0, float((i * 53) % 29) / 29.0)
		for point: Vector3 in [base - width, base + width, tip]:
			grass.set_normal(Vector3.UP)
			grass.set_color(tip_color if point == tip else base_color)
			grass.set_uv(uv_origin + (Vector2(0.0, 0.06) if point == tip else Vector2.ZERO))
			grass.add_vertex(point)
	var transforms: Array[Transform3D] = []
	for i in range(72):
		var t := rng.randf_range(1.0, 15.0)
		var d := rng.randf_range(3.2, 7.3) * (-1 if i % 2 else 1)
		var cluster := Vector2(t + d, t - d)
		for j in range(12):
			var p := cluster + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, 1.65)
			if absf(p.x - p.y) < 4.0 or _near_item(p):
				continue
			var pos := origin + Vector3(p.x, 0, p.y)
			pos.y = float(height.call(pos)) - 0.035
			if pos.is_finite():
				var basis := Basis(Vector3.UP, rng.randf() * TAU)
				transforms.append(Transform3D(basis.scaled(Vector3.ONE * rng.randf_range(0.65, 1.3)), pos))
	if transforms.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = grass.commit()
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var field := MultiMeshInstance3D.new()
	field.name = "TrailVerge"
	field.multimesh = batch
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.96
	mat.metallic_specular = 0.08
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	field.material_override = mat
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(field)
	if parent.is_inside_tree():
		field.global_transform = Transform3D.IDENTITY


static func _near_item(p: Vector2) -> bool:
	for family: Array in POINTS.values():
		for item: Vector2 in family:
			if p.distance_squared_to(item) < 1.0:
				return true
	return false
