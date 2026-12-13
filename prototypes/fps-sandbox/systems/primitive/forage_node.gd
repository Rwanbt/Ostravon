extends StaticBody3D

# Fiber plant: a visible tuft the player gathers with E. The grant uses the
# inventory's own resource primitive, and the patch is only depleted after the
# bag accepted the units, so a refused pickup duplicates nothing.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const PLANT_PATH := "res://assets/objects/ostravon-fiber-plant-v01.glb"
# Harvested tuft: the same model is kept, shortened, so the change reads as a
# cut plant rather than a vanished object.
const STUBBLE_SCALE_Y := 0.38

var _catalog: Catalog
var _item_id: String = ""
var _per_pick: int = 0
var _capacity: int = 0
var _remaining: int = 0
var _respawn_seconds: float = 0.0
var _respawn_left: float = 0.0
var _visual: Node3D
var _model: Node3D
var _label: Label3D
var _display_name: String = ""


func configure(catalog: Catalog, item_id: String, per_pick: int, capacity: int,
		respawn_seconds: float) -> Error:
	if _capacity > 0:
		return ERR_ALREADY_IN_USE
	if catalog == null or per_pick <= 0 or capacity <= 0:
		return ERR_INVALID_PARAMETER
	if not is_finite(respawn_seconds) or respawn_seconds < 0.0:
		return ERR_INVALID_PARAMETER
	var definition := catalog.definition(item_id)
	if definition.get("category", "") != "resource":
		return ERR_INVALID_DATA
	_catalog = catalog
	_item_id = item_id
	_per_pick = per_pick
	_capacity = capacity
	_remaining = capacity
	_respawn_seconds = respawn_seconds
	_display_name = str(definition["display_name"])
	_build_visual()
	return OK


func remaining() -> int:
	return _remaining


func prompt_text() -> String:
	if _remaining <= 0:
		return "%s — épuisé" % _display_name
	return "%s — E pour cueillir" % _display_name


# Housekeeping only; the label and the tuft follow the remaining stock.
func refresh() -> void:
	if _visual == null or _label == null:
		return
	if _model != null:
		_model.visible = true
		_model.scale = Vector3(1.0, STUBBLE_SCALE_Y, 1.0) if _remaining <= 0 else Vector3.ONE
	else:
		_visual.visible = _remaining > 0
	if _remaining > 0:
		_label.text = "%s\n%d restant(s)" % [_display_name, _remaining]
	else:
		_label.text = "%s\népuisé" % _display_name


# @pre The caller checked reach and visibility. Returns the number of units the
# bag accepted, which is also the number removed from the patch.
func take(bag: Bag, new_instance_id: int) -> int:
	if _remaining <= 0 or bag == null:
		return 0
	var granted := 0
	var candidate := new_instance_id
	for _unit in range(mini(_per_pick, _remaining)):
		if bag.grant_resource_unit(_item_id, candidate) != Bag.Result.ACCEPTED:
			break
		granted += 1
		candidate += 1
	if granted <= 0:
		return 0
	_remaining -= granted
	if _remaining <= 0 and _respawn_seconds > 0.0:
		_respawn_left = _respawn_seconds
	refresh()
	return granted


func respawn_left() -> float:
	return _respawn_left


func advance(delta: float) -> bool:
	if _remaining > 0 or _respawn_seconds <= 0.0:
		return false
	if not is_finite(delta) or delta <= 0.0:
		return false
	_respawn_left = maxf(0.0, _respawn_left - delta)
	if _respawn_left > 0.0:
		return false
	_remaining = _capacity
	refresh()
	return true


func _build_visual() -> void:
	collision_mask = 0
	_visual = Node3D.new()
	_visual.name = "FiberPlant"
	add_child(_visual)
	_model = _load_model()
	if _model != null:
		_visual.add_child(_model)
	else:
		_build_fallback_tufts()
	var shape := SphereShape3D.new()
	shape.radius = 0.5
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, 0.42, 0)
	add_child(collision)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.0032
	_label.position = Vector3(0, 1.15, 0)
	add_child(_label)
	refresh()


func _load_model() -> Node3D:
	if not ResourceLoader.exists(PLANT_PATH):
		return null
	var scene := load(PLANT_PATH) as PackedScene
	if scene == null:
		return null
	return scene.instantiate() as Node3D


# Kept so a missing import degrades to the previous readable tuft.
func _build_fallback_tufts() -> void:
	for offset: Vector3 in [Vector3(0, 0.45, 0), Vector3(0.28, 0.32, 0.1),
			Vector3(-0.26, 0.30, -0.08)]:
		var tuft := SphereMesh.new()
		tuft.radius = 0.34
		tuft.height = 0.62
		tuft.material = _material(Color("5f7a45"))
		var mesh := MeshInstance3D.new()
		mesh.mesh = tuft
		mesh.position = offset
		_visual.add_child(mesh)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
