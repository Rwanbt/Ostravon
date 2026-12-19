extends SceneTree

const Harvest = preload("res://systems/primitive/ground_harvest.gd")
const Edge = preload("res://labs/world_lab_v02/forest_edge.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var catalog := Catalog.new()
	_check(catalog.load_file("res://systems/inventory/lab_items.json") == OK, "catalog")
	for item: String in ["primitive_fiber", "lab_stone"]:
		_test_item(item, catalog)
	print("Ground harvest: %d passed, %d failed." % [checks - failures, failures])
	quit(1 if failures else 0)


func _test_item(item: String, catalog: Catalog) -> void:
	var harvest := Harvest.new()
	var layer := Node3D.new()
	root.add_child(layer)
	var field := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = BoxMesh.new()
	batch.instance_count = 1
	batch.set_instance_transform(0, Transform3D.IDENTITY)
	field.multimesh = batch
	field.set_meta("cover_local", [Transform3D.IDENTITY])
	field.set_meta("cover_hidden", PackedByteArray())
	field.set_meta("cover_roots", PackedVector2Array([Vector2.ZERO]))
	field.set_meta("ground_item", item)
	layer.add_child(field)
	harvest.register(field)
	var sight := {"origin": Vector3.BACK, "eye": Vector3.BACK, "forward": Vector3.FORWARD}
	var clear := func(_a: Vector3, _b: Vector3) -> bool: return true
	var blocked := func(a: Vector3, _b: Vector3) -> bool: return a.z > 3.0
	_check(not harvest.aimed(sight, 2.5, clear).is_empty(), "FPS")
	sight.origin = Vector3.BACK * 5
	_check(harvest.aimed(sight, 2.5, blocked).is_empty(), "eye occlusion")
	_check(harvest.aimed(sight, 2.5, func(a: Vector3, _b: Vector3) -> bool: return a.z < 3.0).is_empty(), "camera occlusion")
	_check(harvest.aimed(sight, 0.8, clear).is_empty(), "reach")
	var footprint := [{"center": Vector2.ZERO, "half": Vector2.ONE,
		"axis_x": Vector2.RIGHT, "axis_z": Vector2.DOWN}]
	Edge.reconcile_cover(layer, footprint)
	_check(harvest.aimed(sight, 2.5, clear).is_empty(), "building")
	Edge.reconcile_cover(layer, [])
	var target := harvest.aimed(sight, 2.5, clear)
	_check(not target.is_empty(), "TPS after dismantle")
	var full := Bag.new()
	full.configure(catalog, 1, 1)
	_check(not harvest.collect(target, full, 1), "weight refusal")
	var bag := Bag.new()
	bag.configure(catalog, 1, 20000)
	_check(harvest.collect(target, bag, 1), "accepted after refusal")
	_check(not harvest.collect(target, bag, 2), "repeat refused")
	_check(bag.weight_grams() == catalog.definition(item)["weight_grams"], "single unit")
	Edge.reconcile_cover(layer, footprint)
	Edge.reconcile_cover(layer, [])
	_check(harvest.aimed(sight, 2.5, clear).is_empty(), "no resurrection")
	layer.free()
