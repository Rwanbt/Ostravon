class_name InventoryWorldDrops
extends RefCounted

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")

var _catalog: Catalog
var _drops: Dictionary[int, Dictionary] = {}
var _next_drop_id: int = 1


func _init(catalog: Catalog) -> void:
	_catalog = catalog


# The caller must validate world placement, actor permissions and reach.
# A one-slot container owns the dropped stack until pickup succeeds.
func drop_stack(bag: Bag, instance_id: int, position: Vector3) -> int:
	if bag == null or _catalog == null or not position.is_finite():
		return 0
	var source := bag.find_instance(instance_id)
	var stack := bag.slot(source)
	if stack.is_empty():
		return 0
	var storage := Bag.new()
	if storage.configure(_catalog, 1, Bag.MAX_WEIGHT_GRAMS) != OK:
		return 0
	if bag.transfer_to(storage, source, 0, instance_id, stack["quantity"]) != Bag.Result.ACCEPTED:
		return 0
	var drop_id := _next_drop_id
	_next_drop_id += 1
	_drops[drop_id] = {"storage": storage, "position": position}
	return drop_id


# An unsuccessful pickup leaves the world stack untouched.
# This first lab requires a free destination slot; automatic merging follows.
func pickup_stack(bag: Bag, drop_id: int) -> bool:
	if bag == null or not _drops.has(drop_id):
		return false
	var destination := bag.first_free_slot()
	if destination < 0:
		return false
	var storage: Bag = _drops[drop_id]["storage"]
	var stack := storage.slot(0)
	if stack.is_empty():
		return false
	if storage.transfer_to(bag, 0, destination, stack["instance_id"], stack["quantity"]) != Bag.Result.ACCEPTED:
		return false
	_drops.erase(drop_id)
	return true


func snapshot(drop_id: int) -> Dictionary:
	if not _drops.has(drop_id):
		return {}
	var entry: Dictionary = _drops[drop_id]
	var storage: Bag = entry["storage"]
	return {"drop_id": drop_id, "position": entry["position"], "stack": storage.slot(0)}


func count() -> int:
	return _drops.size()
