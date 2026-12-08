class_name GunplayWeaponInput
extends Node

enum Action { EQUIP, HOLSTER, FIRE, RELOAD, EQUIP_SMG, RELEASE_FIRE, NEXT_WEAPON, PREVIOUS_WEAPON, MELEE, EQUIP_SNIPER }

signal action_requested(action: Action)

var network_controlled := false
var aiming := false
var trigger_held := false

@onready var _weapon := get_parent() as GunplayWeapon
@onready var _local := get_parent().get_parent().get_node_or_null("LocalInput") as LocalFpsInput


func _ready() -> void:
	if _local != null:
		_local.capture_changed.connect(_on_capture_changed)


func _on_capture_changed(captured: bool) -> void:
	if not captured:
		aiming = false
		trigger_held = false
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
	if event.is_action_pressed(&"weapon_slot_1"):
		_weapon.request_weapon(GunplayWeapon.Slot.PISTOL)
	elif event.is_action_pressed(&"weapon_slot_2"):
		_weapon.request_weapon(GunplayWeapon.Slot.SMG)
	elif event.is_action_pressed(&"weapon_slot_3"):
		_weapon.request_weapon(GunplayWeapon.Slot.SNIPER)
	elif event.is_action_pressed(&"next_weapon"):
		_weapon.cycle_weapon(1)
	elif event.is_action_pressed(&"previous_weapon"):
		_weapon.cycle_weapon(-1)
	elif event.is_action_pressed(&"melee"):
		_weapon.request_melee()
	elif event.is_action_pressed(&"holster_weapon"):
		_weapon.set_equipped(false)
	elif event.is_action_pressed(&"fire"):
		_weapon.set_trigger(true)
	elif event.is_action_released(&"fire"):
		_weapon.set_trigger(false)
	elif event.is_action_pressed(&"aim"):
		_weapon.aim_requested = true
	elif event.is_action_released(&"aim"):
		_weapon.aim_requested = false
	elif event.is_action_pressed(&"reload"):
		_weapon.request_reload()
	else:
		return
	get_viewport().set_input_as_handled()


func _send_network_action(event: InputEvent) -> bool:
	if event.is_action_pressed(&"weapon_slot_1"):
		action_requested.emit(Action.EQUIP)
	elif event.is_action_pressed(&"weapon_slot_2"):
		action_requested.emit(Action.EQUIP_SMG)
	elif event.is_action_pressed(&"weapon_slot_3"):
		action_requested.emit(Action.EQUIP_SNIPER)
	elif event.is_action_pressed(&"next_weapon"):
		action_requested.emit(Action.NEXT_WEAPON)
	elif event.is_action_pressed(&"previous_weapon"):
		action_requested.emit(Action.PREVIOUS_WEAPON)
	elif event.is_action_pressed(&"melee"):
		action_requested.emit(Action.MELEE)
	elif event.is_action_pressed(&"holster_weapon"):
		action_requested.emit(Action.HOLSTER)
	elif event.is_action_pressed(&"fire"):
		trigger_held = true
		action_requested.emit(Action.FIRE)
	elif event.is_action_released(&"fire"):
		trigger_held = false
		action_requested.emit(Action.RELEASE_FIRE)
	elif event.is_action_pressed(&"reload"):
		action_requested.emit(Action.RELOAD)
	elif event.is_action_pressed(&"aim") or event.is_action_released(&"aim"):
		aiming = event.is_pressed()
	else:
		return false
	return true
