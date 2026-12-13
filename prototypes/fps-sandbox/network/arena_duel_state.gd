class_name ArenaDuelState
extends Node3D

signal died(state: ArenaDuelState)
signal revived(state: ArenaDuelState)
signal attack_committed(result: Dictionary)
signal impact_committed(result: Dictionary)

const SPAWN_RETRY_INTERVAL := 0.15
const SOLO_GROUP := &"arena_solo_combat_state"
const PROTECTION_VISUAL := preload("res://systems/combat/protection_visual.gd")

var peer_id: int
var health: float
var maximum_health: float
var respawn_remaining: float
var protection_remaining: float
var eliminations: int
var deaths: int
var life := 1

var _body: FpsController
var _weapon: GunplayWeapon
var _spawn: Transform3D
var _respawn_delay: float
var _protection_time: float
var _zone_centers: Dictionary[GunplayHitbox, Vector3] = {}
var _solo := false
var _spawn_selector: Callable
var _restore_ammo := true
var _respawn_health_fraction := 1.0
var auto_respawn := true
var preserve_network_loadout := false
var _equipped_before_death := false
var _body_processing := true
var _weapon_processing := true
var _weapon_input_enabled := true
var _body_collision_layer := 1
var _spawn_retry_remaining := 0.0
var _solo_team := -1
var _solo_projectiles: LabProjectileManager
var _protection_visual: PROTECTION_VISUAL


func setup(body: FpsController, weapon: GunplayWeapon, spawn: Transform3D, server: bool,
		values: Vector3) -> void:
	_body = body
	_weapon = weapon
	_spawn = spawn
	maximum_health = values.x
	health = maximum_health
	_respawn_delay = values.y
	_protection_time = values.z
	protection_remaining = _protection_time
	process_physics_priority = 11
	set_physics_process(server)
	_build_hitboxes(server)
	if server:
		_weapon.set_equipped(true)


func configure_solo(spawn_selector: Callable, restore_ammo: bool = true,
		respawn_health_fraction: float = 1.0, automatic_respawn: bool = true) -> void:
	_solo = true
	_spawn_selector = spawn_selector
	_restore_ammo = restore_ammo
	_respawn_health_fraction = clampf(respawn_health_fraction, 0.01, 1.0)
	auto_respawn = automatic_respawn
	# World rays resolve the dedicated damage zones rather than the movement capsule.
	_body.collision_layer = 0
	add_to_group(SOLO_GROUP)
	_weapon.damage_policy = _can_damage
	_weapon.projectile_damage_policy_factory = _projectile_policy
	if not _weapon.fired.is_connected(_on_solo_attack):
		_weapon.fired.connect(_on_solo_attack)
		_weapon.projectile_resolved.connect(_on_solo_impact)


func set_solo_team(team_id: int) -> void:
	_solo_team = team_id


func enable_solo_projectiles(enabled: bool) -> void:
	if not _solo:
		return
	if not is_instance_valid(_solo_projectiles):
		_solo_projectiles = LabProjectileManager.new()
		_solo_projectiles.name = "SoloProjectiles"
		_solo_projectiles.debug_trajectories = false
		_body.add_child(_solo_projectiles)
		_weapon.attach_lab_projectiles(_solo_projectiles)
	if is_instance_valid(_solo_projectiles):
		if not enabled:
			_solo_projectiles.clear()
		_solo_projectiles.enabled = enabled


func enable_protection_visual(enabled: bool = true) -> void:
	if enabled and not is_instance_valid(_protection_visual):
		_protection_visual = PROTECTION_VISUAL.new()
		_protection_visual.name = "SpawnProtectionVisual"
		_body.add_child(_protection_visual)
	if is_instance_valid(_protection_visual):
		if not enabled:
			_protection_visual.queue_free()
			_protection_visual = null
		else:
			_update_protection_visual()


func _update_protection_visual() -> void:
	if is_instance_valid(_protection_visual):
		var capsule := _body.get_node("Capsule") as CollisionShape3D
		_protection_visual.set_protected(health > 0.0 and protection_remaining > 0.0,
			(capsule.shape as CapsuleShape3D).height)


func _can_damage(box: GunplayHitbox) -> bool:
	if health <= 0.0:
		return false
	var target := box.receiver as ArenaDuelState
	if not is_instance_valid(target):
		return true
	return target != self and (_solo_team < 0 or target._solo_team != _solo_team)


