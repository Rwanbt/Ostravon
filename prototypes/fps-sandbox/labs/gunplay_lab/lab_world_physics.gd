class_name LabWorldPhysics
extends Node3D
## Additive extensions to the existing Gunplay Lab. No new scene or game mode.

const COURSE_SURFACES: Array[StringName] = [&"concrete", &"ice", &"sand", &"snow", &"rubber", &"gravel", &"grass", &"mud", &"wet_tile", &"water"]
const LONG_DISTANCES: Array[int] = [100, 150, 200, 250]
const DECK_TOP := 0.04
var _prop_spawns: Dictionary[NodePath, Transform3D] = {}


func _ready() -> void:
	_build_long_lane()
	_build_surface_course()


func _solid(id: String, at: Vector3, size: Vector3, surface: StringName) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = id
	body.position = at
	body.set_meta(CombatSurface.META, surface)
	body.physics_material_override = CombatSurface.physics_material(surface)
	add_child(body)
	_add_box(body, size, surface)
	return body


func _add_box(body: Node3D, size: Vector3, surface: StringName) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	var view := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = CombatSurface.visual_material(surface)
	view.mesh = mesh
	body.add_child(view)


func _label(text: String, at: Vector3, parent: Node3D = null, scale: float = 0.0055) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = scale
	label.font_size = 44
	label.outline_size = 6
	(self if parent == null else parent).add_child(label)


func _build_long_lane() -> void:
	_solid("LongDeck", Vector3(-127, DECK_TOP - 0.15, -26), Vector3(260, 0.3, 22), &"concrete")
	_solid("LongAccess", Vector3(-1, DECK_TOP - 0.15, -13.75), Vector3(6, 0.3, 2.5), &"concrete")
	_solid("LongBackstop", Vector3(-255, 2.5, -26), Vector3(1, 5, 22), &"concrete")
	var line := Marker3D.new()
	line.name = "LongFiringLine"
	line.position = Vector3(-1, 0.05, -26)
	line.rotation.y = PI / 2.0
	add_child(line)
	_label("PAS DE TIR LONGUE DISTANCE • 100–250 m", Vector3(-1, 3.0, -26))
	for index in LONG_DISTANCES.size():
		var distance := LONG_DISTANCES[index]
		var marker := Node3D.new()
		marker.name = "LongTarget%d" % distance
		marker.position = Vector3(-1.0 - distance, 1.8, -32.0 + index * 4.0)
		add_child(marker)
		var plate := GunplayHitbox.new()
		marker.add_child(plate)
		_add_box(plate, Vector3(0.15, 3.0, 3.0), &"target")
		_label("%d m" % distance, Vector3(0, 2.0, 0), marker, 0.012)


func _build_surface_course() -> void:
	_solid("SurfaceAccess", Vector3(-1.5, DECK_TOP - 0.15, 13.0), Vector3(5, 0.3, 1.0), &"concrete")
	_solid("EnvironmentDeck", Vector3(-25, DECK_TOP - 0.2, 24), Vector3(54, 0.4, 6), &"concrete")
	_label("PARCOURS DES SOLS", Vector3(-1.5, 2.8, 13.0))
	for index in COURSE_SURFACES.size():
		var id := COURSE_SURFACES[index]
		var tile := _solid("Floor_%s" % id, Vector3(-2.5 - index * 5.0, DECK_TOP - 0.15, 17.25), Vector3(5, 0.3, 7.5), id)
		if id != &"water":
			_label(CombatSurface.profile(id)["label"], Vector3(0, 2.2, 0), tile)
	# Non-overlapping demonstration volumes, with solid floors for safe entry.
	_build_gravity_zone()
	_build_water_zone()
	_build_props()
	_build_pool()


func _build_gravity_zone() -> void:
	var zone := LabGravityVolume.new()
	zone.name = "LowGravity"
	zone.position = Vector3(-8, 6.0, 24)
	zone.size = Vector3(6, 12, 5)
	zone.gravity = 3.0
	zone.priority = 10.0
	add_child(zone)
	_label("GRAVITÉ RÉDUITE • SAUTEZ", Vector3(0, -3.2, 0), zone)
	var outline := StandardMaterial3D.new()
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = Color(0.3, 0.85, 0.95)
	for edge: Vector3 in [Vector3(-3, 0, 0), Vector3(3, 0, 0), Vector3(0, 0, -2.5), Vector3(0, 0, 2.5)]:
		var view := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.06, 0.01, 5.0) if edge.x != 0.0 else Vector3(6.0, 0.01, 0.06)
		mesh.material = outline
		view.mesh = mesh
		view.position = Vector3(-8, DECK_TOP + 0.012, 24) + edge
		add_child(view)


