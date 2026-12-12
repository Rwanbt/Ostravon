extends "res://labs/harvesting_lab/mining_lab.gd"

# World Lab V0.2 runtime. Mining, inventory, pickaxe, fragments and HUD come
# from the validated FP-1 lab unchanged; this file only feeds it the V0.2
# manifest and adds the harvestable trees.
#
# Trees are created at runtime because PhysicalTimber needs the world item field
# that the parent builds in _ready(); the placements themselves stay in the
# versioned manifest, like the deposits.

const PvpBlockout = preload("res://labs/world_lab_v02/pvp_blockout.gd")
const Timber = preload("res://systems/harvesting/physical_timber.gd")
const Vegetation = preload("res://labs/world_lab_v02/vegetation_builder.gd")
const MerchantShop = preload("res://systems/merchant/merchant_shop.gd")
const MerchantBook = preload("res://systems/merchant/merchant_catalog.gd")

const AXE_ID := "lab_axe"
const TERRAIN_FULL_GAME := 3
const NETWORK_SPAWN_SPACING := 3.0
const NETWORK_SPAWN_CLEARANCE := 0.15
const AXE_SWING_INTERVAL := 0.6
const MANIFEST_PATH := "res://labs/world_lab_v02/placement_manifest_v02.json"
const MERCHANT_CATALOG_PATH := "res://systems/merchant/merchant_catalog.json"
# Local to the Refuge: floor top (0.2), back-right corner, facing the west door.
const MERCHANT_REFUGE_POSITION := Vector3(2.35, 0.2, 1.15)
const MERCHANT_REFUGE_YAW := -PI / 2.0
# Mining deposits and timber logs must never share an instance id: the bag
# refuses duplicates. Trees start at 3101, away from the mining demo ids.
const FIRST_STOCK_INSTANCE_ID := 3101

var _metrics: Label
var _metrics_elapsed := 0.0
var _metrics_frames := 0
var _harvestable_total := 0
var _tree_total := 0
var _axe_requested := false
var _axe_impact := false
var _wood_diagnostic := false
var _network_mode := false
var _network_terrain: Node3D
var _terrain_camera: Camera3D
var network_ready := false


@onready var _world_metrics: Label = $Hud/Metrics


func configure_network_mode() -> void:
	_network_mode = true
	var solo := $Player as FpsController
	solo.process_mode = Node.PROCESS_MODE_DISABLED
	solo.collision_layer = 0
	solo.collision_mask = 0
	solo.hide()
	$Hud.hide()


func _ready() -> void:
	if _network_mode:
		_ready_network_map()
		return
	super._ready()
	if not _ready_for_input:
		return
	var inventory := $MiningInventory as InventoryOverlay
	inventory.delegate_tool_strike(AXE_ID)
	inventory.delegate_forestry_pickup(_pickup_timber)
	_wood_diagnostic = "--diagnose-wood" in OS.get_cmdline_user_args()
	_bind_terrain()
	if not _spawn_timber():
		_status.text = "Initialisation des arbres impossible."
		return
	_build_vegetation()
	_build_pvp_blockout()
	_metrics = _world_metrics
	var merchant_ready := _setup_merchant(inventory)
	_status.text = "World Lab V0.2 — Terrain3D — %d gisements, %d arbres récoltables%s." \
		% [_harvestable_total, _tree_total, ", comptoir prêt" if merchant_ready else ""]


func _ready_network_map() -> void:
	set_process_input(false)
	_network_terrain = get_node_or_null("Terrain3D")
	if _network_terrain == null:
		push_error("Network World Lab requires Terrain3D")
		return
	var data: Object = _network_terrain.get("data")
	if data == null or int(data.call("get_region_count")) != 4:
		push_error("Network World Lab requires its four Terrain3D regions")
		return
	var anchor := Camera3D.new()
	anchor.name = "TerrainAnchor"
	add_child(anchor)
	anchor.position = $Spawn.position
	anchor.make_current()
	_network_terrain.set("collision_mode", TERRAIN_FULL_GAME)
	_network_terrain.call("set_collision_target", anchor)
	_bind_network_camera(anchor)
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK \
			or not _spawn_deposits() or not _spawn_timber():
		push_error("Network World Lab could not initialize map resources")
		return
	_build_vegetation()
	_build_pvp_blockout()
	network_ready = true