func _projectile_policy() -> Callable:
	var target_lives: Dictionary[int, int] = {}
	for target: ArenaDuelState in get_tree().get_nodes_in_group(SOLO_GROUP):
		if target.health > 0.0:
			target_lives[target.get_instance_id()] = target.life
	return _can_projectile_damage.bind(life, target_lives)


func _can_projectile_damage(box: GunplayHitbox, source_life: int,
		target_lives: Dictionary[int, int]) -> bool:
	if life != source_life or not _can_damage(box):
		return false
	var target := box.receiver as ArenaDuelState
	if not is_instance_valid(target):
		return true
	return target_lives.get(target.get_instance_id(), -1) == target.life


## A fresh exercise starts stocked and healthy; restoration options apply to subsequent lives.
func reset_solo(values: Vector3, spawn_selector: Callable, restore_ammo: bool = true,
		respawn_health_fraction: float = 1.0, automatic_respawn: bool = true,
		initial_spawn: Variant = null) -> bool:
	var previous_spawn := _spawn
	if initial_spawn is Transform3D:
		_spawn = initial_spawn
	var selected: Variant = _spawn if not spawn_selector.is_valid() else spawn_selector.call(self)
	if not selected is Transform3D:
		_spawn = previous_spawn
		return false
	maximum_health = maxf(1.0, values.x)
	_respawn_delay = maxf(0.0, values.y)
	_protection_time = maxf(0.0, values.z)
	configure_solo(spawn_selector, restore_ammo, respawn_health_fraction, automatic_respawn)
	eliminations = 0
	deaths = 0
	_weapon.reset_statistics()
	_respawn_at(selected, true)
	return true


func get_body() -> FpsController:
	return _body


func get_initial_spawn() -> Transform3D:
	return _spawn


func get_hitbox_rids() -> Array[RID]:
	var result: Array[RID] = []
	for area: GunplayHitbox in _zone_centers:
		result.append(area.get_rid())
	return result


func _on_solo_attack(result: Dictionary) -> void:
	if health <= 0.0:
		return
	protection_remaining = 0.0
	_update_protection_visual()
	if result.get("killed", false):
		eliminations += 1
	attack_committed.emit(result)


func _on_solo_impact(result: Dictionary) -> void:
	if health <= 0.0:
		return
	if result.get("killed", false):
		eliminations += 1
	impact_committed.emit(result)


func _build_hitboxes(server: bool) -> void:
	_add_zone(&"head", Vector3(0, 0.919, 0), Vector3(0.24, 0.162, 0.25), server)
	_add_zone(&"torso", Vector3(0, 0.701, 0), Vector3(0.36, 0.275, 0.32), server)
	_add_zone(&"abdomen", Vector3(0, 0.496, 0), Vector3(0.34, 0.135, 0.31), server)
	for side in [-1, 1]:
		_add_zone(&"arm", Vector3(side * 0.233, 0.638, -0.07), Vector3(0.105, 0.208, 0.23), server)
		_add_zone(&"leg", Vector3(side * 0.094, 0.213, 0), Vector3(0.17, 0.426, 0.23), server)


func _add_zone(zone: StringName, center: Vector3, size: Vector3, server: bool) -> void:
	var area := GunplayHitbox.new()
	area.zone = zone
	area.receiver = self if server else null
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	area.add_child(collision)
	add_child(area)
	area.position = center
	_zone_centers[area] = center
	_weapon.hit_exclusions.append(area.get_rid())


func _physics_process(delta: float) -> void:
	sync_hitboxes()
	if health > 0.0:
		protection_remaining = maxf(0.0, protection_remaining - delta)
	else:
		respawn_remaining = maxf(0.0, respawn_remaining - delta)
		_spawn_retry_remaining = maxf(0.0, _spawn_retry_remaining - delta)
		if respawn_remaining <= 0.0 and auto_respawn and _spawn_retry_remaining <= 0.0:
			if not respawn_now():
				_spawn_retry_remaining = SPAWN_RETRY_INTERVAL
	_update_protection_visual()


func sync_hitboxes() -> void:
	var capsule := _body.get_node("Capsule") as CollisionShape3D
	scale.y = (capsule.shape as CapsuleShape3D).height
	_update_lean_hitboxes()


