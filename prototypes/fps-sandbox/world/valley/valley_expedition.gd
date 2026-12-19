extends "res://labs/harvesting_lab/mining_lab.gd"

## Ostravon — Jalon A « L'expédition » : the playable Vallon / Refuge /
## Scierie region. Opened by the real First Playable menu button in the
## default solo profile. Reuses every existing system unchanged (primitive
## survival, world item field, crafting, construction, merchant, timber,
## mining) and adds only the valley-specific world: dedicated Terrain3D
## regions, bridges, river sector, kit buildings, Station 07 post, the shared
## plank stock and the repairable short access.

const ValleyLayout = preload("res://world/valley/valley_layout.gd")
const ValleyBridges = preload("res://world/valley/valley_bridges.gd")
const ValleyStructures = preload("res://world/valley/valley_structures.gd")
const ValleyForest = preload("res://world/valley/valley_forest.gd")
const Timber = preload("res://systems/harvesting/physical_timber.gd")
const MerchantShop = preload("res://systems/merchant/merchant_shop.gd")
const MerchantBook = preload("res://systems/merchant/merchant_catalog.gd")
const FirstPlayableConstructionScript = preload("res://systems/construction/first_playable_construction.gd")
const Forage = preload("res://systems/primitive/forage_node.gd")

const AXE_ID := "lab_axe"
const PRIMITIVE_AXE_ID := "primitive_axe"
const PROFILE_PATH := "res://systems/primitive/first_playable.json"
const RECIPES_PATH := "res://systems/crafting/recipes_primitive.json"
const SANDBOX_PROFILE := "sandbox"
const TERRAIN_FULL_GAME := 3
const AXE_SWING_INTERVAL := 0.6
const MERCHANT_CATALOG_PATH := "res://systems/merchant/merchant_catalog.json"
const PROFILE_ID := "first_playable"
const SKY_HDR := "res://assets/environment/vs01/sky/misty_pines_2k.hdr"
const DEPOT_FIRST_TRANSFER_ID := 650000
const PRIMITIVE_FIRST_INSTANCE_ID := 5200
const COLLISION_RADIUS := 256.0
const INSTRUCTIONS_HIDE_DELAY := 14.0
const TERRAIN_COLLISION_FULL_GAME := 3
const PLAYER_EYE_HEIGHT := 1.68
const STEPS_BLOCK_MARGIN := 0.35
const MSG_STEPS_REPAIRED := "Marches réparées — accès court ouvert."
const MSG_STEPS_ALREADY := "Marches déjà réparées."
const MSG_STEPS_BLOCKED := "Dégagez les marches avant de réparer."
const MSG_STEPS_NO_WOOD := "Réparation impossible : %s requis."
const MSG_DEPOT_EMPTY := "Stock de planches vide."
const MSG_DEPOT_FULL := "Sac plein ou trop lourd — aucune planche prise."
const MSG_DEPOT_PARTIAL := "%d planche(s) prise(s) — stock : %d/%d"
const MSG_DEPOT_ALL := "+%d planches — stock : %d/%d"
const ENV_AMBIENT_COLOR := Color("3a4a44")
const ENV_FOG_COLOR := Color("879b97")
const SUN_COLOR := Color("ffe5c2")
const FILL_COLOR := Color("9db7d4")
const SKY_ENERGY := 0.62
const SKY_BACKGROUND_ENERGY := 0.9
const AMBIENT_ENERGY := 0.69
const TONEMAP_EXPOSURE := 0.78
const TONEMAP_WHITE := 6.0
const FOG_DENSITY := 0.0012
const FOG_LIGHT_ENERGY := 0.75
const SUN_ENERGY := 1.25
const FILL_ENERGY := 0.20
const SUN_ROTATION_DEGREES := Vector3(-46.0, -38.0, 0.0)
const FILL_ROTATION_DEGREES := Vector3(-28.0, 142.0, 0.0)

@export var starting_profile: String = PROFILE_ID

var _profile: SurvivalProfile
var _recipes: RecipeCatalog
var _primitive: PrimitiveSurvival
var _crafting: CraftingPanel
var _merchant: MerchantShop
var _construction: FirstPlayableConstruction
var _manifest: Dictionary = {}
var _terrain: Node3D
var _terrain_data: Object
var _valley: Dictionary = {}
var _steps: ValleyBrokenSteps
var _depot: ValleyDepot
var _depot_next_instance_id := DEPOT_FIRST_TRANSFER_ID
var _next_primitive_id := PRIMITIVE_FIRST_INSTANCE_ID
var _opening_hint_pending := false
var _axe_requested := false
var _axe_impact := false
var _tree_total := 0


