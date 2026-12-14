class_name InventoryToolEquipment
extends RefCounted

# Tool equipment references one live inventory instance. The shortcut cell is a
# lookup, not the identity: moving the tool to another cell keeps it carried,
# and a retired instance can never resolve to a replacement.

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")

enum Result { ACCEPTED, INVALID_SLOT, UNBOUND, NOT_TOOL }

var _bag: Bag
var _quickbar: Quickbar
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
	_instance_id = identity
	return Result.ACCEPTED


func holster() -> void:
	_instance_id = 0


func equipped_instance() -> int:
	return _instance_id


# Resolve on every use. The instance may have moved to another cell or the cell
# may now remember another object; the carried tool is still the same instance.
# A tool whose last shortcut reference is removed is holstered, so the Quickbar
# never hides an equipped object the player can no longer see.
func active_tool() -> Dictionary:
	if _instance_id <= 0 or _bag == null or _quickbar == null:
		return {}
	if _quickbar.slot_of_instance(_instance_id) < 0:
		return {}
	var stack := _quickbar.stack_of_instance(_instance_id)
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
