class_name GunplayWeaponInput
extends Node

enum Action { EQUIP, HOLSTER, FIRE, RELOAD }

signal action_requested(action: Action)

var network_controlled := false
var aiming := false

@onready var _weapon := get_parent() as GunplayWeapon
@onready var _local := get_parent().get_parent().get_node_or_null("LocalInput") as LocalFpsInput


func _ready() -> void:
	if _local != null:
		_local.capture_changed.connect(_on_capture_changed)


func _on_capture_changed(captured: bool) -> void:
	if not captured:
		aiming = false
		if not network_controlled:
			_weapon.cancel_input()


func _physics_process(_delta: float) -> void:
	if not network_controlled and (_local == null or not _local.is_captured()):
		_weapon.cancel_input()


func _unhandled_input(event: InputEvent) -> void:
	if _local == null or not _local.is_captured():
		return
	if network_controlled:
		if _send_network_action(event):
			get_viewport().set_input_as_handled()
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


func _send_network_action(event: InputEvent) -> bool:
	if event.is_action_pressed(&"equip_pistol"):
		action_requested.emit(Action.EQUIP)
	elif event.is_action_pressed(&"holster_pistol"):
		action_requested.emit(Action.HOLSTER)
	elif event.is_action_pressed(&"fire_pistol"):
		action_requested.emit(Action.FIRE)
	elif event.is_action_pressed(&"reload_pistol"):
		action_requested.emit(Action.RELOAD)
	elif event.is_action_pressed(&"aim_pistol") or event.is_action_released(&"aim_pistol"):
		aiming = event.is_pressed()
	else:
		return false
	return true