func _ready() -> void:
	_resolve_profile()
	_manifest = ValleyLayout.load_manifest()
	_build_environment_and_terrain()
	super._ready()
	if not _ready_for_input or _manifest.is_empty():
		return
	var inventory := $MiningInventory as InventoryOverlay
	if inventory == null:
		_ready_for_input = false
		return
	inventory.delegate_tool_strike(_strike_tool_id(), _alternate_pickaxe_id())
	inventory.delegate_forestry_pickup(_pickup_timber)
	_bind_terrain()
	ValleyBridges.build(self, _manifest, _terrain_data)
	_valley = ValleyStructures.build(self, _manifest, _terrain_data)
	_steps = _valley.get("steps") as ValleyBrokenSteps
	_depot = _valley.get("depot") as ValleyDepot
	var materials: Dictionary = _valley.get("materials", {})
	var scierie_data: Dictionary = _manifest.get("scierie", {})
	if _steps != null:
		var stairs: Dictionary = scierie_data.get("stairs", {})
		var error := _steps.configure(_catalog, _bag, stairs, int(scierie_data.get("repair_cost", 2)),
			materials.get("wood"), materials.get("dark_wood"), materials.get("plank"))
		if error != OK:
			push_error("Valley broken steps configuration failed")
	if _depot != null:
		var depot_data: Dictionary = scierie_data.get("depot", {})
		var error := _depot.configure(_catalog, int(depot_data.get("plank_count", 8)),
			materials.get("plank"))
		if error != OK:
			push_error("Valley depot configuration failed")
	_spawn_timber()
	var merchant_ready := _setup_merchant(inventory)
	var primitive_ready := _setup_primitive()
	var construction_ready := _setup_first_playable_construction()
	inventory.delegate_context_interaction(_context_interact)
	if primitive_ready and _profile != null:
		_next_primitive_id = ValleyForest.populate_resources(_manifest, _terrain_data, _profile,
			_primitive, _world, _catalog, PRIMITIVE_FIRST_INSTANCE_ID)
	ValleyForest.populate_decoration(self, _manifest, _terrain_data)
	_instructions.text = "Tab sac · 1–9 équiper · Clic gauche frapper · E interagir · K fabriquer · B construire · F2 vue · 0 ranger · Échap pause"
	_status.text = "Vallon — le bois sépare deux traces : Scierie à gauche, Refuge à droite."
	_instructions.show()
	get_tree().create_timer(INSTRUCTIONS_HIDE_DELAY).timeout.connect(_instructions.hide)
	_opening_hint_pending = true
	var metrics := get_node_or_null("Hud/Metrics") as Label
	if metrics != null:
		metrics.hide()
	if not merchant_ready or not primitive_ready or not construction_ready:
		push_error("Valley session systems incomplete: merchant=%s primitive=%s construction=%s" % [
			merchant_ready, primitive_ready, construction_ready])


func _resolve_profile() -> void:
	var requested := starting_profile
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--profile="):
			requested = argument.trim_prefix("--profile=")
	if requested.is_empty() or requested == SANDBOX_PROFILE:
		return
	var profile := SurvivalProfile.new()
	if profile.load_file(PROFILE_PATH) != OK or profile.id() != requested:
		push_error("Unknown or invalid survival profile: %s" % requested)
		return
	_profile = profile


func _load_recipes() -> bool:
	var recipes := RecipeCatalog.new()
	if recipes.load_file(RECIPES_PATH, _catalog) != OK:
		push_error("Primitive recipes: %s" % recipes.last_error)
		return false
	_recipes = recipes
	return true


func _profile_block() -> Dictionary:
	if _profile == null:
		return {}
	return {"items": _profile.starting_items(),
		"max_weight_grams": _profile.max_weight_grams()}


func _build_inventory(weapon: GunplayWeapon, profile: Dictionary = {}) -> bool:
	var block := profile if not profile.is_empty() else _profile_block()
	if _profile != null and weapon != null:
		weapon.disable_firearms()
	return super._build_inventory(weapon, block)


# --- Environment and dedicated terrain region set -----------------------------

func _build_environment_and_terrain() -> void:
	_install_atmosphere()
	_terrain = ValleyLayout.create_terrain()
	if _terrain == null:
		return
	add_child(_terrain)
	ValleyLayout.assign_textures(_terrain)
	_terrain_data = _terrain.get("data")
	_terrain.set("collision_mode", TERRAIN_COLLISION_FULL_GAME)
	_terrain.set("cast_shadows", true)


