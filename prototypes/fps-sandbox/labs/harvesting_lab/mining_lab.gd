extends Node3D

# FP-1 mining lab: stone and iron deposits worked with the manual pickaxe.
# Extraction only detaches a fragment onto the ground; the bag is credited by the
# recovery step through the existing world item field. The two phases stay
# separate, so a strike can never duplicate an item.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Equipment = preload("res://systems/inventory/inventory_tool_equipment.gd")
const ToolView = preload("res://labs/harvesting_lab/tool_view.gd")
const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")
const FragmentFall = preload("res://systems/inventory/physical_resource_body.gd")
const Feedback = preload("res://systems/harvesting/harvest_feedback.gd")
const WorldField = preload("res://systems/inventory/world_item_field.gd")
const InventoryOverlay = preload("res://ui/inventory/inventory_overlay.gd")
const PauseMenu = preload("res://ui/menus/pause_menu.gd")
const Harvest = preload("res://systems/harvesting/harvest_transaction.gd")

const REACH_METERS: float = Harvest.REACH_METERS
const PICKAXE_ID := "lab_pickaxe"
const PRIMITIVE_PICKAXE_ID := "primitive_pickaxe"
const SIGHT_MASK := ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS
const FRAGMENT_DROP_HEIGHT := 0.16
const DEBUG_KEY := KEY_F9
const USE_TOOL: StringName = &"fire"

# Iron resists more: three strikes on the same cell against one for stone. The
# swing cadence is identical for every material, and a mining deposit never
# regenerates: an exhausted deposit stays exhausted. Both minerals use the same
# cellular system; the second stone deposit is the older embedded-chip model
# kept as reference.
const SWING_INTERVAL := 0.6
const LAYOUTS: Array[Dictionary] = [
	{"resource": "lab_stone", "asset": "ostravon-stone-cell-deposit", "capacity": 24,
		"strikes": 1, "positions": [Vector3(2.2, 0, 0.6)]},
	{"resource": "lab_stone", "asset": "ostravon-stone-deposit", "capacity": 10,
		"strikes": 1, "positions": [Vector3(-2.4, 0, 0.6)]},
	{"resource": "lab_iron_ore", "asset": "ostravon-fer-cellulaire-v01", "capacity": 23,
		"strikes": 3, "positions": [Vector3(0, 0, -4)]},
]

var _catalog := Catalog.new()
var _bag: Bag
var _equipment: Equipment
var _view: ToolView
var _feedback: Feedback
var _world: WorldField
var _harvest := Harvest.new()
var _next_instance_id := 100
var _cooldown := 0.0
var _ready_for_input := false
var _strike_requested := false
var _striking_instance := 0
var _impact_pending := false


@onready var _player: FpsController = $Player
@onready var _local_input: LocalFpsInput = $Player/LocalInput
@onready var _instructions: Label = $Hud/Instructions
@onready var _status: Label = $Hud/Status
@onready var _deposit_prompt: Label = $Hud/DepositPrompt


func _ready() -> void:
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		_status.text = "Catalogue introuvable."
		return
	if not _spawn_deposits():
		_status.text = "Initialisation des gisements impossible."
		return
	_build_world_field()
	var weapon := _player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.set_equipped(false)
	_player.set_spawn_transform($Spawn.global_transform)
	_local_input.activate()
	_view = ToolView.new()
	_player.first_person_camera.add_child(_view)
	_view.setup(_player)
	_view.impact.connect(_on_tool_impact)
	_feedback = Feedback.new()
	_feedback.name = "HarvestFeedback"
	add_child(_feedback)
	_feedback.bind_camera(_player.first_person_camera)
	_ready_for_input = _build_inventory(weapon)
	if not _ready_for_input:
		_status.text = "Initialisation du sac impossible."


func _build_inventory(weapon: GunplayWeapon, profile: Dictionary = {}) -> bool:
	var pause := PauseMenu.new()
	pause.setup(_local_input, null)
	add_child(pause)
	var inventory := InventoryOverlay.new()
	inventory.name = "MiningInventory"
	inventory.setup(_local_input, pause, null, weapon, _world, _catalog)
	inventory.setup_tool_lab(_view, PICKAXE_ID)
	if not profile.is_empty():
		var items: Array[Dictionary] = []
		for entry: Dictionary in profile.get("items", []):
			items.append(entry)
		inventory.configure_starting_load(items, int(profile.get("max_weight_grams", 0)))
	add_child(inventory)
	_bag = inventory.inventory_bag()
	_equipment = inventory.tool_equipment()
	return _bag != null and _equipment != null