func _build_pvp_blockout() -> void:
	var blockout := PvpBlockout.new()
	blockout.name = "PvpBlockout"
	add_child(blockout)
	blockout.build($Terrain3D.get("data"), _manifest_placements())


# Solo only: the network map path returns before _ready(), so the playtest map
# keeps exactly the same node set. The merchant lives inside the existing Refuge.
func _setup_merchant(inventory: InventoryOverlay) -> bool:
	var book := MerchantBook.new()
	if book.load_file(MERCHANT_CATALOG_PATH, _catalog) != OK:
		push_error("Merchant catalog: %s" % book.last_error)
		return false
	var merchant := MerchantShop.new()
	merchant.name = "Merchant"
	add_child(merchant)
	merchant.global_transform = $Refuge.global_transform * Transform3D(
		Basis(Vector3.UP, MERCHANT_REFUGE_YAW), MERCHANT_REFUGE_POSITION)
	var refreshed := Callable(inventory, "refresh")
	if merchant.configure(_player, _local_input, $Hud, _bag, _catalog, book, refreshed) != OK:
		push_error("Merchant initialization failed")
		merchant.queue_free()
		return false
	inventory.delegate_context_interaction(merchant.try_interact)
	return true


func network_spawn(slot: int) -> Transform3D:
	var spawn: Transform3D = $Spawn.global_transform
	spawn.origin += Vector3.RIGHT * NETWORK_SPAWN_SPACING * slot
	var data: Object = _network_terrain.get("data")
	var height: float = data.call("get_height", spawn.origin)
	if is_finite(height):
		spawn.origin.y = height + NETWORK_SPAWN_CLEARANCE
	return spawn


func _bind_network_camera(camera: Camera3D) -> void:
	_terrain_camera = camera
	_network_terrain.call("set_camera", camera)
	_network_terrain.call("set_clipmap_target", camera)


# Decorative stands are rebuilt from the manifest: their MultiMesh buffers do
# not survive a packed scene.
func _build_vegetation() -> void:
	var vegetation := Node3D.new()
	vegetation.name = "Vegetation"
	add_child(vegetation)
	Vegetation.new().populate(vegetation, _manifest_placements())


# Terrain3D only builds its clipmap LODs and its full-game collision around a
# camera and a target, so the player drives both: without this the terrain is
# visible but has no collider.
func _bind_terrain() -> void:
	var terrain := get_node_or_null("Terrain3D")
	if terrain == null:
		return
	terrain.call("set_camera", _player.first_person_camera)
	terrain.call("set_clipmap_target", _player)
	terrain.call("set_collision_target", _player)
	terrain.set("collision_radius", 256.0)


func _spawn_deposits() -> bool:
	var placements: Array = _manifest_placements()
	if placements.is_empty():
		return false
	for placement: Dictionary in placements:
		if not bool(placement.get("harvestable", false)) \
				or str(placement.get("kind", "")) != "deposit":
			continue
		var node := ResourceNode.new()
		node.name = str(placement["id"])
		if node.configure(_catalog, str(placement["resource"]), PICKAXE_ID,
				int(placement["capacity"]), 0.0, str(placement["asset"])) != OK:
			node.free()
			return false
		$Resources.add_child(node)
		node.position = _vector(placement["position"])
		node.rotation_degrees.y = float(placement["rotation_y_deg"])
		node.scale = Vector3.ONE * float(placement["scale"])
		node.strikes_per_cell = int(placement["strikes"])
		_harvestable_total += 1
	return true


# PhysicalTimber owns its own geometry, damage grid, falling body and log
# recovery; the manifest only gives it a place and an identity.
func _spawn_timber() -> bool:
	var placements: Array = _manifest_placements()
	if placements.is_empty():
		return false
	var index := 0
	for placement: Dictionary in placements:
		if str(placement.get("kind", "")) != "timber":
			continue
		var tree := Timber.new()
		tree.name = str(placement["id"])
		var variant := str(placement.get("tree_contract", Timber.DEFAULT_CONTRACT_ID))
		if tree.configure_tree(variant) != OK or tree.setup(_world, _catalog, _player.get_rid()) != OK:
			tree.free()
			return false
		tree.stock_instance_id = FIRST_STOCK_INSTANCE_ID + index
		$Resources.add_child(tree)
		tree.position = _vector(placement["position"])
		tree.rotation_degrees.y = float(placement["rotation_y_deg"])
		# The tree used to carry a permanent 3D label that the trunk partly hid.
		# The prompt now lives in the HUD, only while aiming at bark.
		var label: Variant = tree.get("_label")
		if label is Label3D:
			(label as Label3D).visible = false
		_tree_total += 1
		index += 1
	return _tree_total > 0