func _install_atmosphere() -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := PanoramaSkyMaterial.new()
	if ResourceLoader.exists(SKY_HDR):
		sky_material.panorama = load(SKY_HDR) as Texture2D
	sky_material.energy_multiplier = SKY_ENERGY
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.background_energy_multiplier = SKY_BACKGROUND_ENERGY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = ENV_AMBIENT_COLOR
	environment.ambient_light_sky_contribution = 0.62
	environment.ambient_light_energy = AMBIENT_ENERGY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = TONEMAP_EXPOSURE
	environment.tonemap_white = TONEMAP_WHITE
	environment.fog_enabled = true
	environment.fog_density = FOG_DENSITY
	environment.fog_light_color = ENV_FOG_COLOR
	environment.fog_light_energy = FOG_LIGHT_ENERGY
	environment.fog_sky_affect = 0.28
	environment.fog_aerial_perspective = 0.45
	environment.fog_sun_scatter = 0.22
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.0
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 0.87
	environment.glow_enabled = true
	environment.glow_intensity = 0.10
	environment.glow_bloom = 0.02
	environment.glow_hdr_threshold = 1.3
	environment.glow_strength = 0.85
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		environment.ssao_enabled = true
		environment.ssao_radius = 1.15
		environment.ssao_intensity = 1.2
		environment.ssao_power = 1.5
		environment.ssao_detail = 0.6
		environment.ssao_light_affect = 0.18
		environment.ssao_ao_channel_affect = 0.25
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = SUN_ROTATION_DEGREES
	sun.light_energy = SUN_ENERGY
	sun.light_color = SUN_COLOR
	sun.light_angular_distance = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.3
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.rotation_degrees = FILL_ROTATION_DEGREES
	fill.light_energy = FILL_ENERGY
	fill.light_color = FILL_COLOR
	add_child(fill)


func _bind_terrain() -> void:
	if _terrain == null:
		return
	_terrain.call("set_camera", _player.first_person_camera)
	_terrain.call("set_clipmap_target", _player)
	_terrain.call("set_collision_target", _player)
	_terrain.set("collision_radius", COLLISION_RADIUS)


# --- Deposits and timber -----------------------------------------------------

func _spawn_deposits() -> bool:
	if _manifest.is_empty():
		_manifest = ValleyLayout.load_manifest()
	for raw: Variant in _manifest.get("deposits", []):
		if not raw is Dictionary:
			continue
		var placement: Dictionary = raw
		var node := ResourceNode.new()
		node.name = str(placement["id"])
		if node.configure(_catalog, str(placement["resource"]), PICKAXE_ID,
				int(placement["capacity"]), 0.0, str(placement["asset"]),
				_alternate_pickaxe_id()) != OK:
			node.free()
			return false
		$Resources.add_child(node)
		var position := ValleyLayout.vec3(placement["position"])
		if _terrain_data != null:
			position.y = ValleyLayout.height_at(_terrain_data, position.x, position.z)
		node.position = position
		node.rotation_degrees.y = float(placement.get("rotation_y_deg", 0.0))
		node.scale = Vector3.ONE * float(placement.get("scale", 1.0))
		node.strikes_per_cell = int(placement.get("strikes", 1))
	return true


func _spawn_timber() -> bool:
	_tree_total = ValleyForest.populate_timber(_manifest, _terrain_data, $Resources, _world,
		_catalog, _player.get_rid())
	if _tree_total <= 0:
		_status.text = "Initialisation des arbres impossible."
		return false
	return true


# --- Session systems ----------------------------------------------------------

func _setup_primitive() -> bool:
	if _profile == null:
		return false
	if not _load_recipes():
		return false
	var survival := PrimitiveSurvival.new()
	survival.name = "PrimitiveSurvival"
	add_child(survival)
	if survival.configure(_profile, _catalog, _recipes, _bag, _equipment, _world,
			_player, _local_input, _status) != OK:
		push_error("Primitive survival initialization failed")
		survival.queue_free()
		return false
	var panel := CraftingPanel.new()
	panel.name = "CraftingPanel"
	add_child(panel)
	var pause := get_node_or_null("PauseMenu") as PauseMenu
	if panel.configure(_local_input, pause, _world, _catalog, _recipes, _bag,
			survival.craft, survival.can_craft, _crafting_station_available) != OK:
		push_error("Crafting panel initialization failed")
		panel.queue_free()
		survival.queue_free()
		return false
	_primitive = survival
	_crafting = panel
	return true


