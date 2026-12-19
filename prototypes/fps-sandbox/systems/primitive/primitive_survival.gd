class_name PrimitiveSurvival
extends Node3D

# Primitive session runtime: the player starts empty-handed, gathers fiber,
# stones and branches, and crafts the first tools. Adult trees only yield timber
# to an axe; the woody bush is the branch source. Nothing here runs in the
# network map or in the sandbox profile: the lab only configures this node for a
# primitive session.

const Profile = preload("res://systems/primitive/survival_profile.gd")
const Bush = preload("res://systems/primitive/woody_bush.gd")
const Forage = preload("res://systems/primitive/forage_node.gd")
const Fall = preload("res://systems/inventory/physical_resource_body.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Craft = preload("res://systems/crafting/craft_transaction.gd")

const REACH_METERS: float = 2.5
const STRIKE_INTERVAL: float = 0.55
# Safety net: the branch is released on the punch contact signal, but a missing
# presentation (headless, observer) must never swallow the harvest.
const CONTACT_TIMEOUT: float = 0.45
const BRANCH_ID := "primitive_branch"
const STONE_ID := "lab_stone"
const FIBER_ID := "primitive_fiber"
const GROUND_OFFSET := 0.16
const PATCH_CAPACITY_PICKS := 3

# Deterministic, separate spawn lanes: every resource family keeps its own
# radius, so no bush, plant, stone or branch ever starts on top of another.
const BRANCH_RADIUS := 1.9
const FIBER_RADIUS := 2.8
const STONE_RADIUS := 3.9
const BUSH_RADIUS := 5.4
const PHASE_BRANCH := 0.15
const PHASE_FIBER := 0.55
const PHASE_STONE := 1.0
const PHASE_BUSH := 1.45

var opening_points: Dictionary = {}
var _profile: Profile
var _catalog: ItemCatalog
var _recipes_catalog: RecipeCatalog
var _bag: Bag
var _equipment: InventoryToolEquipment
var _world: WorldItemField
var _player: FpsController
var _controls: LocalFpsInput
var _status: Label
var _weapon: GunplayWeapon
var _bushes: Array[WoodyBush] = []
var _patches: Array[Forage] = []
var _loose_branches := 0
var _strike_requested := false
var _cooldown := 0.0
## Bush and contact point waiting for the punch to land.
var _pending_strike: Dictionary = {}
var _pending_age := 0.0
var _next_instance_id := 5000
var _ground := preload("res://systems/primitive/ground_harvest.gd").new()
var _has_ground := false
var _configured := false
var _station_available := Callable()


func configure(profile: Profile, catalog: ItemCatalog, recipes: RecipeCatalog, bag: Bag,
		equipment: InventoryToolEquipment, world: WorldItemField, player: FpsController,
		controls: LocalFpsInput, status: Label) -> Error:
	if profile == null or catalog == null or recipes == null or bag == null \
			or equipment == null or world == null or player == null or controls == null:
		return ERR_INVALID_PARAMETER
	_profile = profile
	_catalog = catalog
	_recipes_catalog = recipes
	_bag = bag
	_equipment = equipment
	_world = world
	_player = player
	_controls = controls
	_status = status
	_weapon = player.get_node_or_null("GunplayWeapon") as GunplayWeapon
	if _weapon != null and not _weapon.strike_contact.is_connected(_on_strike_contact):
		_weapon.strike_contact.connect(_on_strike_contact)
	_configured = true
	return OK


# @pre Called after the lab spawned its timber and world field.
func populate(spawn: Transform3D) -> int:
	if not _configured:
		return 0
	var spawned := 0
	var bush_total := _profile.woody_bushes()
	var fiber_total := _profile.fiber_patches()
	var stone_total := _profile.loose_stones()
	var branch_total := _profile.loose_branches()
	for index in range(branch_total):
		if _spawn_loose_branch(spawn, index, branch_total):
			spawned += 1
	for index in range(stone_total):
		if _spawn_loose_stone(spawn, index, stone_total):
			spawned += 1
	for index in range(fiber_total):
		if _spawn_fiber_patch(spawn, index, fiber_total):
			spawned += 1
	for index in range(bush_total):
		if _spawn_woody_bush(spawn, index, bush_total):
			spawned += 1
	return spawned


func bush_count() -> int:
	return _bushes.size()


func bushes() -> Array[WoodyBush]:
	return _bushes.duplicate()


## Explicit world placement: the valley scene owns the coordinates of its
## bushes and fiber patches instead of the legacy opening ring around Spawn.
func register_bush(bush: WoodyBush) -> void:
	if bush != null and not _bushes.has(bush):
		_bushes.append(bush)


func register_patch(patch: Forage) -> void:
	if patch != null and not _patches.has(patch):
		_patches.append(patch)


func fiber_patch_count() -> int:
	return _patches.size()


func loose_branch_count() -> int:
	return _loose_branches


## Optional station gate supplied by the scene, for example a nearby workbench.
## It is called on every query and every commit, never cached here.
func configure_station_handler(handler: Callable) -> void:
	_station_available = handler


func _station_open(station: String) -> bool:
	if station == RecipeCatalog.STATION_HANDS:
		return true
	if station == RecipeCatalog.STATION_BENCH:
		return _station_available.is_valid() and bool(_station_available.call())
	return false


# Runs the recipe on its declared station through the shared transaction.
func craft(recipe_id: String) -> int:
	if not _configured:
		return Craft.Result.INVALID_CONTEXT
	var entry := _recipes_catalog.recipe(recipe_id)
	if entry.is_empty():
		return Craft.Result.INVALID_CONTEXT
	var station := str(entry.get("station", ""))
	if not _station_open(station):
		return Craft.Result.WRONG_STATION
	var transaction := Craft.new()
	var outcome := transaction.craft(_bag, _catalog, entry, station, _next_instance_id)
	if outcome == Craft.Result.ACCEPTED:
		_next_instance_id += 1
		if _status != null:
			_status.text = "Fabriqué : %s" % str(entry["display_name"])
	return outcome


func can_craft(recipe_id: String) -> bool:
	if not _configured:
		return false
	var entry := _recipes_catalog.recipe(recipe_id)
	if entry.is_empty():
		return false
	var station := str(entry.get("station", ""))
	if not _station_open(station):
		return false
	return Craft.new().can_craft(_bag, _catalog, entry, station) == Craft.Result.ACCEPTED


func _input(event: InputEvent) -> void:
	if not _configured or not _controls.is_captured():
		return
	if not event.is_action_pressed(&"fire", false, true):
		return
	# A carried tool owns the trigger; bare hands only act on an empty hand.
	if not _equipment.active_tool().is_empty():
		return
	_strike_requested = true
	get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not _configured:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	for patch: Forage in _patches:
		patch.advance(delta)
	for bush: WoodyBush in _bushes:
		bush.advance(delta)
	var requested := _strike_requested
	_strike_requested = false
	_advance_pending(delta)
	if not requested or not _pending_strike.is_empty():
		return
	if _cooldown > 0.0 or not _controls.is_captured():
		return
	if not _equipment.active_tool().is_empty():
		return
	_cooldown = STRIKE_INTERVAL
	_bare_hand_strike()


# The branches leave the bush on contact, not on the click, so the drop and the
# visible punch land on the same frame.
func _advance_pending(delta: float) -> void:
	if _pending_strike.is_empty():
		return
	_pending_age += delta
	if _pending_age >= CONTACT_TIMEOUT:
		_apply_pending()


func _on_strike_contact() -> void:
	_apply_pending()


func _apply_pending() -> void:
	if _pending_strike.is_empty():
		return
	var bush := _pending_strike["bush"] as WoodyBush
	_pending_strike = {}
	if not is_instance_valid(bush):
		return
	var outcome := bush.strike()
	var positions: Array = outcome.get("positions", [])
	if not bool(outcome.get("advanced", false)):
		_report("Buisson ligneux — encore %d coup(s)" % int(outcome.get("hits_left", 0)))
		return
	var outward := _outward_from(bush, positions[0] if not positions.is_empty() \
		else bush.global_position + Vector3.UP)
	var spawned := 0
	for at: Vector3 in positions:
		if _spawn_branch_at(at, outward):
			spawned += 1
	_report("%d branche(s) détachée(s) — elles tombent au sol." % spawned)


func _bare_hand_strike() -> void:
	var hit := _aim_hit()
	var bush := _bush_for(hit.get("collider"))
	if bush != null:
		if bush.is_exhausted():
			_report("Ce buisson est épuisé.")
		else:
			_pending_strike = {"bush": bush, "hit": hit}
			_pending_age = 0.0
	elif _tree_for(hit.get("collider")) != null:
		_report("Il faut une hache pour entailler cet arbre.")
	if _weapon != null and _weapon.is_inside_tree():
		_weapon.present_bare_strike()
	elif not _pending_strike.is_empty():
		_apply_pending()


# A branch is a real object: it leaves the bush, falls, then waits on the ground
# for the existing world pickup. The bag is only credited by that pickup.
func _spawn_branch_at(at: Vector3, outward: Vector3) -> bool:
	var start := at + outward * 0.18 + Vector3.UP * 0.20
	var body := Fall.new()
	add_child(body)
	body.launch(BRANCH_ID, start, outward, 1.0)
	var carrier := Bag.new()
	if carrier.configure(_catalog, 1, Bag.MAX_WEIGHT_GRAMS) != OK:
		body.queue_free()
		return false
	if carrier.insert(0, _next_instance_id, BRANCH_ID, 1) != Bag.Result.ACCEPTED:
		body.queue_free()
		return false
	body.settled.connect(_settle_branch.bind(body, carrier, _next_instance_id))
	_next_instance_id += 1
	return true


func _settle_branch(at: Vector3, body: RigidBody3D, carrier: Bag, instance_id: int) -> void:
	var drop := _world.request_drop(carrier, instance_id, at, body)
	if drop <= 0:
		body.queue_free()
		_status.text = "La branche n'a pas trouvé de place au sol."


func _spawn_loose_branch(spawn: Transform3D, index: int, count: int) -> bool:
	var position := _ring_point(spawn, index, count, "branch", PHASE_BRANCH, BRANCH_RADIUS,
		GROUND_OFFSET)
	var carrier := Bag.new()
	if carrier.configure(_catalog, 1, Bag.MAX_WEIGHT_GRAMS) != OK:
		return false
	if carrier.insert(0, _next_instance_id, BRANCH_ID, 1) != Bag.Result.ACCEPTED:
		return false
	if _world.request_drop(carrier, _next_instance_id, position) <= 0:
		return false
	_next_instance_id += 1
	_loose_branches += 1
	return true


func _spawn_loose_stone(spawn: Transform3D, index: int, count: int) -> bool:
	var position := _ring_point(spawn, index, count, "stone", PHASE_STONE, STONE_RADIUS,
		GROUND_OFFSET)
	var carrier := Bag.new()
	if carrier.configure(_catalog, 1, Bag.MAX_WEIGHT_GRAMS) != OK:
		return false
	if carrier.insert(0, _next_instance_id, STONE_ID, 1) != Bag.Result.ACCEPTED:
		return false
	if _world.request_drop(carrier, _next_instance_id, position) <= 0:
		return false
	_next_instance_id += 1
	return true


func _spawn_fiber_patch(spawn: Transform3D, index: int, count: int) -> bool:
	var patch := Forage.new()
	patch.name = "FiberPatch%d" % index
	if patch.configure(_catalog, FIBER_ID, _profile.fiber_yield(),
			_profile.fiber_yield() * PATCH_CAPACITY_PICKS,
			_profile.fiber_respawn_seconds()) != OK:
		patch.free()
		return false
	add_child(patch)
	patch.position = _ring_point(spawn, index, count, "fiber", PHASE_FIBER, FIBER_RADIUS, 0.0)
	_patches.append(patch)
	return true


func _spawn_woody_bush(spawn: Transform3D, index: int, count: int) -> bool:
	var bush := Bush.new()
	bush.name = "WoodyBush%d" % index
	if bush.configure(_profile.bush_hits(), _profile.bush_yields(),
			_profile.bush_respawn_seconds()) != OK:
		bush.free()
		return false
	add_child(bush)
	bush.position = _ring_point(spawn, index, count, "bush", PHASE_BUSH, BUSH_RADIUS, 0.0)
	bush.rotation.y = TAU * float(index) / maxf(1.0, float(count)) + 0.3
	_bushes.append(bush)
	return true


# Deterministic ring around the spawn: no randomness, so a session is
# reproducible and two spots never start on top of each other.
func _ring_point(spawn: Transform3D, index: int, count: int, family: String, phase: float,
		radius: float, height_offset: float) -> Vector3:
	var offsets: Array = opening_points.get(family, [])
	if index < offsets.size():
		var offset: Vector2 = offsets[index]
		return _ground_below(spawn.origin + Vector3(offset.x, 0, offset.y), height_offset)
	var angle := TAU * (float(index) / maxf(1.0, float(count))) + phase
	var flat := spawn.origin + Vector3(cos(angle), 0.0, sin(angle)) * radius
	return _ground_below(flat, height_offset)


func _ground_below(point: Vector3, height_offset: float) -> Vector3:
	var from := Vector3(point.x, point.y + 3.0, point.z)
	var to := Vector3(point.x, point.y - 12.0, point.z)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [_player.get_rid()])
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	if ground.is_empty():
		return Vector3(point.x, point.y, point.z)
	return Vector3(point.x, float(ground["position"].y) + height_offset, point.z)


