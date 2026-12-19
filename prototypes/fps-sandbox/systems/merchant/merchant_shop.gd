class_name MerchantShop
extends StaticBody3D

## Fixed merchant NPC for the World Lab. It owns one economy session and the
## shop panel, and exposes a single contextual entry point: `try_interact`.
## The body reuses the player mannequin and its existing Idle clip; no new model,
## no AI, no navigation. In network mode the World Lab never instantiates it.

const Economy = preload("res://systems/merchant/merchant_economy.gd")
const ShopPanel = preload("res://ui/merchant/merchant_panel.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Book = preload("res://systems/merchant/merchant_catalog.gd")
const Palette = preload("res://ui/inventory/inventory_theme.gd")

const MODEL_SCENE := preload("res://assets/characters/quaternius/mannequin-preview.glb")
const IDLE_ANIMATION: StringName = &"Idle"
const REACH_METERS: float = 2.6
const MERCHANT_AIM_MARGIN: float = 0.30
const BODY_RADIUS: float = 0.35
const BODY_HEIGHT: float = 1.8
const LABEL_HEIGHT: float = 2.15
const LIGHT_ENERGY: float = 1.1
const LIGHT_RANGE: float = 4.0
const LIGHT_COLOR := Color(1.0, 0.82, 0.62)
const PROMPT_HALF_WIDTH: float = 320.0
const PROMPT_TOP: float = 72.0
const PROMPT_BOTTOM: float = 100.0

var _economy := Economy.new()
var _panel: ShopPanel
var _prompt: Label
var _player: FpsController
var _local_input: LocalFpsInput
var _inventory_refresh: Callable
var _busy: bool = false
var _initialized: bool = false


func configure(player: FpsController, local_input: LocalFpsInput, hud: CanvasLayer,
		player_bag: Bag, items: Catalog, book: Book,
		inventory_refresh: Callable) -> Error:
	if _initialized:
		return ERR_ALREADY_IN_USE
	if player == null or local_input == null or hud == null or player_bag == null:
		return ERR_INVALID_PARAMETER
	var result := _economy.configure(player_bag, items, book)
	if result != OK:
		return result
	_player = player
	_local_input = local_input
	_inventory_refresh = inventory_refresh
	_build_body()
	_build_label()
	_build_prompt(hud)
	_build_panel(hud, items)
	_initialized = true
	return OK


func is_available() -> bool:
	return _initialized and not _busy


func is_shop_open() -> bool:
	return _panel != null and _panel.visible


func economy() -> Economy:
	return _economy


# Called by the inventory's context-interaction delegate. Returns true only when
# this press opened the shop, so the generic ground pickup can keep its turn.
func try_interact() -> bool:
	if not can_interact():
		return false
	open_shop()
	return true


func can_interact() -> bool:
	if not is_available() or _player == null or not is_instance_valid(_player):
		return false
	if not _local_input.is_captured():
		return false
	var camera := _player.active_aim_camera()
	if camera == null:
		return false
	var eye := _player.first_person_camera.global_position
	var origin := camera.global_position
	var forward := -camera.global_basis.z
	var mask := ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS
	var max_distance := origin.distance_to(eye) + REACH_METERS + MERCHANT_AIM_MARGIN
	var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * max_distance,
		mask, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider") != self:
		return false
	var point: Vector3 = hit["position"]
	if eye.distance_to(point) > REACH_METERS:
		return false
	var sight_direction := (point - eye).normalized()
	var sight := PhysicsRayQueryParameters3D.create(eye, point + sight_direction * 0.05,
		mask, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(sight).get("collider") == self


func open_shop() -> void:
	if not is_available():
		return
	_busy = true
	_prompt.hide()
	_local_input.set_suspended(true)
	_local_input.set_capture(false)
	_panel.open()


func close_shop() -> void:
	if not _busy:
		return
	_panel.hide()
	_busy = false
	_local_input.set_suspended(false)
	_local_input.set_capture(true)


func _build_body() -> void:
	collision_layer = 1
	collision_mask = 0
	var shape_node := CollisionShape3D.new()
	shape_node.name = "BodyShape"
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = BODY_HEIGHT
	shape_node.shape = capsule
	shape_node.position.y = BODY_HEIGHT * 0.5
	add_child(shape_node)
	var model := MODEL_SCENE.instantiate()
	add_child(model)
	_play_idle(model)
	# The Refuge lamp sits at the room centre; the shopkeeper needs a local key
	# light, otherwise the back-right corner reads as a silhouette.
	var light := OmniLight3D.new()
	light.name = "MerchantLight"
	light.position = Vector3(0, 2.0, 0)
	light.light_color = LIGHT_COLOR
	light.light_energy = LIGHT_ENERGY
	light.omni_range = LIGHT_RANGE
	add_child(light)


func _play_idle(model: Node) -> void:
	var animator := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animator == null or not animator.has_animation(IDLE_ANIMATION):
		return
	var clip := animator.get_animation(IDLE_ANIMATION)
	clip.loop_mode = Animation.LOOP_LINEAR
	animator.play(IDLE_ANIMATION)


func _build_label() -> void:
	var label := Label3D.new()
	label.name = "MerchantLabel"
	label.text = "MARCHAND"
	label.position = Vector3(0, LABEL_HEIGHT, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 36
	label.pixel_size = 0.0025
	label.outline_size = 8
	label.modulate = Palette.ACCENT
	add_child(label)


func _build_prompt(hud: CanvasLayer) -> void:
	_prompt = Label.new()
	_prompt.name = "MerchantPrompt"
	_prompt.text = InputBindings.format_prompt("{interact}  Commercer avec le marchand")
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_color", Palette.TEXT)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.add_theme_font_size_override("font_size", 16)
	_prompt.hide()
	hud.add_child(_prompt)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_prompt.offset_left = -PROMPT_HALF_WIDTH
	_prompt.offset_top = PROMPT_TOP
	_prompt.offset_right = PROMPT_HALF_WIDTH
	_prompt.offset_bottom = PROMPT_BOTTOM


func _build_panel(hud: CanvasLayer, items: Catalog) -> void:
	# Own canvas layer: the quickbar HUD lives on layer 9 and must not draw over
	# the shop footer. The inventory overlay uses 15, so 16 keeps the shop on top.
	var canvas := CanvasLayer.new()
	canvas.name = "MerchantCanvas"
	canvas.layer = 16
	hud.add_child(canvas)
	_panel = ShopPanel.new()
	_panel.name = "MerchantPanel"
	canvas.add_child(_panel)
	_panel.configure(_economy, items)
	_panel.close_requested.connect(close_shop)
	_panel.trade_completed.connect(_on_trade_completed)


func _on_trade_completed(_buying: bool, _item_id: String, _quantity: int) -> void:
	if _inventory_refresh.is_valid():
		_inventory_refresh.call()


func _physics_process(_delta: float) -> void:
	if not _initialized:
		return
	if _panel.visible:
		_prompt.hide()
		return
	_prompt.visible = can_interact()