func _setup_merchant(inventory: InventoryOverlay) -> bool:
	var book := MerchantBook.new()
	if book.load_file(MERCHANT_CATALOG_PATH, _catalog) != OK:
		push_error("Merchant catalog: %s" % book.last_error)
		return false
	if _profile != null:
		book.player_credits = _profile.credits()
	var merchant := MerchantShop.new()
	merchant.name = "Merchant"
	add_child(merchant)
	var marker: Variant = _valley.get("merchant_transform")
	if marker is Transform3D:
		merchant.global_transform = marker as Transform3D
	else:
		push_error("Valley merchant transform missing")
		merchant.queue_free()
		return false
	var refreshed := Callable(inventory, "refresh")
	if merchant.configure(_player, _local_input, $Hud, _bag, _catalog, book, refreshed) != OK:
		push_error("Merchant initialization failed")
		merchant.queue_free()
		return false
	_merchant = merchant
	return true


func _setup_first_playable_construction() -> bool:
	if _profile == null:
		return false
	var construction := FirstPlayableConstructionScript.new()
	construction.name = "FirstPlayableConstruction"
	add_child(construction)
	if construction.configure(_player, _local_input, _bag, _catalog, _equipment,
			_status, $Hud) != OK:
		push_error("First Playable construction initialization failed")
		construction.queue_free()
		return false
	_construction = construction
	if _primitive != null:
		_primitive.configure_station_handler(_bench_station_available)
	_player.collision_mask |= ConstructionLayers.CONSTRUCTIONS
	return true


func _bench_station_available() -> bool:
	return _construction != null and _construction.has_nearby_workbench()


func _crafting_station_available(station: String) -> bool:
	if station == RecipeCatalog.STATION_BENCH:
		return _bench_station_available()
	return station == RecipeCatalog.STATION_HANDS


# --- Context interaction: E has a single priority chain -----------------------

func _context_interact() -> bool:
	if _primitive != null and _primitive.context_interact():
		return true
	if _construction != null and _construction.is_workbench_aimed():
		if _crafting == null:
			return false
		if not _crafting.is_open():
			_crafting.open()
		return _crafting.is_open()
	if _merchant != null and _merchant.try_interact():
		return true
	var hit := _world.tool_hit(REACH_METERS)
	if _steps != null and _steps.owns_collider(hit.get("collider")):
		_interact_steps()
		return true
	if _depot != null and _depot_owns(hit.get("collider")):
		_interact_depot()
		return true
	return false


func _interact_steps() -> void:
	var outcome := _steps.try_repair(_player, _steps_clear_of_constructions)
	if bool(outcome.get("ok", false)):
		_status.text = MSG_STEPS_REPAIRED
		return
	match str(outcome.get("reason", "")):
		"ALREADY_REPAIRED":
			_status.text = MSG_STEPS_ALREADY
		"BLOCKED":
			_status.text = MSG_STEPS_BLOCKED
		"MISSING_RESOURCES":
			_status.text = MSG_STEPS_NO_WOOD % _steps.repair_cost_text()
		_:
			_status.text = MSG_STEPS_NO_WOOD % _steps.repair_cost_text()


func _interact_depot() -> void:
	if _depot.stock_quantity() <= 0:
		_status.text = MSG_DEPOT_EMPTY
		return
	var before := _depot.stock_quantity()
	var accepted := _depot.withdraw_for_player(_bag, _depot_next_instance_id)
	if accepted <= 0:
		_status.text = MSG_DEPOT_FULL
		return
	_depot_next_instance_id += accepted
	var remaining := _depot.stock_quantity()
	if accepted < before:
		_status.text = MSG_DEPOT_PARTIAL % [accepted, remaining, _depot.initial_count()]
	else:
		_status.text = MSG_DEPOT_ALL % [accepted, remaining, _depot.initial_count()]


func _depot_owns(collider: Variant) -> bool:
	var node := collider as Node
	while node != null:
		if node == _depot:
			return true
		node = node.get_parent()
	return false


func _steps_clear_of_constructions(bounds: AABB) -> bool:
	if _construction == null:
		return true
	var grown := bounds.grow(STEPS_BLOCK_MARGIN)
	for piece: Dictionary in _construction.state().pieces():
		var pose: Transform3D = piece["transform"]
		if grown.has_point(pose.origin):
			return false
	return true


# --- Tool routing and prompt --------------------------------------------------

func _strike_tool_id() -> String:
	return PRIMITIVE_AXE_ID if _profile != null else AXE_ID