func _build_world_field() -> void:
	_world = WorldField.new()
	_world.name = "MiningFragments"
	_world.setup(_local_input, _player.first_person_camera, _player.get_rid(),
		_player.global_position, _catalog, _player, false)
	add_child(_world)


func _alternate_pickaxe_id() -> String:
	return PRIMITIVE_PICKAXE_ID


func _spawn_deposits() -> bool:
	for layout: Dictionary in LAYOUTS:
		for position: Vector3 in layout["positions"]:
			var node := ResourceNode.new()
			# No regeneration parameter: mining deposits are finite for the session.
			if node.configure(_catalog, layout["resource"], PICKAXE_ID, layout["capacity"],
					0.0, str(layout["asset"]), _alternate_pickaxe_id()) != OK:
				node.free()
				return false
			$Resources.add_child(node)
			node.position = position
			node.strikes_per_cell = int(layout["strikes"])
	return true


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == DEBUG_KEY:
		_toggle_debug()
		get_viewport().set_input_as_handled()
		return
	if _ready_for_input and _local_input.is_captured() \
			and _active_pickaxe_matches() \
			and event.is_action_pressed(USE_TOOL, false, true):
		_strike_requested = true
		get_viewport().set_input_as_handled()


func _active_pickaxe_matches() -> bool:
	if _equipment == null:
		return false
	var item_id := str(_equipment.active_tool().get("item_id", ""))
	return item_id == PICKAXE_ID or item_id == PRIMITIVE_PICKAXE_ID


func _swing() -> void:
	if _cooldown > 0.0 or not _local_input.is_captured():
		return
	if not _active_pickaxe_matches():
		_status.text = "Équipez une pioche (touche 6 ou 1–9)."
		return
	if _view.swing():
		_striking_instance = _equipment.active_tool()["instance_id"]
		_cooldown = SWING_INTERVAL
		_feedback.swing()


func _on_tool_impact() -> void:
	_impact_pending = true


func _resolve_impact() -> void:
	_impact_pending = false
	if not _local_input.is_captured() \
			or _equipment.active_tool().get("instance_id", 0) != _striking_instance:
		return
	var hit := _deposit_hit()
	if not hit.is_empty():
		_extract(hit)


# The world field already resolves the camera the player really looks through
# (first or third person) and measures reach from the character: mining uses the
# same machinery as the pickup, so both views aim and reach the same way.
func _deposit_hit() -> Dictionary:
	var hit := _world.tool_hit(REACH_METERS)
	if not hit.is_empty():
		return hit
	var sight := _world.aim_sight()
	if sight.is_empty():
		return {}
	return _tolerant_hit(sight["origin"], sight["forward"], sight["eye"])


