extends SceneTree

# Deposit appearance and cell damage: a partially damaged cell yields nothing,
# a detached cell leaves the deposit, and only a rubble base remains.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	_check_node(catalog, "lab_wood", "lab_axe", 1)
	_check_node(catalog, "lab_stone", "lab_pickaxe", 1)
	_check_node(catalog, "lab_iron_ore", "lab_pickaxe", 3)
	print("Harvest resource visual: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_node(catalog: Catalog, resource_id: String, tool_id: String, resistance: int) -> void:
	var node := ResourceNode.new()
	if node.configure(catalog, resource_id, tool_id, 2) != OK:
		_expect(false, "Resource configured")
		node.free()
		return
	node.strikes_per_cell = resistance
	root.add_child(node)
	var label: Label3D = node.get("_label")
	var child_count := node.get_child_count()
	var total := node.fragment_count()
	_expect(node.base_visible(), "Base visible")
	_expect(node.fragments_visible() == total, "Every cell starts visible")
	_expect(not label.text.ends_with("Épuisé"), "Named while available")
	if total > 0:
		_check_damage(node, resistance, total)
	_expect(node.deposit.consume(1) and node.deposit.consume(1), "Exhaustion")
	node.refresh_visual()
	_expect(label.text.ends_with("Épuisé"), "Depleted name")
	_expect(node.fragments_visible() == 0, "Every cell is gone")
	_expect(node.base_visible(), "The rubble base remains after exhaustion")
	_expect(node.get("_body_mesh") == null or node.get("_body_mesh").material_override != null,
		"Proven shapes fade out")
	node.advance(1000.0)
	_expect(node.deposit.is_depleted() and node.fragments_visible() == 0,
		"Mining deposits never regenerate on their own")
	_expect(node.get_child_count() == child_count and node.collision_layer == 1,
		"Collision geometry remains stable")
	node.queue_free()


# One cell, damaged without ever producing anything, then detached.
func _check_damage(node: ResourceNode, resistance: int, total: int) -> void:
	var impact := Vector3(node.global_position.x, 1.1, node.global_position.z)
	for strike in range(resistance - 1):
		var partial := node.strike_cell(impact)
		_expect(not bool(partial["detached"]) and node.fragments_visible() == total,
			"A partially damaged cell stays in the deposit")
		_expect(int(partial["progress"]) == strike + 1, "Damage progresses on the aimed cell")
	var kept := node.cell_state(impact)
	_expect(int(kept["progress"]) == resistance - 1, "Progress is kept on the aimed cell")
	var detached := node.strike_cell(impact)
	_expect(bool(detached["detached"]) and node.fragments_visible() == total - 1,
		"The final strike detaches the cell")
	_expect(node.cell_state(impact)["progress"] == 0, "A detached cell starts fresh")


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
