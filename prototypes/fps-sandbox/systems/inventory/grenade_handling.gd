class_name GrenadeHandling
extends RefCounted

# Single owner of the grenade in hand. The bag keeps the stacks; this object
# only references an existing one, so drawing never duplicates an object and a
# throw removes exactly the unit that was held.

const Bag = preload("res://systems/inventory/inventory_container.gd")

enum Result { ACCEPTED, NO_GRENADE, UNBOUND }

const CATEGORY := "grenade"

var _bag: Bag
var _instance_id: int = 0
var _item_id: String = ""


func _init(bag: Bag) -> void:
	_bag = bag


# First grenade stack in the bag, or -1. The bag order decides which one the
# hand finds first, so the player can rearrange the bag to choose.
func find_first() -> int:
	if _bag == null:
		return -1
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if stack.is_empty():
			continue
		if _bag.category_of(int(stack["instance_id"])) == CATEGORY:
			return index
	return -1


func draw() -> Result:
	if _bag == null:
		return Result.UNBOUND
	var index := find_first()
	if index < 0:
		return Result.NO_GRENADE
	var stack := _bag.slot(index)
	_instance_id = int(stack["instance_id"])
	_item_id = str(stack["item_id"])
	return Result.ACCEPTED


func holster() -> void:
	_instance_id = 0
	_item_id = ""


# Resolve on every use: a stale reference cannot show a replacement stack.
func held() -> Dictionary:
	if _instance_id == 0 or _bag == null:
		return {}
	var index := _bag.find_instance(_instance_id)
	if index < 0:
		return {}
	var stack := _bag.slot(index)
	if stack.is_empty() or str(stack.get("item_id", "")) != _item_id:
		return {}
	return stack


func holds_grenade() -> bool:
	return not held().is_empty()


func item_id() -> String:
	return _item_id


# The thrown grenade leaves the bag; the next one is drawn on demand.
func consume() -> bool:
	if not holds_grenade():
		holster()
		return false
	var index := _bag.find_instance(_instance_id)
	var removed: Dictionary = _bag.remove(index)
	holster()
	return not removed.is_empty()