# The manifest collision covers only the residual core of a deposit, so a strike
# on the visible shell would miss. The aim forgives a near miss on the model
# bounds, never through an obstacle: the sight line must stay clear.
func _tolerant_hit(origin: Vector3, direction: Vector3, eye: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for child: Node in $Resources.get_children():
		var node := child as ResourceNode
		if node == null:
			continue
		var contact := node.aim_hit(origin, direction,
			origin.distance_to(eye) + REACH_METERS + 0.30)
		if contact.is_empty():
			continue
		var distance: float = origin.distance_to(contact["position"])
		var point: Vector3 = contact["position"]
		if distance >= best_distance or eye.distance_to(point) > REACH_METERS \
				or not _sight_clear(origin, point, node) or not _sight_clear(eye, point, node):
			continue
		best = contact
		best_distance = distance
	return best


func _sight_clear(origin: Vector3, point: Vector3, node: ResourceNode) -> bool:
	var query := PhysicsRayQueryParameters3D.create(origin, point, SIGHT_MASK,
		[_player.get_rid(), node.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# The reserve is decremented by the extraction only, when a cell finally
# detaches. Nothing is credited to the bag: the material falls, then waits on
# the ground for a separate recovery.
func _extract(hit: Dictionary) -> void:
	var node := hit.get("collider") as ResourceNode
	if node == null:
		_status.text = "Aucun gisement à portée."
		return
	if _equipment == null or not node.deposit.accepts_tool(_equipment.active_tool().get("item_id", "")):
		_status.text = "Outil incompatible — pioche requise."
		return
	if node.deposit.is_depleted():
		node.refresh_visual()
		_status.text = "Gisement épuisé."
		return
	var impact: Vector3 = hit["position"]
	var distance := _resolved_distance(hit, impact)
	if distance > REACH_METERS:
		_status.text = "Trop loin."
		return
	var shape_index := int(hit.get("shape", -1))
	var outcome := node.strike_cell(impact, shape_index)
	if not bool(outcome.get("hit", false)):
		# Base rubble, empty air, or a near miss far from every cell: the swing
		# lands nowhere and must not damage or fake a hit on a cell.
		return
	var material := _material_of(node)
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	node.refresh_visual()
	if not bool(outcome["detached"]):
		_feedback.strike(impact, normal, material)
		_status.text = "Coup porté — %d/%d pour détacher la cellule" % [
			int(outcome["progress"]), node.strikes_per_cell]
		return
	_feedback.detach(impact, normal, material)
	if not _collect(node, impact, normal, true):
		return
	# Cells that came down with the support each yield one resource: the strike
	# that caused the collapse was already validated for reach and visibility.
	var fallen: Array = outcome.get("collapsed", [])
	if not fallen.is_empty():
		_feedback.collapse(fallen, material)
	for at: Vector3 in fallen:
		_collect(node, at, normal, false)
	if not fallen.is_empty():
		_status.text = "Effondrement — %d cellule(s) sont tombées." % fallen.size()


func _material_of(node: ResourceNode) -> StringName:
	var id: String = node.deposit.resource_id()
	if id == "lab_iron_ore":
		return Feedback.IRON
	if id == "lab_wood":
		return Feedback.WOOD
	return Feedback.STONE


# Reach is measured from the character's eye, whichever view is active.
func _resolved_distance(hit: Dictionary, point: Vector3) -> float:
	var measured := float(hit.get("distance", -1.0))
	if measured >= 0.0:
		return measured
	var sight := _world.aim_sight()
	var eye: Vector3 = sight.get("eye", point)
	return eye.distance_to(point)


# One resource per detached cell, never credited before the pickup.
func _collect(node: ResourceNode, spawn_at: Vector3, normal: Vector3,
		reach_checked: bool) -> bool:
	var distance := 0.0 if not reach_checked else _resolved_distance({}, spawn_at)
	match _harvest.extract(_equipment, node.deposit, distance, true):
		Harvest.Result.ACCEPTED:
			_launch_fragment(node, spawn_at, normal)
			return true
		Harvest.Result.DEPLETED:
			node.refresh_visual()
			_status.text = "Gisement épuisé."
		_:
			_status.text = "Extraction impossible."
	return false


# The material is launched just outside the surface it came from, so it never
# appears inside the rock, and physics carries it where the player can reach it.
func _launch_fragment(node: ResourceNode, impact: Vector3, normal: Vector3) -> void:
	var item_id: String = node.deposit.resource_id()
	_next_instance_id += 1
	var outward := Vector3(normal.x, 0.0, normal.z)
	if outward.length_squared() < 0.0004:
		outward = Vector3(impact.x - node.global_position.x, 0.0,
			impact.z - node.global_position.z)
	if outward.length_squared() < 0.0004:
		outward = Vector3(0, 0, 1)
	outward = outward.normalized()
	# Start outside the silhouette whatever the impact depth: a strike caught in
	# a hollow must never launch the material from inside the rock.
	var radial := Vector2(impact.x - node.global_position.x,
		impact.z - node.global_position.z).length()
	var push := maxf(0.30, node.footprint_radius() - radial + 0.20)
	var fall := FragmentFall.new()
	add_child(fall)
	fall.settled.connect(_settle_fragment.bind(fall, item_id, _next_instance_id, node))
	fall.launch(item_id, impact + outward * push + Vector3.UP * 0.05, outward)
	_status.text = "Cellule détachée — le fragment tombe."


# Structural debug (F9 or --mining-debug): ids, anchors, support links and the
# real collisions of every deposit.
func _toggle_debug() -> void:
	var enabled := true
	for child: Node in $Resources.get_children():
		var node := child as ResourceNode
		if node != null and node.debug_draw:
			enabled = false
	for child: Node in $Resources.get_children():
		var node := child as ResourceNode
		if node != null:
			node.set_debug_draw(enabled)
	_status.text = "Debug structurel : %s" % ("activé" if enabled else "désactivé")


func _settle_fragment(at: Vector3, fall: RigidBody3D, item_id: String, instance_id: int,
		node: ResourceNode) -> void:
	_feedback.landing(at)
	var carrier := Bag.new()
	if carrier.configure(_catalog, 1, Bag.MAX_WEIGHT_GRAMS) != OK \
			or carrier.insert(0, instance_id, item_id, 1) != Bag.Result.ACCEPTED:
		_status.text = "Fragment impossible à créer."
		fall.queue_free()
		return
	# The falling body is adopted as the world object: it keeps rolling and
	# sleeping with the others, and is never converted into a static one.
	var resting := _resting_position(at, node)
	if resting != at:
		fall.global_position = resting
		fall.linear_velocity = Vector3.ZERO
		fall.angular_velocity = Vector3.ZERO
		fall.reset_physics_interpolation()
	if _world.request_drop(carrier, instance_id, resting, fall) <= 0:
		_status.text = "Pas de place au sol pour le fragment."
		fall.queue_free()
		return
	_status.text = "Fragment de %s au sol — ramasser avec E." \
		% str(_catalog.definition(item_id)["display_name"]).to_lower()


# Physics has already resolved the pile: the pickup keeps the resting position,
# so fragments accumulate on each other instead of being forced onto one floor
# line. Only a body that fell out of the world is brought back to the ground.
func _resting_position(at: Vector3, node: ResourceNode) -> Vector3:
	if at.y > node.global_position.y + 4.0 or at.y < node.global_position.y - 2.0:
		return _ground_below(Vector3(at.x, node.global_position.y + 2.0, at.z), node)
	return at


# The pickup lands on the floor below the resting fragment, never inside
# geometry, so it is always reachable.
func _ground_below(at: Vector3, node: ResourceNode) -> Vector3:
	var probe_from := Vector3(at.x, at.y + 2.0, at.z)
	var probe_to := Vector3(at.x, node.global_position.y - 8.0, at.z)
	var query := PhysicsRayQueryParameters3D.create(probe_from, probe_to, 1,
		[_player.get_rid(), node.get_rid()])
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	var height := float(ground["position"].y) if not ground.is_empty() else node.global_position.y
	return Vector3(at.x, height + FRAGMENT_DROP_HEIGHT, at.z)


func _physics_process(delta: float) -> void:
	if not _ready_for_input:
		return
	for child: Node in $Resources.get_children():
		var node := child as ResourceNode
		if node != null:
			node.advance(delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	if _impact_pending:
		_resolve_impact()
	if _strike_requested:
		_strike_requested = false
		_swing()
	_deposit_prompt.text = _prompt_text() if _local_input.is_captured() else ""


func _prompt_text() -> String:
	var hit := _deposit_hit()
	var node := hit.get("collider") as ResourceNode
	if node == null:
		return ""
	var deposit := node.deposit
	var tool := _catalog.definition(deposit.required_tool_id())
	var active_item := str(_equipment.active_tool().get("item_id", "")) if _equipment != null else ""
	var compatible := deposit.accepts_tool(active_item)
	var state := node.cell_state(hit["position"], int(hit.get("shape", -1)))
	var text := "%s | %d/%d cellules | Outil : %s — %s" % [
		_catalog.definition(deposit.resource_id())["display_name"],
		deposit.remaining(), deposit.capacity(), tool["display_name"],
		"compatible" if compatible else "requis"]
	if int(state["required"]) > 1:
		text += "\nCellule visée : %d/%d" % [int(state["progress"]), int(state["required"])]
	if deposit.is_depleted():
		text += "\nGisement épuisé — gravats inexploitables."
	return text
