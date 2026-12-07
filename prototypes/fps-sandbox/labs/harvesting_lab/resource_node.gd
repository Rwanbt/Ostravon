extends StaticBody3D

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")

var deposit := Deposit.new()


func configure(catalog: Catalog, resource_id: String, tool_id: String, capacity: int) -> Error:
	var result := deposit.configure(catalog, resource_id, tool_id, capacity)
	if result != OK:
		return result
	collision_mask = 0
	if resource_id == "lab_wood":
		_build_tree()
	else:
		_build_rock(resource_id == "lab_iron_ore")
	var label := Label3D.new()
	label.text = catalog.definition(resource_id)["display_name"]
	label.position.y = 2.25 if resource_id == "lab_wood" else 1.30
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	add_child(label)
	return OK


func _build_tree() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.23
	trunk.bottom_radius = 0.23
	trunk.height = 2.0
	trunk.material = _material(Color("785a40"))
	_add_mesh(trunk, Vector3(0, 1, 0))
	var shape := CylinderShape3D.new()
	shape.radius = 0.23
	shape.height = 2.0
	_add_collision(shape, Vector3(0, 1, 0))
	# Canopy is decorative and deliberately above player head height.
	var canopy := SphereMesh.new()
	canopy.radius = 0.85
	canopy.height = 1.7
	canopy.material = _material(Color("496e49"))
	_add_mesh(canopy, Vector3(0, 2.85, 0))


func _build_rock(iron: bool) -> void:
	var size := Vector3(1.05, 0.95, 0.85)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(Color("8f735e") if iron else Color("8c969d"))
	_add_mesh(mesh, Vector3(0, size.y * 0.5, 0))
	var shape := BoxShape3D.new()
	shape.size = size
	_add_collision(shape, Vector3(0, size.y * 0.5, 0))
	if iron:
		for offset: Vector3 in [Vector3(-0.2, 0.65, 0.43), Vector3(0.25, 0.33, 0.43)]:
			var vein := BoxMesh.new()
			vein.size = Vector3(0.22, 0.14, 0.025)
			vein.material = _material(Color("bd8a52"))
			_add_mesh(vein, offset)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _add_mesh(mesh: Mesh, offset: Vector3) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = offset
	add_child(visual)


func _add_collision(shape: Shape3D, offset: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = offset
	add_child(collision)
