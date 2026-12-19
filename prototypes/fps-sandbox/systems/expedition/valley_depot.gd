class_name ValleyDepot
extends StaticBody3D

## Single shared cut-plank stock of the Scierie (Jalon A).
##
## The authoritative stock is one real InventoryContainer holding `lab_wood`
## units. Withdrawals move units into the player bag through the existing
## transfer_item_auto transaction: a full bag, an out-of-reach aim or an
## obstacle yields zero transfer, and accepted units are exactly the units
## removed from the stock and hidden from the visible pile. Nothing refills the
## stock during the session.

const ITEM_ID := "lab_wood"
const STOCK_CAPACITY := 1
const STOCK_WEIGHT_GRAMS := 1000000
const FIRST_STACK_INSTANCE_ID := 680000
const STOCK_SLOTS_EXPECTED := 1
const PILE_SIZE := Vector3(2.0, 0.8, 1.0)
const PLANK_ROWS := 4
const PLANK_SIZE := Vector3(1.74, 0.07, 0.19)
const PLANK_LAYER_GAP := 0.085
const PLANK_FIRST_Y := 0.085
const PLANK_Z_STEP := 0.22
const PLANK_Z_CENTER := 0.33

var _catalog: ItemCatalog
var _stock: InventoryContainer
var _planks: Array[MeshInstance3D] = []
var _initial_count := 0
var _configured := false


func configure(catalog: ItemCatalog, plank_count: int, wood: Material) -> Error:
	if _configured or catalog == null or plank_count <= 0:
		return ERR_INVALID_PARAMETER
	var stock := InventoryContainer.new()
	if stock.configure(catalog, STOCK_CAPACITY, STOCK_WEIGHT_GRAMS) != OK:
		return ERR_INVALID_PARAMETER
	var inserted := stock.insert(0, FIRST_STACK_INSTANCE_ID, ITEM_ID, plank_count)
	if inserted != InventoryContainer.Result.ACCEPTED:
		return ERR_INVALID_DATA
	_catalog = catalog
	_stock = stock
	_initial_count = plank_count
	_build_visual(wood)
	_configured = true
	_refresh_visuals()
	return OK


func _build_visual(wood: Material) -> void:
	collision_layer = 1
	collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = PILE_SIZE
	var collision := CollisionShape3D.new()
	collision.name = "PileShape"
	collision.shape = shape
	collision.position = Vector3(0.0, PILE_SIZE.y * 0.5, 0.0)
	add_child(collision)
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = PLANK_SIZE
	plank_mesh.material = wood
	for index in range(_initial_count):
		var plank := MeshInstance3D.new()
		plank.name = "Plank%02d" % index
		plank.mesh = plank_mesh
		var row := index % PLANK_ROWS
		var layer := int(index / PLANK_ROWS)
		plank.position = Vector3(0.0, PLANK_FIRST_Y + float(layer) * PLANK_LAYER_GAP,
			-PLANK_Z_CENTER + float(row) * PLANK_Z_STEP)
		plank.rotation.y = 0.025 if (index + layer) % 2 == 0 else -0.018
		add_child(plank)
		_planks.append(plank)


func initial_count() -> int:
	return _initial_count


func stock_quantity() -> int:
	if _stock == null:
		return 0
	var total := 0
	for index in range(_stock.capacity()):
		var stack := _stock.slot(index)
		if not stack.is_empty() and str(stack.get("item_id", "")) == ITEM_ID:
			total += int(stack.get("quantity", 0))
	return total


func stock_container() -> InventoryContainer:
	return _stock


## Moves at most `requested` planks into `destination`. Returns the exact
## number of units accepted by the bag, between 0 and min(requested, stock).
## The transfer is refused atomically by InventoryContainer when the bag is
## full or too heavy, so no partial bookkeeping is ever invented here.
func withdraw_quantity(destination: InventoryContainer, requested: int,
		new_instance_id: int) -> int:
	if not _configured or destination == null or requested <= 0:
		return 0
	var available := stock_quantity()
	var limit := mini(requested, available)
	for amount in range(limit, 0, -1):
		var result := _stock.transfer_item_auto(destination, ITEM_ID, amount, new_instance_id)
		if result == InventoryContainer.Result.ACCEPTED:
			_refresh_visuals()
			return amount
	return 0


## Player-facing E press: takes as many planks as the bag can accept, up to the
## remaining stock. Returns the accepted count (0 means nothing transferred).
func withdraw_for_player(destination: InventoryContainer, new_instance_id: int) -> int:
	var definition := _catalog.definition(ITEM_ID) if _catalog != null else {}
	var max_stack := int(definition.get("max_stack", 20))
	return withdraw_quantity(destination, mini(stock_quantity(), max_stack), new_instance_id)


func _refresh_visuals() -> void:
	var remaining := stock_quantity()
	for index in range(_planks.size()):
		_planks[index].visible = index < remaining


func prompt_text() -> String:
	if stock_quantity() <= 0:
		return "Stock de planches — vide"
	return InputBindings.format_prompt(
		"Stock de planches — %d/%d bois — {interact} prendre" % [stock_quantity(), _initial_count])