func _aim_hit() -> Dictionary:
	# Shared with the world field so first and third person aim through the same
	# active camera, measure reach from the character and exclude its capsule.
	return _world.tool_hit(REACH_METERS)


func _tree_for(collider: Variant) -> PhysicalTimber:
	var node := collider as Node
	while node != null:
		if node is PhysicalTimber:
			return node as PhysicalTimber
		node = node.get_parent()
	return null


func _bush_for(collider: Variant) -> WoodyBush:
	var node := collider as Node
	while node != null:
		if node is WoodyBush:
			return node as WoodyBush
		node = node.get_parent()
	return null


func _forage_for(collider: Variant) -> Forage:
	var node := collider as Node
	while node != null:
		if node is Forage:
			return node as Forage
		node = node.get_parent()
	return null


func _outward_from(origin: Node3D, point: Vector3) -> Vector3:
	var outward := Vector3(point.x - origin.global_position.x, 0.0,
		point.z - origin.global_position.z).normalized()
	if outward.length_squared() < 0.0004:
		return Vector3(0, 0, 1)
	return outward


# The overlay's single context callable is shared with the merchant: this one
# runs first and only claims E when a fiber patch is actually aimed at.
func context_interact() -> bool:
	if not _configured or not _controls.is_captured():
		return false
	var patch := _forage_for(_aim_hit().get("collider"))
	if patch == null:
		return false
	var granted := patch.take(_bag, _next_instance_id)
	if granted <= 0:
		_report("Sac plein ou patch épuisé.")
		return true
	_next_instance_id += granted
	_report("+%d fibres végétales" % granted)
	return true


func register_ground_field(field: MultiMeshInstance3D) -> void:
	_ground.register(field)
	_has_ground = true


func _ground_target() -> Dictionary:
	if not _has_ground or _world.aimed_drop_id() > 0:
		return {}
	return _ground.aimed(_world.aim_sight(), REACH_METERS, _world.ground_point_visible)


func ground_prompt() -> String:
	var target := _ground_target()
	if target.is_empty():
		return ""
	if target.item == FIBER_ID:
		return "Ortie — {interact} cueillir"
	return "Galet — {interact} ramasser"


func collect_ground() -> bool:
	if not _has_ground or not _controls.is_captured():
		return false
	var target := _ground_target()
	if target.is_empty():
		return false
	if not _ground.collect(target, _bag, _next_instance_id):
		_report("Ramassage impossible, vérifiez la place dans le sac.")
		return true
	_next_instance_id += 1
	_report("+1 " + str(_catalog.definition(target.item)["display_name"]))
	return true


func _report(message: String) -> void:
	if _status != null:
		_status.text = message