func _prompt_text() -> String:
	var hit := _world.tool_hit(REACH_METERS)
	var tree := _tree_for_hit(hit)
	if tree == null:
		return super._prompt_text()
	if tree.is_log_hit(hit):
		return "%s — E pour récupérer la grume" % tree.display_name
	if not _equipment.matches_tool(AXE_ID):
		return ""
	if tree.state == Timber.State.FALLEN and hit.get("collider") == tree.get_node_or_null("FallingTrunk"):
		if tree.preview_contact(hit).is_empty():
			return "%s — Viser le pied du tronc pour débiter" % tree.display_name
		return "%s — Clic gauche pour débiter la grume" % tree.display_name
	if tree.preview_contact(hit).is_empty():
		return ""
	return "%s — %d coups portés — Clic gauche pour frapper" % [tree.display_name, tree.accepted_chops]


func _pickup_timber(bag: Bag) -> WorldField.PickupResult:
	var hit := _world.tool_hit(REACH_METERS)
	var tree := _tree_for_hit(hit)
	if tree == null:
		return WorldField.PickupResult.NONE
	var result := tree.pickup_aimed(bag, hit)
	if result == WorldField.PickupResult.ACCEPTED:
		_status.text = "%s — Bois récupéré" % tree.display_name
	elif result == WorldField.PickupResult.REFUSED:
		_status.text = "%s — Sac plein ou trop lourd" % tree.display_name
	_wood_trace("pickup tree=%s result=%s state=%s" % [tree.name, result, tree.state])
	return result


func _tree_for_hit(hit: Dictionary) -> PhysicalTimber:
	var node := hit.get("collider") as Node
	while node != null:
		if node is PhysicalTimber:
			return node as PhysicalTimber
		node = node.get_parent()
	return null


func _manifest_placements() -> Array:
	var text := FileAccess.get_file_as_string(MANIFEST_PATH)
	if text.is_empty():
		return []
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return []
	var placements: Variant = (parsed as Dictionary).get("placements", [])
	return placements if placements is Array else []


func _vector(value: Variant) -> Vector3:
	var array: Array = value
	return Vector3(float(array[0]), float(array[1]), float(array[2]))


# The parent routes the pickaxe. When the axe is the equipped tool the same
# click must reach a tree instead, and PhysicalTimber owns every felling rule.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed(USE_TOOL, false, true):
		if not _ready_for_input:
			_wood_trace("input rejected: lab not ready")
		else:
			var tool := _equipment.active_tool()
			_wood_trace("input %s tool=%s captured=%s" % [
				event.as_text(), tool, _local_input.is_captured()])
			if not _local_input.is_captured():
				_wood_trace("input rejected: mouse not captured")
			elif _equipment.matches_tool(AXE_ID):
				_axe_requested = true
				get_viewport().set_input_as_handled()
				return
			else:
				_wood_trace("wood input skipped: active tool is not the axe")
	super._input(event)


func _physics_process(delta: float) -> void:
	if _network_mode:
		var camera := get_viewport().get_camera_3d()
		if network_ready and camera != null and camera != _terrain_camera:
			_bind_network_camera(camera)
		return
	super._physics_process(delta)
	if _axe_requested:
		_axe_requested = false
		_swing_axe()


func _swing_axe() -> void:
	if not _local_input.is_captured() or not _equipment.matches_tool(AXE_ID):
		_wood_trace("swing rejected: capture or axe lost")
		return
	if _cooldown > 0.0:
		_wood_trace("swing rejected: cooldown")
		return
	var hit := _world.tool_hit(REACH_METERS)
	var tree := _tree_for_hit(hit)
	var contact := tree.preview_contact(hit) if tree != null else {}
	if not _view.swing(contact):
		_wood_trace("swing rejected: tool view hidden or already animating")
		return
	_striking_instance = _equipment.active_tool()["instance_id"]
	_axe_impact = true
	_cooldown = AXE_SWING_INTERVAL
	_feedback.swing()
	_wood_trace("swing started instance=%d prompt=%s" % [_striking_instance, _deposit_prompt.text])


