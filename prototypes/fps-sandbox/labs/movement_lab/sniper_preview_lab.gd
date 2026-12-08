extends "res://labs/movement_lab/movement_lab.gd"

const SNIPER_PREVIEW = preload("res://systems/gunplay/sniper_preview_config.tres")

func _enter_tree() -> void:
	var weapon := get_node("Player/GunplayWeapon") as GunplayWeapon
	weapon.experimental_secondary = SNIPER_PREVIEW