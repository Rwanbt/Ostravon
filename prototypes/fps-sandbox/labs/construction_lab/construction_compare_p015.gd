extends Node3D

## P0.1.5 comparative scene: current P0.1.4 contract (left) against the
## axis-2m Option B proposal (right). Both samples use the exact same piece
## counts and the same 2 x 2 bay footprint; only the dimension contract and its
## presentation adapter differ.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const WorldCurrent = preload("res://labs/construction_lab/construction_world.gd")
const WorldAxis = preload("res://labs/construction_lab/construction_world_p015.gd")
const CURRENT_PROFILES := "res://systems/construction/construction_profiles.json"
const AXIS_PROFILES_V1 := "res://systems/construction/construction_profiles_axis_v1.json"
const FLOOR_BASE_Y := 0.30
const FLOOR_TOP_Y := 0.44
const SAMPLE_HALF_WIDTH := 2.0

var world_current: ConstructionWorld
var world_axis: ConstructionWorld


func _ready() -> void:
	_add_ground()
	world_current = _build_world(WorldCurrent.new(), CURRENT_PROFILES, Vector3(4.8, 0.0, 0.0), false)
	world_axis = _build_world(WorldAxis.new(), AXIS_PROFILES_V1, Vector3(-4.8, 0.0, 0.0), true)
	_build_sample(world_current, false)
	_build_sample(world_axis, true)
	_add_label(world_current, "A — Contrat actuel P0.1.4 (témoin)\npoteau 0,22 aux coins ±1,00 · mur axe ±0,93", Vector3(0.0, 4.4, 1.0))
	_add_label(world_axis, "B — Proposition trame axiale 2,00 m (expérimental)\naxe poteau/mur ±1,00 · rive exposée +0,11", Vector3(0.0, 4.4, 1.0))
	_add_hud()


func _build_world(world: ConstructionWorld, profiles_path: String, offset: Vector3,
		axis_contract: bool) -> ConstructionWorld:
	var catalog := Catalog.new()
	var error := catalog.load_file(profiles_path)
	if error != OK:
		push_error("Comparison profiles failed: %s" % catalog.last_error)
	var state := State.new(catalog)
	world.setup(catalog, state)
	world.position = offset
	world.name = "WorldAxis" if axis_contract else "WorldCurrent"
	add_child(world)
	return world


func _build_sample(world: ConstructionWorld, axis_contract: bool) -> void:
	for z: float in [0.0, 2.0]:
		for x: float in [0.0, 2.0]:
			world.place_for_recipe("foundation", Transform3D(Basis.IDENTITY, Vector3(x, 0.0, z)))
			world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(x, FLOOR_BASE_Y, z)))
	var wall_offset := 0.0 if axis_contract else -0.07
	# Eight perimeter nodes of the 2 x 2 bay footprint (axes at -1, 1, 3):
	# the centre node (1, 1) is left free for interior visibility.
	for x: float in [-1.0, 1.0, 3.0]:
		for z: float in [-1.0, 1.0, 3.0]:
			if absf(x - 1.0) <= 0.01 and absf(z - 1.0) <= 0.01:
				continue
			world.place_for_recipe("post", Transform3D(Basis.IDENTITY, Vector3(x, FLOOR_TOP_Y, z)))
	for x: float in [0.0, 2.0]:
		world.place_for_recipe("wall", Transform3D(Basis.IDENTITY,
			Vector3(x, FLOOR_TOP_Y, -1.0 - wall_offset)))
		world.place_for_recipe("window_wall", Transform3D(Basis.IDENTITY,
			Vector3(x, FLOOR_TOP_Y, 3.0 + wall_offset)))
	var ew_basis := Basis(Vector3.UP, -PI * 0.5)
	for z: float in [0.0, 2.0]:
		world.place_for_recipe("door_frame", Transform3D(ew_basis,
			Vector3(-1.0 - wall_offset, FLOOR_TOP_Y, z)))
		world.place_for_recipe("wall", Transform3D(ew_basis,
			Vector3(3.0 + wall_offset, FLOOR_TOP_Y, z)))


func _add_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.position = Vector3(0.0, -0.1, 1.0)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(24.0, 0.2, 16.0)
	collider.shape = shape
	body.add_child(collider)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.38, 0.45, 0.34)
	material.roughness = 0.95
	mesh.material_override = material
	body.add_child(mesh)
	add_child(body)


func _add_label(world: Node3D, text: String, position: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = position
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.008
	label.modulate = Color(1.0, 0.92, 0.65, 1.0)
	label.outline_modulate = Color(0.05, 0.05, 0.05, 0.9)
	label.outline_size = 8
	world.add_child(label)


func _add_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CompareHud"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 16.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.06, 0.72)
	style.set_content_margin_all(10.0)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var text := Label.new()
	text.text = "Ostravon — Construction P0.1.5 — comparaison expérimentale (aucun contrat adopté)\nGauche : contrat actuel P0.1.4 · Droite : proposition B trame axiale 2,00 m — 2 × 2 travées, mêmes pièces"
	text.add_theme_font_size_override("font_size", 14)
	panel.add_child(text)
