extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	_check_node(catalog, "lab_wood", "lab_axe")
	_check_node(catalog, "lab_stone", "lab_pickaxe")
	_check_node(catalog, "lab_iron_ore", "lab_pickaxe")
	quit(0 if _failures == 0 else 1)


func _check_node(catalog: Catalog, resource_id: String, tool_id: String) -> void:
	var node := ResourceNode.new()
	if node.configure(catalog, resource_id, tool_id, 2, 4.0) != OK:
		_expect(false, "Resource configured")
		node.free()
		return
	root.add_child(node)
	var body: MeshInstance3D = node.get("_body_mesh")
	var details: Array = node.get("_active_details")
	var label: Label3D = node.get("_label")
	var collision_count := node.get_child_count()
	_expect(body.material_override == null, "Active material")
	_expect(node.deposit.consume(1), "Partial harvest")
	node.refresh_visual()
	_expect(body.material_override == null, "Partial harvest preserves appearance")
	_expect(node.deposit.consume(1), "Exhaustion")
	node.refresh_visual()
	_expect(body.material_override != null and label.text.ends_with("Épuisé"), "Depleted appearance")
	for detail: MeshInstance3D in details:
		_expect(not detail.visible, "Details hidden")
	node.advance(3.0)
	_expect(node.deposit.is_depleted() and body.material_override != null, "Appearance persists during countdown")
	node.advance(1.0)
	_expect(node.deposit.remaining() == 2 and body.material_override == null, "Refill restores appearance")
	_expect(not label.text.ends_with("Épuisé"), "Label restored")
	for detail: MeshInstance3D in details:
		_expect(detail.visible, "Details restored")
	_expect(node.get_child_count() == collision_count and node.collision_layer == 1, "Geometry remains stable")
	node.queue_free()


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
