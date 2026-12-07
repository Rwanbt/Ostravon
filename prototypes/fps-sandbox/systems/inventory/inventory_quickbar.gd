class_name InventoryQuickbar
extends RefCounted

const Container = preload("res://systems/inventory/inventory_container.gd")
const SLOT_COUNT: int = 6
const SLOT_CATEGORIES: Array[String] = ["weapon", "weapon", "tool", "medical", "shield", ""]
const USABLE_CATEGORIES: Array[String] = ["weapon", "tool", "medical", "shield", "consumable"]

enum Result { ACCEPTED, INVALID_SLOT, INVALID_INSTANCE, UNBOUND, INCOMPATIBLE_CATEGORY }

var _bag: Container
var _bindings: Array[int] = [0, 0, 0, 0, 0, 0]


func _init(bag: Container) -> void:
	_bag = bag


# Indexes are zero-based; display labels and physical input belong to the UI.
func bind_slot(index: int, instance_id: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	if _bag == null or instance_id <= 0 or _bag.find_instance(instance_id) < 0:
		return Result.INVALID_INSTANCE
	if not _accepts(index, instance_id):
		return Result.INCOMPATIBLE_CATEGORY
	# One shortcut per instance; rebinding moves the shortcut, not the item.
	for other in range(SLOT_COUNT):
		if _bindings[other] == instance_id:
			_bindings[other] = 0
	_bindings[index] = instance_id
	return Result.ACCEPTED


func clear_slot(index: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	_bindings[index] = 0
	return Result.ACCEPTED


func resolve(index: int) -> Dictionary:
	if not _valid_slot(index) or _bag == null or not _accepts(index, _bindings[index]):
		return {}
	return _bag.slot(_bag.find_instance(_bindings[index]))


# Call after each successful authoritative inventory mutation, before publishing a snapshot.
# Retired identities must never be reused by the future authority.
func reconcile() -> void:
	for index in range(SLOT_COUNT):
		if _bindings[index] != 0 and resolve(index).is_empty():
			_bindings[index] = 0


func exchange(source: int, destination: int) -> Result:
	if not _valid_slot(source) or not _valid_slot(destination):
		return Result.INVALID_SLOT
	if resolve(source).is_empty():
		return Result.UNBOUND
	var source_id := _bindings[source]
	var destination_id: int = 0 if resolve(destination).is_empty() else _bindings[destination]
	# Check both directions before changing either reference.
	if not _accepts(destination, source_id) or (destination_id != 0 and not _accepts(source, destination_id)):
		return Result.INCOMPATIBLE_CATEGORY
	_bindings[source] = destination_id
	_bindings[destination] = source_id
	return Result.ACCEPTED


func _accepts(index: int, instance_id: int) -> bool:
	var category := _bag.category_of(instance_id)
	var required := SLOT_CATEGORIES[index]
	return USABLE_CATEGORIES.has(category) if required.is_empty() else category == required


func _valid_slot(index: int) -> bool:
	return index >= 0 and index < SLOT_COUNT
