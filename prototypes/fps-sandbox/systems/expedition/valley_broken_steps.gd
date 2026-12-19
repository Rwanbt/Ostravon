class_name ValleyBrokenSteps
extends Node3D

## Broken short access of the Scierie loading dock (Jalon A).
##
## The node lives in the Scierie building frame (local +Z = front/yard side).
## Before repair an interaction body fills the stair volume: it blocks walking
## through, answers aim rays and carries the explicit "repair: 2 wood" prompt.
## Repair debits exactly 2 lab_wood through the shared ConstructionResourceLedger
## (no tool, no refund path), swaps broken visuals for complete steps and turns
## the stair volume into walkable step collisions. State lasts for the session.

signal repaired_changed(repaired: bool)

const COST_ITEM := "lab_wood"
const ITEM_LABEL := "Bois"
const CLEARANCE_MARGIN := 0.55
const CLEARANCE_VERTICAL_MARGIN := 0.4
const RAIL_POST_HEIGHT := 0.9
const RAIL_HEIGHT := 0.72
const BROKEN_FRONT_MARGIN := 0.5
const REPAIRED_BODY_NAME := "RepairedSteps"
const INTERACTION_BODY_NAME := "StepsInteraction"

var _catalog: ItemCatalog
var _bag: InventoryContainer
var _ledger := ConstructionResourceLedger.new()
var _cost: Array[Dictionary] = []
var _center_x := 0.0
var _width := 1.7
var _top_z := 0.0
var _bottom_z := 0.0
var _height := 1.4
var _step_count := 8
var _step_rise := 0.18
var _step_run := 0.34
var _repaired := false
var _configured := false
var _interaction: StaticBody3D
var _repaired_body: StaticBody3D
var _broken_root: Node3D
var _repaired_root: Node3D
var _sign_label: Label3D


func configure(catalog: ItemCatalog, bag: InventoryContainer, stairs: Dictionary,
		repair_cost: int, wood: Material, dark_wood: Material, plank: Material) -> Error:
	if _configured or catalog == null or bag == null or repair_cost <= 0:
		return ERR_INVALID_PARAMETER
	_catalog = catalog
	_bag = bag
	if _ledger.configure(bag, catalog) != OK:
		return ERR_INVALID_PARAMETER
	_center_x = float(stairs.get("local_center_x", -3.25))
	_width = float(stairs.get("width", 1.7))
	_top_z = float(stairs.get("top_z", 7.4))
	_bottom_z = float(stairs.get("bottom_z", 10.12))
	_step_count = int(stairs.get("step_count", 8))
	_step_rise = float(stairs.get("step_rise", 0.18))
	_step_run = float(stairs.get("step_run", 0.34))
	var top_y := float(stairs.get("top_y", 0.0))
	var ground_y := float(stairs.get("ground_y", 0.0))
	_height = maxf(0.3, top_y - ground_y)
	_cost = [{"item_id": COST_ITEM, "quantity": repair_cost}]
	_build_broken(wood, dark_wood, plank)
	_build_repaired(wood, dark_wood, plank)
	_apply_initial_state()
	_configured = true
	return OK


func _build_broken(wood: Material, dark_wood: Material, plank: Material) -> void:
	_broken_root = Node3D.new()
	_broken_root.name = "BrokenVisual"
	add_child(_broken_root)
	var ground_local := -_height
	# Remaining splintered stubs on the lower steps.
	_add_box(_broken_root, "StubLow", Vector3(_center_x - _width * 0.17,
		ground_local + 0.07, _top_z + float(_step_count) * _step_run - _step_run * 0.5),
		Vector3(_width * 0.62, 0.14, _step_run), dark_wood)
	_add_box(_broken_root, "StubMid", Vector3(_center_x + _width * 0.20,
		ground_local + _step_rise * 1.55, _top_z + float(_step_count - 1) * _step_run - _step_run * 0.5),
		Vector3(_width * 0.45, 0.13, _step_run), dark_wood, Vector3(0.0, 0.0, 0.14))
	# Hanging broken stringer that makes the gap read from the yard.
	_add_box(_broken_root, "BrokenStringer", Vector3(_center_x - _width * 0.44,
		ground_local + _height * 0.35, _top_z + 0.75),
		Vector3(0.11, 0.16, 1.55), dark_wood, Vector3(-0.64, 0.0, 0.08))
	_add_box(_broken_root, "BrokenCrossBeam", Vector3(_center_x + _width * 0.18,
		ground_local + _step_rise * 2.2, _top_z + 0.62),
		Vector3(_width * 0.55, 0.12, 0.12), dark_wood, Vector3(0.0, 0.25, -0.35))
	# Loose planks fallen at the foot of the broken flight.
	_add_box(_broken_root, "FallenPlank0", Vector3(_center_x - 0.15, ground_local + 0.055,
		_bottom_z + 0.92), Vector3(1.25, 0.055, 0.2), plank, Vector3(0.0, 0.22, 0.02))
	_add_box(_broken_root, "FallenPlank1", Vector3(_center_x + 0.45, ground_local + 0.05,
		_bottom_z + 1.25), Vector3(1.05, 0.055, 0.2), plank, Vector3(0.0, -0.38, -0.02))
	# Discreet physical notice telling the destination before any wood is spent.
	var post_x := _center_x + _width * 0.5 + 0.62
	var post_z := _bottom_z + 0.78
	_add_box(_broken_root, "SignPost", Vector3(post_x, ground_local + 0.82, post_z),
		Vector3(0.11, 1.64, 0.11), dark_wood)
	_add_box(_broken_root, "SignBoard", Vector3(post_x, ground_local + 1.62, post_z + 0.02),
		Vector3(1.72, 0.62, 0.07), wood)
	_sign_label = Label3D.new()
	_sign_label.name = "ShortcutSign"
	_sign_label.text = "RACCOURCI DU STOCK\nMarches cassées — réparer : 2 bois"
	_sign_label.font_size = 44
	_sign_label.pixel_size = 0.0024
	_sign_label.outline_size = 6
	_sign_label.modulate = Color("fff0cf")
	_sign_label.position = Vector3(post_x, ground_local + 1.63, post_z + 0.08)
	_sign_label.width = 760.0
	_sign_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_broken_root.add_child(_sign_label)