func _swing() -> void:
	# Changing tools cancels the axe tween, so a later pickaxe impact owns this slot.
	_axe_impact = false
	super._swing()


func _resolve_impact() -> void:
	if not _axe_impact:
		super._resolve_impact()
		return
	_axe_impact = false
	_impact_pending = false
	_wood_trace("animation impact")
	if not _local_input.is_captured():
		_wood_trace("impact rejected: mouse not captured")
		return
	if not _equipment.matches_tool(AXE_ID) \
			or _equipment.active_tool().get("instance_id", 0) != _striking_instance:
		_wood_trace("impact rejected: active axe changed")
		return
	var ray_trace: Variant = {} if _wood_diagnostic else null
	var hit := _world.tool_hit(REACH_METERS, ray_trace)
	var tree := _tree_for_hit(hit)
	_status.text = "Aucun arbre à portée."
	if _wood_diagnostic:
		_wood_trace("camera=%s reach=%s ray=%s collider=%s tree=%s" % [
			get_viewport().get_camera_3d(), REACH_METERS, ray_trace,
			hit.get("collider"), tree])
	if tree == null:
		_wood_trace("impact rejected: no reachable timber collider")
		return
	_strike_tree(tree, hit)


func _strike_tree(tree: PhysicalTimber, hit: Dictionary) -> void:
	var collider := hit["collider"] as Node3D
	var before := tree.accepted_chops
	var preview := tree.preview_contact(hit)
	if _wood_diagnostic:
		_wood_trace("local_hit=%s contact=%s state=%s" % [
			collider.to_local(hit["position"]), preview, tree.state])
	if preview.is_empty():
		_wood_trace("impact rejected: collider or cut band incompatible with timber state %s" % tree.state)
		return
	_wood_trace("calling strike")
	var contact := tree.strike(_equipment, hit)
	if contact.is_empty():
		_wood_trace("strike rejected: contact is outside the damage grid")
		return
	_view.confirm_contact(contact["point"])
	if tree.state == Timber.State.LOG_READY:
		_status.text = "%s — Grume débitée" % tree.display_name
	else:
		_status.text = "%s — %d coups" % [tree.name, tree.accepted_chops]
	_wood_trace("strike accepted chops=%d -> %d state=%s" % [before, tree.accepted_chops, tree.state])


func _wood_trace(message: String) -> void:
	if _wood_diagnostic:
		print("[World Lab wood] ", message)


func _process(delta: float) -> void:
	if _metrics == null:
		return
	_metrics_elapsed += delta
	_metrics_frames += 1
	if _metrics_elapsed < 0.5:
		return
	var frames_per_second := float(_metrics_frames) / _metrics_elapsed
	var frame_ms := 1000.0 / maxf(frames_per_second, 0.001)
	var process_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var physics_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var memory_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var draw_calls := int(Performance.get_monitor(
		Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_metrics.text = "FPS %d | frame %.2f ms\nprocess %.2f ms | physics %.2f ms\nRAM %.0f MB | VRAM %.0f MB\ndraws %d" % [
		int(frames_per_second), frame_ms, process_ms, physics_ms, memory_mb, vram_mb,
		draw_calls]
	if Input.is_physical_key_pressed(KEY_F10):
		_metrics.text += "\nDIAG " + _diagnostic_line()
	_metrics_elapsed = 0.0
	_metrics_frames = 0


# F10 shows what the wood chain sees: the collider under the crosshair, the tree
# that owns it, and the damage already applied.
func _diagnostic_line() -> String:
	var hit: Dictionary = _world.tool_hit(REACH_METERS)
	var collider := hit.get("collider") as Node
	var tree := _tree_for_hit(hit)
	return "hit=%s tree=%s chops=%d" % [
		collider.name if collider != null else "-",
		tree.name if tree != null else "-",
		tree.accepted_chops if tree != null else -1]
