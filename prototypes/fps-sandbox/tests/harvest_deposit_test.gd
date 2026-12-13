extends SceneTree

# Harvest deposit contract: immutable configuration, finite reserve and the
# tool compatibility every extraction validates against.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	_expect(deposit_unconfigured(), "Unconfigured deposit cannot be depleted")
	var deposit := Deposit.new()
	_expect(deposit.configure(catalog, "lab_wood", "lab_axe", 0) == ERR_INVALID_PARAMETER, "Invalid reserve")
	_expect(deposit.configure(catalog, "lab_axe", "lab_axe", 12) == ERR_INVALID_DATA, "Resource category")
	_expect(deposit.configure(catalog, "lab_wood", "lab_bandage", 12) == ERR_INVALID_DATA, "Tool category")
	_expect(deposit.configure(catalog, "lab_wood", "lab_axe", 12) == OK, "Valid tree")
	_expect(deposit.configure(catalog, "lab_stone", "lab_pickaxe", 8) == ERR_ALREADY_IN_USE, "Immutable configuration")
	_expect(deposit.resource_id() == "lab_wood" and deposit.required_tool_id() == "lab_axe", "Stable item references")
	_expect(deposit.capacity() == 12 and deposit.remaining() == 12, "Initial reserve")
	_expect(deposit.accepts_tool("lab_axe") and not deposit.accepts_tool("lab_pickaxe"), "Compatibility")
	_expect(not deposit.consume(0) and not deposit.consume(-1), "Invalid consumption")
	_expect(not deposit.consume(13) and deposit.remaining() == 12, "Reserve cannot become negative")
	_expect(deposit.consume(5) and deposit.remaining() == 7, "Consume valid amount")
	_expect(deposit.consume(7) and deposit.is_depleted(), "Exhaustion")
	_expect(not deposit.consume(1) and deposit.remaining() == 0, "Exhausted reserve remains empty")
	for id: String in ["lab_stone", "lab_iron_ore"]:
		var mineral := Deposit.new()
		_expect(mineral.configure(catalog, id, "lab_pickaxe", 8) == OK, "Mineral configuration")
		_expect(mineral.accepts_tool("lab_pickaxe") and not mineral.accepts_tool("lab_axe"), "Mineral compatibility")
	print("Harvest deposit: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func deposit_unconfigured() -> bool:
	return not Deposit.new().consume(1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
