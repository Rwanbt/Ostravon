class_name InventoryToolEquipment
extends RefCounted

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")

enum Result { ACCEPTED, INVALID_SLOT, UNBOUND, NOT_TOOL }

var _bag: Bag
var _quickbar: Quickbar
var _slot: int = -1
var _instance_id: int = 0


func _init(bag: Bag, quickbar: Quickbar) -> void:
	_bag = bag
	_quickbar = quickbar


# Equipment references an existing item; it never creates another stack.
func equip(index: int) -> Result:
	if index < 0 or index >= Quickbar.SLOT_COUNT:
		return Result.INVALID_SLOT
	if _bag == null or _quickbar == null:
		return Result.UNBOUND
	var stack := _quickbar.resolve(index)
	if stack.is_empty():
		return Result.UNBOUND
	var identity: int = stack["instance_id"]
	if _bag.category_of(identity) != "tool":
		return Result.NOT_TOOL
	_slot = index
	_instance_id = identity
	return Result.ACCEPTED


func holster() -> void:
	_slot = -1
	_instance_id = 0


# Resolve on every use. A stale binding cannot silently equip a replacement.
func active_tool() -> Dictionary:
	if _slot < 0 or _bag == null or _quickbar == null:
		return {}
	var stack := _quickbar.resolve(_slot)
	if stack.get("instance_id", 0) != _instance_id:
		return {}
	if _bag.category_of(_instance_id) != "tool":
		return {}
	return stack


func reconcile() -> void:
	if active_tool().is_empty():
		holster()


func matches_tool(item_id: String) -> bool:
	var stack := active_tool()
	return not stack.is_empty() and stack.get("item_id") == item_id


func belongs_to(bag: Bag) -> bool:
	return bag != null and _bag == bag