func _build_repaired(wood: Material, dark_wood: Material, plank: Material) -> void:
	_repaired_root = Node3D.new()
	_repaired_root.name = "RepairedVisual"
	add_child(_repaired_root)
	_repaired_body = StaticBody3D.new()
	_repaired_body.name = REPAIRED_BODY_NAME
	_repaired_root.add_child(_repaired_body)
	var ground_local := -_height
	var bottom_local := ground_local - 0.25
	for step_index in range(1, _step_count + 1):
		var top_local := ground_local + _step_rise * float(step_index)
		var step_height := top_local - bottom_local
		var center_z := _top_z + float(_step_count - step_index) * _step_run + _step_run * 0.5
		var center := Vector3(_center_x, (top_local + bottom_local) * 0.5, center_z)
		var size := Vector3(_width, step_height, _step_run + 0.012)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = "StepMesh%02d" % step_index
		var box := BoxMesh.new()
		box.size = size
		box.material = wood if step_index % 2 == 0 else plank
		mesh_instance.mesh = box
		mesh_instance.position = center
		_repaired_body.add_child(mesh_instance)
		var collision := CollisionShape3D.new()
		collision.name = "StepShape%02d" % step_index
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		collision.position = center
		_repaired_body.add_child(collision)
	# Visual treads on each step top and sloped handrails (no collision on rails
	# so a player can never be wedged between a rail and a tread).
	for step_index in range(1, _step_count + 1):
		var top_local := ground_local + _step_rise * float(step_index)
		var center_z := _top_z + float(_step_count - step_index) * _step_run + _step_run * 0.5
		_add_box(_repaired_root, "Tread%02d" % step_index,
			Vector3(_center_x, top_local + 0.02, center_z),
			Vector3(_width + 0.04, 0.05, _step_run + 0.03), plank)
	_add_stair_rails(dark_wood)


func _add_stair_rails(dark_wood: Material) -> void:
	var ground_local := -_height
	var run := float(_step_count) * _step_run
	var slope_angle := atan2(_height, run)
	var slope_length := sqrt(run * run + _height * _height)
	var mid_z := _top_z + run * 0.5
	var mid_y := ground_local + _height * 0.5 + RAIL_HEIGHT
	for side: float in [-1.0, 1.0]:
		var rail_x := _center_x + side * (_width * 0.5 + 0.05)
		for post_offset: float in [0.12, run - 0.12]:
			var post_z := _top_z + post_offset
			var post_base := ground_local + _height * (1.0 - post_offset / run)
			_add_box(_repaired_root, "StairPost", Vector3(rail_x, post_base + RAIL_POST_HEIGHT * 0.5, post_z),
				Vector3(0.07, RAIL_POST_HEIGHT, 0.07), dark_wood)
		_add_box(_repaired_root, "StairHandrail", Vector3(rail_x, mid_y, mid_z),
			Vector3(0.08, 0.09, slope_length), dark_wood, Vector3(slope_angle, 0.0, 0.0))


func _build_interaction_body() -> void:
	_interaction = StaticBody3D.new()
	_interaction.name = INTERACTION_BODY_NAME
	_interaction.collision_layer = 1
	_interaction.collision_mask = 0
	add_child(_interaction)
	var depth := (_bottom_z - _top_z) + BROKEN_FRONT_MARGIN * 2.0
	var collision := CollisionShape3D.new()
	collision.name = "StairVolume"
	var shape := BoxShape3D.new()
	shape.size = Vector3(_width + 0.3, _height, depth)
	collision.shape = shape
	collision.position = Vector3(_center_x, -_height * 0.5,
		(_top_z + _bottom_z) * 0.5 + BROKEN_FRONT_MARGIN * 0.5)
	_interaction.add_child(collision)