func _alternate_pickaxe_id() -> String:
	return PRIMITIVE_PICKAXE_ID if _profile != null else ""


func _has_axe() -> bool:
	if _equipment == null:
		return false
	return Timber.is_axe(str(_equipment.active_tool().get("item_id", "")))


func _prompt_text() -> String:
	if _construction != null and _construction.is_active():
		return _construction.prompt_text()
	if _construction != null and _construction.is_workbench_aimed():
		return "Établi rudimentaire — E pour fabriquer"
	var hit := _world.tool_hit(REACH_METERS)
	if _steps != null and _steps.owns_collider(hit.get("collider")):
		return _steps.prompt_text()
	if _depot != null and _depot_owns(hit.get("collider")):
		return InputBindings.format_prompt(_depot.prompt_text())
	var patch := _forage_for_hit(hit)
	if patch != null:
		return patch.prompt_text()
	var bush := _bush_for_hit(hit)
	if bush != null:
		return bush.prompt_text()
	var tree := _tree_for_hit(hit)
	if tree == null:
		return super._prompt_text()
	if tree.is_log_hit(hit):
		return "%s — E pour récupérer la grume" % tree.display_name
	if tree.state == Timber.State.LOG_READY:
		return "%s — Grume au sol : E pour récupérer" % tree.display_name
	if not _has_axe():
		return "%s — Une hache est nécessaire" % tree.display_name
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
	return result


func _tree_for_hit(hit: Dictionary) -> PhysicalTimber:
	var node := hit.get("collider") as Node
	while node != null:
		if node is PhysicalTimber:
			return node as PhysicalTimber
		node = node.get_parent()
	return null


func _bush_for_hit(hit: Dictionary) -> WoodyBush:
	var node := hit.get("collider") as Node
	while node != null:
		if node is WoodyBush:
			return node as WoodyBush
		node = node.get_parent()
	return null


func _forage_for_hit(hit: Dictionary) -> Forage:
	var node := hit.get("collider") as Node
	while node != null:
		if node is Forage:
			return node as Forage
		node = node.get_parent()
	return null


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(USE_TOOL, false, true):
		if not _ready_for_input:
			return
		if not _local_input.is_captured():
			return
		if _has_axe():
			_axe_requested = true
			get_viewport().set_input_as_handled()
			return
	super._input(event)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _axe_requested:
		_axe_requested = false
		_swing_axe()


func _swing_axe() -> void:
	if not _local_input.is_captured() or not _has_axe():
		return
	if _cooldown > 0.0:
		return
	var hit := _world.tool_hit(REACH_METERS)
	var tree := _tree_for_hit(hit)
	var contact := tree.preview_contact(hit) if tree != null else {}
	if not _view.swing(contact):
		return
	_striking_instance = _equipment.active_tool()["instance_id"]
	_axe_impact = true
	_cooldown = AXE_SWING_INTERVAL
	_feedback.swing()


func _swing() -> void:
	_axe_impact = false
	super._swing()


func _resolve_impact() -> void:
	if not _axe_impact:
		super._resolve_impact()
		return
	_axe_impact = false
	_impact_pending = false
	if not _local_input.is_captured():
		return
	if not _has_axe() \
			or _equipment.active_tool().get("instance_id", 0) != _striking_instance:
		return
	var hit := _world.tool_hit(REACH_METERS)
	var tree := _tree_for_hit(hit)
	_status.text = "Aucun arbre à portée."
	if tree == null:
		return
	_strike_tree(tree, hit)


func _strike_tree(tree: PhysicalTimber, hit: Dictionary) -> void:
	var before := tree.accepted_chops
	var preview := tree.preview_contact(hit)
	if preview.is_empty():
		if tree.state == Timber.State.LOG_READY:
			_status.text = "%s — Grume au sol : E pour récupérer" % tree.display_name
		return
	var contact := tree.strike(_equipment, hit)
	if contact.is_empty():
		return
	_view.confirm_contact(contact["point"])
	if tree.state == Timber.State.LOG_READY:
		_status.text = "%s — Grume débitée" % tree.display_name
	else:
		_status.text = "%s — %d coups" % [tree.name, tree.accepted_chops]


# --- Public accessors (tests and tools) ---------------------------------------

func manifest() -> Dictionary:
	return _manifest


func steps() -> ValleyBrokenSteps:
	return _steps


func depot() -> ValleyDepot:
	return _depot


func valley_info() -> Dictionary:
	return _valley


func terrain_data() -> Object:
	return _terrain_data