func _build_water_zone() -> void:
	var zone := LabFluidVolume.new()
	zone.name = "ShallowWater"
	zone.position = Vector3(-47.5, DECK_TOP + 0.35, 17.25)
	zone.size = Vector3(4.8, 0.7, 7.0)
	add_child(zone)
	_label("EAU • ALLONGEZ-VOUS", Vector3(0, 2.0, 0), zone)
	var float_prop := RigidBody3D.new()
	float_prop.name = "FloatingProp"
	float_prop.position = Vector3(-47.5, 0.6, 17.25)
	float_prop.add_to_group(&"lab_buoyant")
	float_prop.physics_material_override = CombatSurface.physics_material(&"wood")
	add_child(float_prop)
	_add_box(float_prop, Vector3.ONE * 0.6, &"wood")
	_prop_spawns[get_path_to(float_prop)] = float_prop.global_transform


func _build_props() -> void:
	for index in 3:
		var id: StringName = [&"wood", &"metal", &"rubber"][index]
		var body := RigidBody3D.new()
		body.name = "Prop_%s" % id
		body.position = Vector3(-20 - index * 4.0, 1.0, 23)
		body.physics_material_override = CombatSurface.physics_material(id)
		body.set_meta(CombatSurface.META, id)
		add_child(body)
		_add_box(body, Vector3.ONE * 0.6, id)
		_prop_spawns[get_path_to(body)] = body.global_transform
	var breakable := LabBreakableProp.new()
	breakable.name = "BreakableCrate"
	breakable.position = Vector3(-36, 0.65, 23)
	add_child(breakable)
	_label("CAISSE • intégrité de jeu", Vector3(-36, 2.2, 23))


func reset_props() -> void:
	for path in _prop_spawns:
		var body := get_node_or_null(path) as RigidBody3D
		if body == null:
			continue
		PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _prop_spawns[path])
		PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		body.sleeping = false
	($BreakableCrate as LabBreakableProp).reset_integrity()


func _build_pool() -> void:
	# Outside the original terrain and course: no hidden floor through the pool.
	# Water surface at deck level; a continuous ramp leads down to 2.6 m depth.
	var x := -63.0
	var z := 24.0
	var bottom := DECK_TOP - 2.6
	_solid("PoolBottom", Vector3(x, bottom - 0.15, z), Vector3(20, 0.3, 10), &"concrete")
	for side: float in [-1.0, 1.0]:
		_solid("PoolSide%s" % side, Vector3(x, bottom + 1.3, z + side * 5.15), Vector3(20.3, 2.6, 0.3), &"concrete")
	_solid("PoolBack", Vector3(-73.15, bottom + 1.3, z), Vector3(0.3, 2.6, 10), &"concrete")
	_solid("PoolEntry", Vector3(-52.5, DECK_TOP - 0.15, z), Vector3(1, 0.3, 6), &"concrete")
	# Ramp with continuous top surface, shallow at entry and deep at the far end.
	var length := sqrt(8.0 * 8.0 + 2.6 * 2.6)
	var slope := atan2(2.6, 8.0)
	var ramp := _solid("PoolRamp", Vector3(-57.0, DECK_TOP - 1.3, z), Vector3(length, 0.22, 6), &"concrete")
	ramp.rotation.z = slope
	ramp.position -= Vector3(-sin(slope), cos(slope), 0.0) * 0.11
	for side: float in [-1.0, 1.0]:
		_solid("PoolEntryWall%s" % side, Vector3(-53.15, bottom + 1.3, z + side * 4.15), Vector3(0.3, 2.6, 2.3), &"concrete")
	var water := LabFluidVolume.new()
	water.name = "DeepPool"
	water.size = Vector3(20.0, 2.6, 10.0)
	water.position = Vector3(x, DECK_TOP - 1.3, z)
	water.swimming_enabled = true
	add_child(water)
	var entry := Marker3D.new()
	entry.name = "PoolEntrySpawn"
	entry.position = Vector3(-50.5, DECK_TOP + 0.05, z)
	entry.rotation.y = PI / 2.0
	add_child(entry)
	_label("PISCINE • ZQSD / ESPACE / C / X", Vector3(-52, 2.7, z))
	_label("2,6 m • PLONGÉE ET FLOTTAISON", Vector3(-68, 2.2, z))
