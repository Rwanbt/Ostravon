class_name InventoryQuickbar
extends RefCounted

# Nine universal shortcuts, each holding an ordered list of references. A cell
# never copies an object: an item reference is an inventory instance id, a
# weapon reference is one of the existing GunplayWeapon slots. The selected
# index is the object remembered for direct keys; the equipped object is owned
# by InventoryToolEquipment / GunplayWeapon and is never inferred from it.

const Bag = preload("res://systems/inventory/inventory_container.gd")

const SLOT_COUNT: int = 9
const NO_WEAPON: int = -1

enum Kind { EMPTY, ITEM, WEAPON }
enum Result { ACCEPTED, INVALID_SLOT, INVALID_INSTANCE, UNBOUND, INVALID_WEAPON, INVALID_POSITION }

var _bag: Bag
var _groups: Array = []
var _selected: Array[int] = []


func _init(bag: Bag) -> void:
	_bag = bag
	_groups.resize(SLOT_COUNT)
	_selected.resize(SLOT_COUNT)
	for index in range(SLOT_COUNT):
		_groups[index] = []
		_selected[index] = 0


# --- Legacy single-binding API: replaces the whole group. -------------------

func bind_slot(index: int, instance_id: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	if not _valid_item(instance_id):
		return Result.INVALID_INSTANCE
	_remove_reference(_item_ref(instance_id))
	_groups[index] = [_item_ref(instance_id)]
	_selected[index] = 0
	return Result.ACCEPTED


func bind_weapon(index: int, weapon_slot: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	if weapon_slot < 0:
		return Result.INVALID_WEAPON
	_remove_reference(_weapon_ref(weapon_slot))
	_groups[index] = [_weapon_ref(weapon_slot)]
	_selected[index] = 0
	return Result.ACCEPTED


# --- Multi-object API: appends without replacing. ---------------------------

func add_item(index: int, instance_id: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	if not _valid_item(instance_id):
		return Result.INVALID_INSTANCE
	return _add_reference(index, _item_ref(instance_id))


func add_weapon(index: int, weapon_slot: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	if weapon_slot < 0:
		return Result.INVALID_WEAPON
	return _add_reference(index, _weapon_ref(weapon_slot))


# Appends a reference returned by entry_at()/selected_entry().
func add_entry(index: int, entry: Dictionary) -> Result:
	if entry.is_empty():
		return Result.UNBOUND
	if _is_weapon(entry):
		return add_weapon(index, int(entry.get("weapon", -1)))
	return add_item(index, int(entry.get("item", 0)))


func remove_at(index: int, position: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	var group: Array = _groups[index]
	if position < 0 or position >= group.size():
		return Result.INVALID_POSITION
	var selected := _selected[index]
	group.remove_at(position)
	if group.is_empty():
		_selected[index] = 0
	elif position < selected:
		_selected[index] = selected - 1
	elif position == selected:
		_selected[index] = mini(position, group.size() - 1)
	return Result.ACCEPTED


func clear_slot(index: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	_groups[index] = []
	_selected[index] = 0
	return Result.ACCEPTED


# --- Selection and display --------------------------------------------------

func entry_count(index: int) -> int:
	if not _valid_slot(index):
		return 0
	return (_groups[index] as Array).size()


func entry_at(index: int, position: int) -> Dictionary:
	if not _valid_slot(index):
		return {}
	var group: Array = _groups[index]
	if position < 0 or position >= group.size():
		return {}
	return (group[position] as Dictionary).duplicate(true)


func selected(index: int) -> int:
	if not _valid_slot(index):
		return 0
	return _selected[index]


func selected_entry(index: int) -> Dictionary:
	return entry_at(index, selected(index))


func select(index: int, position: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	if position < 0 or position >= entry_count(index):
		return Result.INVALID_POSITION
	_selected[index] = position
	return Result.ACCEPTED


# @return the new position, wrapping in both directions.
func cycle(index: int, delta: int) -> int:
	if not _valid_slot(index):
		return 0
	var count := entry_count(index)
	if count <= 1:
		return selected(index)
	_selected[index] = posmod(_selected[index] + delta, count)
	return _selected[index]


# Reorders the selected reference inside its own group.
func rotate(index: int, delta: int) -> Result:
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	var group: Array = _groups[index]
	if group.size() <= 1:
		return Result.UNBOUND
	var from := _selected[index]
	var to := posmod(from + delta, group.size())
	var reference: Dictionary = group[from]
	group.remove_at(from)
	group.insert(to, reference)
	_selected[index] = to
	return Result.ACCEPTED


func kind(index: int) -> Kind:
	var entry := selected_entry(index)
	if entry.is_empty():
		return Kind.EMPTY
	return Kind.WEAPON if _is_weapon(entry) else Kind.ITEM


func has_entry(index: int) -> bool:
	return entry_count(index) > 0


# Selected item stack, live from the bag. Weapon entries return {}.
func resolve(index: int) -> Dictionary:
	var entry := selected_entry(index)
	if entry.is_empty() or not _is_item(entry):
		return {}
	return stack_of_instance(int(entry["item"]))


func weapon_slot(index: int) -> int:
	var entry := selected_entry(index)
	return int(entry["weapon"]) if not entry.is_empty() and _is_weapon(entry) else NO_WEAPON


func stack_of_instance(instance_id: int) -> Dictionary:
	if _bag == null or instance_id <= 0:
		return {}
	return _bag.slot(_bag.find_instance(instance_id))


func slot_of_instance(instance_id: int) -> int:
	var found := position_of_instance(instance_id)
	return int(found.x)


func position_of_instance(instance_id: int) -> Vector2i:
	if instance_id <= 0:
		return Vector2i(-1, -1)
	for index in range(SLOT_COUNT):
		var group: Array = _groups[index]
		for position in range(group.size()):
			var entry: Dictionary = group[position]
			if _is_item(entry) and int(entry["item"]) == instance_id:
				return Vector2i(index, position)
	return Vector2i(-1, -1)


func slot_of_weapon(weapon_slot: int) -> int:
	var found := position_of_weapon(weapon_slot)
	return int(found.x)


func position_of_weapon(weapon_slot: int) -> Vector2i:
	if weapon_slot < 0:
		return Vector2i(-1, -1)
	for index in range(SLOT_COUNT):
		var group: Array = _groups[index]
		for position in range(group.size()):
			var entry: Dictionary = group[position]
			if _is_weapon(entry) and int(entry["weapon"]) == weapon_slot:
				return Vector2i(index, position)
	return Vector2i(-1, -1)


# --- Group operations -------------------------------------------------------

# Swaps the two whole groups, including their remembered positions.
func exchange(source: int, destination: int) -> Result:
	if not _valid_slot(source) or not _valid_slot(destination):
		return Result.INVALID_SLOT
	if entry_count(source) == 0:
		return Result.UNBOUND
	var source_group: Array = _groups[source]
	var source_selected := _selected[source]
	_groups[source] = _groups[destination]
	_selected[source] = _selected[destination]
	_groups[destination] = source_group
	_selected[destination] = source_selected
	return Result.ACCEPTED


# Removes only invalid item references, keeps every other object and restores
# a valid selected index. Weapon references always survive.
func reconcile() -> void:
	for index in range(SLOT_COUNT):
		var group: Array = _groups[index]
		if group.is_empty():
			_selected[index] = 0
			continue
		var selected_ref: Dictionary = group[clampi(_selected[index], 0, group.size() - 1)]
		var kept: Array = []
		for entry: Dictionary in group:
			if _is_weapon(entry) or _valid_item(int(entry.get("item", 0))):
				kept.append(entry)
		if kept.size() == group.size():
			continue
		_groups[index] = kept
		if kept.is_empty():
			_selected[index] = 0
			continue
		var selected_position := _position_of_ref(kept, selected_ref)
		_selected[index] = selected_position if selected_position >= 0 \
			else mini(_selected[index], kept.size() - 1)


# --- Internals --------------------------------------------------------------

func _add_reference(index: int, reference: Dictionary) -> Result:
	# One reference lives in one cell: assigning it elsewhere moves the shortcut.
	_remove_reference(reference)
	var group: Array = _groups[index]
	group.append(reference)
	_selected[index] = group.size() - 1
	return Result.ACCEPTED


func _remove_reference(reference: Dictionary) -> void:
	for index in range(SLOT_COUNT):
		var group: Array = _groups[index]
		for position in range(group.size() - 1, -1, -1):
			if not _same_ref(group[position], reference):
				continue
			group.remove_at(position)
			if group.is_empty():
				_selected[index] = 0
			elif position < _selected[index]:
				_selected[index] = _selected[index] - 1
			elif position == _selected[index]:
				_selected[index] = mini(position, group.size() - 1)


func _position_of_ref(group: Array, reference: Dictionary) -> int:
	for position in range(group.size()):
		if _same_ref(group[position], reference):
			return position
	return -1


func _same_ref(left: Dictionary, right: Dictionary) -> bool:
	if int(left.get("kind", 0)) != int(right.get("kind", 0)):
		return false
	if _is_item(left):
		return int(left.get("item", 0)) == int(right.get("item", 0))
	return int(left.get("weapon", -1)) == int(right.get("weapon", -1))


func _item_ref(instance_id: int) -> Dictionary:
	return {"kind": Kind.ITEM, "item": instance_id}


func _weapon_ref(weapon_slot: int) -> Dictionary:
	return {"kind": Kind.WEAPON, "weapon": weapon_slot}


func _is_item(reference: Dictionary) -> bool:
	return int(reference.get("kind", 0)) == Kind.ITEM


func _is_weapon(reference: Dictionary) -> bool:
	return int(reference.get("kind", 0)) == Kind.WEAPON


func _valid_item(instance_id: int) -> bool:
	return _bag != null and instance_id > 0 and _bag.find_instance(instance_id) >= 0


func _valid_slot(index: int) -> bool:
	return index >= 0 and index < SLOT_COUNT