func _update_lean_hitboxes() -> void:
	for area: GunplayHitbox in _zone_centers:
		var center: Vector3 = _zone_centers[area]
		area.position.x = center.x + _body.lean.zone_offset(center.y)
		var weight := clampf((center.y - 0.45) / 0.469, 0.0, 1.0)
		area.rotation.z = -_body.lean.angle() * weight


func receive_hit(damage: float) -> Dictionary:
	var applied := 0.0
	var killed := false
	if health > 0.0 and protection_remaining <= 0.0 and is_finite(damage) and damage > 0.0:
		applied = minf(health, damage)
		health -= applied
		killed = health <= 0.0
		if killed:
			_die()
	return {"damage": applied, "health": health, "killed": killed,
		"target": peer_id, "target_life": life}


func _die() -> void:
	deaths += 1
	respawn_remaining = _respawn_delay
	_spawn_retry_remaining = 0.0
	_equipped_before_death = _weapon.equipped
	_weapon.set_equipped(false)
	_body.set_move_intent(Vector2.ZERO, false, false)
	_body.lean.reset()
	_set_targetable(false)
	if _solo:
		if is_instance_valid(_solo_projectiles):
			_solo_projectiles.clear()
		_update_protection_visual()
		_suspend_solo_actor()
		died.emit(self)


func respawn_now() -> bool:
	var spawn := _spawn
	if _solo and _spawn_selector.is_valid():
		var selected: Variant = _spawn_selector.call(self)
		if not selected is Transform3D:
			return false
		spawn = selected
	_respawn_at(spawn)
	return true


func _respawn_at(spawn: Transform3D, fresh_session: bool = false) -> void:
	var was_dead := health <= 0.0
	life += 1
	health = maximum_health * _respawn_health_fraction if _solo and not fresh_session else maximum_health
	respawn_remaining = 0.0
	_spawn_retry_remaining = 0.0
	protection_remaining = _protection_time
	_body.set_move_intent(Vector2.ZERO, false, false)
	_body.set_spawn_transform(spawn)
	if fresh_session or (_restore_ammo if _solo else not preserve_network_loadout):
		_weapon.restock()
	_weapon.cooldown = 0.0
	if _solo:
		_weapon.cancel_input()
		_weapon.set_equipped(false)
		_weapon.melee_cooldown = 0.0
		_weapon.select_weapon(_weapon.current_slot)
		if was_dead:
			_resume_solo_actor()
	elif preserve_network_loadout:
		_weapon.set_equipped(_equipped_before_death)
	else:
		_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	_set_targetable(true)
	if _solo:
		_update_protection_visual()
		revived.emit(self)


func _suspend_solo_actor() -> void:
	_weapon.cancel_input()
	_body_processing = _body.is_physics_processing()
	_weapon_processing = _weapon.is_physics_processing()
	_body_collision_layer = _body.collision_layer
	_body.set_physics_process(false)
	_weapon.set_physics_process(false)
	_body.velocity = Vector3.ZERO
	_body.set_deferred("collision_layer", 0)
	var weapon_input := _weapon.get_node_or_null("Input")
	if weapon_input != null:
		_weapon_input_enabled = weapon_input.is_processing_unhandled_input()
		weapon_input.set_process_unhandled_input(false)


func _resume_solo_actor() -> void:
	_body.set_physics_process(_body_processing)
	_weapon.set_physics_process(_weapon_processing)
	_body.set_deferred("collision_layer", _body_collision_layer)
	var weapon_input := _weapon.get_node_or_null("Input")
	if weapon_input != null:
		weapon_input.set_process_unhandled_input(_weapon_input_enabled)


func _set_targetable(enabled: bool) -> void:
	for area: Node in get_children():
		area.set_deferred("collision_layer", GunplayHitbox.HIT_LAYER if enabled else 0)


func snapshot() -> Array:
	return [health, maximum_health, respawn_remaining, protection_remaining, eliminations, deaths, life]


func set_preview_height(eye_height: float) -> void:
	scale.y = eye_height + FpsController.EYE_INSET
	_update_lean_hitboxes()


func apply_snapshot(data: Array) -> void:
	var was_alive := health > 0.0
	health = data[0]
	if was_alive != (health > 0.0):
		_set_targetable(health > 0.0)
	maximum_health = data[1]
	respawn_remaining = data[2]
	protection_remaining = data[3]
	eliminations = data[4]
	deaths = data[5]
	life = data[6]