func _apply_initial_state() -> void:
	_build_interaction_body()
	_configure_repaired(false)


func _configure_repaired(enabled: bool) -> void:
	_repaired_root.visible = enabled
	for child: Node in _repaired_body.get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", not enabled)
	_repaired_body.collision_layer = 1 if enabled else 0
	_repaired_body.collision_mask = 0


func is_repaired() -> bool:
	return _repaired


func repair_cost() -> Array[Dictionary]:
	return _cost.duplicate(true)


func repair_cost_text() -> String:
	var parts: Array[String] = []
	for raw: Variant in _cost:
		var entry: Dictionary = raw
		var item_id := str(entry["item_id"])
		var label := ITEM_LABEL
		if _catalog != null:
			var definition := _catalog.definition(item_id)
			if not definition.is_empty():
				label = str(definition.get("display_name", item_id))
		parts.append("%s ×%d" % [label, int(entry["quantity"])])
	return " · ".join(parts)


func owns_collider(collider: Object) -> bool:
	var node := collider as Node
	while node != null:
		if node == _interaction:
			return node.is_visible_in_tree() and node.collision_layer != 0
		node = node.get_parent()
	return false


func prompt_text() -> String:
	if not _configured or _repaired:
		return ""
	var text := "Marches cassées — Réparer : %s — accès direct au stock" % repair_cost_text()
	if not _ledger.can_afford(_cost):
		text += " (bois insuffisant)"
	return InputBindings.format_prompt("%s — {interact}" % text)


# Player capsule clearance: the repaired steps must not materialise where the
# character stands. Distances are measured in the Scierie frame.
func is_player_clear(player: Node3D) -> bool:
	if player == null:
		return true
	var local := to_local(player.global_position)
	if local.x < _center_x - _width * 0.5 - CLEARANCE_MARGIN:
		return true
	if local.x > _center_x + _width * 0.5 + CLEARANCE_MARGIN:
		return true
	if local.z < _top_z - CLEARANCE_MARGIN or local.z > _bottom_z + CLEARANCE_MARGIN:
		return true
	if local.y < -_height - CLEARANCE_VERTICAL_MARGIN or local.y > CLEARANCE_VERTICAL_MARGIN:
		return true
	return false


# World-space bounds of the stair volume for checking placed construction pieces.
func world_bounds() -> AABB:
	var min_local := Vector3(_center_x - _width * 0.5 - 0.25, -_height - 0.2, _top_z - 0.25)
	var max_local := Vector3(_center_x + _width * 0.5 + 0.25, 0.3,
		_bottom_z + BROKEN_FRONT_MARGIN + 0.25)
	var bounds := AABB(to_global(min_local), Vector3.ZERO)
	for index in range(8):
		var corner := Vector3(
			min_local.x if (index & 1) == 0 else max_local.x,
			min_local.y if (index & 2) == 0 else max_local.y,
			min_local.z if (index & 4) == 0 else max_local.z)
		bounds = bounds.expand(to_global(corner))
	return bounds


func can_repair(player: Node3D, extra_clearance: Callable = Callable()) -> Dictionary:
	if not _configured:
		return {"ok": false, "reason": "NOT_CONFIGURED"}
	if _repaired:
		return {"ok": false, "reason": "ALREADY_REPAIRED"}
	if not is_player_clear(player):
		return {"ok": false, "reason": "BLOCKED"}
	if extra_clearance.is_valid() and not bool(extra_clearance.call(world_bounds())):
		return {"ok": false, "reason": "BLOCKED"}
	if not _ledger.can_afford(_cost):
		return {"ok": false, "reason": "MISSING_RESOURCES"}
	return {"ok": true, "reason": "READY"}


# Atomic commit: every refusal is decided before state or bag mutation. A
# second call after success returns ALREADY_REPAIRED without any debit.
func try_repair(player: Node3D, extra_clearance: Callable = Callable()) -> Dictionary:
	var decision := can_repair(player, extra_clearance)
	if not bool(decision["ok"]):
		return {"ok": false, "reason": str(decision["reason"]), "spent": []}
	if not _ledger.debit(_cost):
		return {"ok": false, "reason": "MISSING_RESOURCES", "spent": []}
	_repaired = true
	_broken_root.visible = false
	_configure_repaired(true)
	if _interaction != null:
		_interaction.collision_layer = 0
		for child: Node in _interaction.get_children():
			if child is CollisionShape3D:
				(child as CollisionShape3D).set_deferred("disabled", true)
	repaired_changed.emit(true)
	return {"ok": true, "reason": "REPAIRED", "spent": _cost.duplicate(true)}


func _add_box(parent: Node3D, node_name: String, at: Vector3, size: Vector3,
		material: Material, rotation_rad: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	instance.mesh = box
	instance.position = at
	instance.rotation = rotation_rad
	parent.add_child(instance)
	return instance
