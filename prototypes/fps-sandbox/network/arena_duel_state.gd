class_name ArenaDuelState
extends Node3D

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
		if respawn_remaining <= 0.0:
			_respawn()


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
	if health > 0.0 and protection_remaining <= 0.0:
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
	_weapon.set_equipped(false)
	_body.set_move_intent(Vector2.ZERO, false, false)
	_body.lean.reset()
	_set_targetable(false)


func _respawn() -> void:
	life += 1
	health = maximum_health
	protection_remaining = _protection_time
	_body.set_move_intent(Vector2.ZERO, false, false)
	_body.set_spawn_transform(_spawn)
	_weapon.restock()
	_weapon.cooldown = 0.0
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	_set_targetable(true)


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
