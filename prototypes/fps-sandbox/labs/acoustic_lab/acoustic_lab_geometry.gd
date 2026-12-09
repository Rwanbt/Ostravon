class_name AcousticLabGeometry
extends Node3D
## Controlled, visible geometry. The same fixtures are used by the manual
## listening lab and automated tests; no invisible acoustic-only obstacles.

enum Scenario { FIELD, FACADE, REFLECTION, CORNER, DOOR, ROOM, WAREHOUSE, TUNNEL, ABSORBENT }
const LABELS := [
	"Terrain dégagé", "Façade extérieure", "Mur et réflexion latérale",
	"Angle de mur", "Porte décalée", "Pièce béton / extérieur",
	"Entrepôt métallique", "Tunnel", "Petite pièce absorbante",
]
const LISTENER := Vector3(0, 1.4, 0)
const DEFAULT_SOURCE := Vector3(0, 1.4, -10)
const DISTANCES := [1.0, 10.0, 40.0, 100.0, 200.0, 251.0]
var scenario := Scenario.FIELD
var source_position := DEFAULT_SOURCE
var _door: StaticBody3D
var _door_closed_position := Vector3.ZERO
var _door_open := true
var _outside := false
var _reflector: StaticBody3D
var _distance_index := 1
var _source_sign := 0


func configure(index: int) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_door = null
	_reflector = null
	_door_open = true
	_outside = false
	_distance_index = 1
	_source_sign = 0
	scenario = index as Scenario
	source_position = DEFAULT_SOURCE
	# Non-colliding visual reference for the field, not a hidden reflector.
	_visual_floor()
	match scenario:
		Scenario.FACADE:
			_reflector = _wall("Facade", Vector3(5.1, 2, -5), Vector3(0.2, 4, 14), &"concrete")
		Scenario.REFLECTION:
			_reflector = _wall("SideWall", Vector3(5.1, 2, -5), Vector3(0.2, 4, 14), &"metal")
			_wall("DirectBlocker", Vector3(0, 2, -5), Vector3(2, 4, 0.3), &"concrete")
		Scenario.CORNER:
			_wall("Corner", Vector3(0, 2, -5), Vector3(3, 4, 0.3), &"concrete")
		Scenario.DOOR:
			_build_door()
		Scenario.ROOM:
			_room(Vector3(5, 2, 5), &"concrete", true)
		Scenario.WAREHOUSE:
			_room(Vector3(13, 5, 13), &"metal")
		Scenario.TUNNEL:
			_room(Vector3(2.5, 2, 14), &"concrete", false, false)
		Scenario.ABSORBENT:
			_room(Vector3(3, 1.5, 3), &"fabric")


func listener_position() -> Vector3:
	return Vector3(0, 1.4, 8) if _outside else LISTENER


func set_distance_index(index: int) -> void:
	if scenario != Scenario.FIELD or index < 0 or index >= DISTANCES.size():
		return
	_distance_index = index
	_update_field_source()


func set_source_side(side: int) -> void:
	if scenario != Scenario.FIELD:
		return
	_source_sign = clampi(side, -1, 1)
	_update_field_source()


func _update_field_source() -> void:
	var direction := Vector3(float(_source_sign), 0, -1).normalized()
	source_position = LISTENER + direction * DISTANCES[_distance_index]


func set_door_open(value: bool) -> void:
	if not is_instance_valid(_door):
		return
	_door_open = value
	# Moving the solid itself exercises the same physics invalidation as a door.
	_door.position = _door_closed_position + (Vector3.UP * 25.0 if value else Vector3.ZERO)


func set_outside(value: bool) -> void:
	if scenario == Scenario.ROOM:
		_outside = value


func snapshot() -> Dictionary:
	return {"scenario": LABELS[scenario], "source": str(source_position),
		"listener": str(listener_position()), "door_open": _door_open if is_instance_valid(_door) else null,
		"reflector": _reflector.collision_layer != 0 if is_instance_valid(_reflector) else null,
		"material": CombatSurface.identify(_reflector) if is_instance_valid(_reflector) else null}


func set_reflector_enabled(value: bool) -> void:
	if is_instance_valid(_reflector):
		_reflector.visible = value
		_reflector.collision_layer = 1 if value else 0


func set_reflector_material(surface: StringName) -> void:
	if is_instance_valid(_reflector) and CombatSurface.PROFILES.has(surface):
		_reflector.set_meta(CombatSurface.META, surface)
		var view := _reflector.get_node("Mesh") as MeshInstance3D
		view.material_override = CombatSurface.visual_material(surface)


func _build_door() -> void:
	_wall("LeftWall", Vector3(-3.75, 1.4, -5), Vector3(12.5, 20, 0.3), &"concrete")
	_wall("RightWall", Vector3(6.75, 1.4, -5), Vector3(6.5, 20, 0.3), &"concrete")
	_door_closed_position = Vector3(3, 1.4, -5)
	_door = _wall("Door", _door_closed_position, Vector3(1.05, 20, 0.4), &"wood")
	set_door_open(true)


func _room(half: Vector3, surface: StringName, rear_open: bool = false, ends: bool = true) -> void:
	source_position = Vector3(1, 1.4, -2)
	if scenario == Scenario.TUNNEL:
		source_position.z = -10
	_wall("Right", Vector3(half.x + 0.1, half.y, 0), Vector3(0.2, half.y * 2, half.z * 2 + 0.4), surface)
	_wall("Left", Vector3(-half.x - 0.1, half.y, 0), Vector3(0.2, half.y * 2, half.z * 2 + 0.4), surface)
	_wall("Floor", Vector3(0, -0.1, 0), Vector3(half.x * 2 + 0.4, 0.2, half.z * 2 + 0.4), surface)
	_wall("Ceiling", Vector3(0, half.y * 2 + 0.1, 0), Vector3(half.x * 2 + 0.4, 0.2, half.z * 2 + 0.4), surface)
	if not ends:
		return
	_wall("Front", Vector3(0, half.y, -half.z - 0.1), Vector3(half.x * 2 + 0.4, half.y * 2, 0.2), surface)
	if rear_open:
		_door_closed_position = Vector3(0, half.y, half.z + 0.1)
		_door = _wall("RearDoor", _door_closed_position, Vector3(half.x * 2 + 0.4, half.y * 2, 0.2), surface)
		set_door_open(true)
	else:
		_wall("Back", Vector3(0, half.y, half.z + 0.1), Vector3(half.x * 2 + 0.4, half.y * 2, 0.2), surface)


func _wall(id: String, at: Vector3, dimensions: Vector3, surface: StringName) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = id
	body.position = at
	body.set_meta(CombatSurface.META, surface)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	body.add_child(collision)
	var view := MeshInstance3D.new()
	view.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	view.mesh = mesh
	view.material_override = CombatSurface.visual_material(surface)
	body.add_child(view)
	add_child(body)
	return body


func _visual_floor() -> void:
	var view := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(600, 600)
	view.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.13, 0.17, 0.20)
	view.material_override = material
	view.position.y = -0.02
	add_child(view)
