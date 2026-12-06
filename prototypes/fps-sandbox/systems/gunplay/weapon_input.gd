extends Node

@onready var _weapon := get_parent() as GunplayWeapon
@onready var _local := get_parent().get_parent().get_node_or_null("LocalInput") as LocalFpsInput


func _ready() -> void:
	if _local != null:
		_local.capture_changed.connect(_on_capture_changed)


func _on_capture_changed(captured: bool) -> void:
	if not captured:
		_weapon.cancel_input()


func _physics_process(_delta: float) -> void:
	if _local == null or not _local.is_captured():
		_weapon.cancel_input()


func _unhandled_input(event: InputEvent) -> void:
	if _local == null or not _local.is_captured():
		return
	if event.is_action_pressed(&"equip_pistol"):
		_weapon.set_equipped(true)
	elif event.is_action_pressed(&"holster_pistol"):
		_weapon.set_equipped(false)
	elif event.is_action_pressed(&"fire_pistol"):
		_weapon.set_trigger(true)
	elif event.is_action_released(&"fire_pistol"):
		_weapon.set_trigger(false)
	elif event.is_action_pressed(&"aim_pistol"):
		_weapon.aim_requested = true
	elif event.is_action_released(&"aim_pistol"):
		_weapon.aim_requested = false
	elif event.is_action_pressed(&"reload_pistol"):
		_weapon.request_reload()
	else:
		return
	get_viewport().set_input_as_handled()
