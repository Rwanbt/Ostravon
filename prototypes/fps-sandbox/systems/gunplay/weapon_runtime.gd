class_name GunplayWeapon
extends Node

signal fired(result: Dictionary)
signal reloading(duration: float)
signal equipment_changed(equipped: bool)

enum FireStatus { NONE, FIRED, BUFFERED, COOLDOWN, EMPTY, STOWED, RELOADING, INCOMPATIBLE, CAPTURE_LOST }

const TRIGGER_BUFFER_SECONDS: float = 0.10

@export var config: GunplayConfig
@onready var player := get_parent() as FpsController
@onready var camera := player.get_node("ViewPivot/FirstPersonCamera") as Camera3D

var ammo := GunplayAmmunition.new()
var resolver := GunplayHitscan.new()
var handling := GunplayHandling.new()
var spread_random := RandomNumberGenerator.new()
var muzzle_provider: Callable
var server_ballistics := false
var hit_exclusions: Array[RID] = []
var _shot_command: int = 0
var equipped: bool = false
var aim_requested: bool = false
var cooldown: float = 0.0
var reload_remaining: float = 0.0
var reload_duration: float = 0.0
var shots: int = 0
var hits: int = 0
var total_damage: float = 0.0
var last_impact: Dictionary = {}
var hit_flash: float = 0.0
var elapsed: float = 0.0
var first_shot_time: float = -1.0
var kill_time: float = -1.0
var _target_started: Dictionary[int, float] = {}
var fire_status: FireStatus = FireStatus.NONE
var _trigger_expires: float = -1.0
var _trigger_down := false


func _ready() -> void:
	ammo.stock(config.capacity(), 48)
	player.respawned.connect(_reset_actions)


func set_equipped(value: bool) -> void:
	if equipped == value:
		return
	equipped = value
	_reset_actions()
	equipment_changed.emit(value)


func set_trigger(pressed: bool) -> void:
	var fresh := pressed and not _trigger_down
	_trigger_down = pressed
	if not fresh:
		return
	if reload_remaining > 0.0 and can_act() and ammo.loaded > 0 and cooldown <= TRIGGER_BUFFER_SECONDS:
		reload_remaining = 0.0
	var refusal := _fire_refusal()
	if refusal != FireStatus.NONE:
		_trigger_expires = -1.0
		fire_status = refusal
		return
	_trigger_expires = elapsed + TRIGGER_BUFFER_SECONDS
	fire_status = FireStatus.BUFFERED if cooldown > 0.0 else FireStatus.NONE


func request_network_shot(command: int) -> void:
	set_trigger(true)
	set_trigger(false)
	if _trigger_expires >= 0.0:
		_shot_command = command


func present_confirmed_shot(result: Dictionary, ordinal: int, local: bool) -> void:
	shots = ordinal
	if local and float(result.get("damage", 0.0)) > 0.0:
		_register_hit(result)
	fired.emit(result)


func cancel_input() -> void:
	if _trigger_expires >= 0.0:
		fire_status = FireStatus.CAPTURE_LOST
	_trigger_expires = -1.0
	_trigger_down = false
	aim_requested = false


func can_act() -> bool:
	return _posture_refusal() == FireStatus.NONE


func _posture_refusal() -> FireStatus:
	if not equipped:
		return FireStatus.STOWED
	if player.is_parkouring() or GunplayHandling.stance_for(player.get_movement_state()) == GunplayHandling.Stance.HANDS_BUSY:
		return FireStatus.INCOMPATIBLE
	return FireStatus.NONE


func _fire_refusal() -> FireStatus:
	var blocked := _posture_refusal()
	if blocked != FireStatus.NONE:
		return blocked
	if reload_remaining > 0.0:
		return FireStatus.RELOADING
	if ammo.loaded <= 0 and config.infinite_ammo < 0.5:
		return FireStatus.EMPTY
	return FireStatus.NONE


func can_reload_here() -> bool:
	return can_act() and player.get_movement_state() in [
		FpsController.State.IDLE, FpsController.State.WALKING, FpsController.State.CROUCHED]


func request_reload() -> void:
	if can_reload_here() and reload_remaining <= 0.0 and cooldown <= 0.0 \
			and ammo.loaded < config.capacity() and ammo.reserve > 0 and config.infinite_ammo < 0.5:
		reload_duration = config.reload_time
		reload_remaining = reload_duration
		_trigger_expires = -1.0
		reloading.emit(reload_duration)


func reload_progress() -> float:
	return 1.0 - reload_remaining / reload_duration if reload_remaining > 0.0 else 0.0


func _physics_process(delta: float) -> void:
	elapsed += delta
	hit_flash = maxf(0.0, hit_flash - delta)
	cooldown = maxf(0.0, cooldown - delta)
	ammo.reconcile_capacity(config.capacity())
	if reload_remaining > 0.0:
		if player.is_parkouring():
			reload_remaining = 0.0
		else:
			reload_remaining = maxf(0.0, reload_remaining - delta)
			if reload_remaining <= 0.0 and config.infinite_ammo < 0.5:
				ammo.refill(config.capacity())
	var stance := GunplayHandling.stance_for(player.get_movement_state())
	var speed_ratio := player.horizontal_speed / maxf(player.sprint_speed, 0.01)
	handling.advance(delta, stance, speed_ratio, can_act() and aim_requested and reload_remaining <= 0.0, config)
	_consume_trigger()


func _consume_trigger() -> void:
	if _trigger_expires < 0.0:
		return
	var refusal := _fire_refusal()
	if refusal != FireStatus.NONE:
		_trigger_expires = -1.0
		fire_status = refusal
	elif elapsed > _trigger_expires + 0.00001:
		_trigger_expires = -1.0
		fire_status = FireStatus.COOLDOWN
	elif cooldown <= 0.00001:
		_trigger_expires = -1.0
		_fire()


func _fire() -> void:
	if not ammo.consume(config.infinite_ammo >= 0.5):
		return
	fire_status = FireStatus.FIRED
	cooldown = 1.0 / maxf(config.fire_rate, 0.1)
	shots += 1
	if first_shot_time < 0.0:
		first_shot_time = elapsed
	var aim := _shot_geometry()
	var eye := aim.origin
	var direction := -aim.basis.z
	var muzzle := aim * Vector3(0.16, -0.12, -0.51)
	if not server_ballistics and muzzle_provider.is_valid():
		muzzle = muzzle_provider.call()
	var aim_camera := player.get_viewport().get_camera_3d()
	if not server_ballistics and aim_camera != null and aim_camera != camera:
		var center := camera.get_viewport().get_visible_rect().get_center()
		eye = aim_camera.project_ray_origin(center)
		direction = aim_camera.project_ray_normal(center)
		# The third-person eye can be several metres behind the character.
		var reticle_query := PhysicsRayQueryParameters3D.create(eye,
			eye + direction * (config.weapon_range + 4.0), GunplayHitscan.WORLD_AND_TARGETS, [player.get_rid()])
		reticle_query.collide_with_areas = true
		var point: Vector3 = player.get_world_3d().direct_space_state.intersect_ray(reticle_query).get(
			"position", eye + direction * config.weapon_range)
		eye = camera.global_position
		direction = eye.direction_to(point)
	var cone := handling.spread(config)
	var sampled := handling.sample(direction, cone, spread_random.randf(), spread_random.randf())
	var result := resolver.resolve(player.get_world_3d().direct_space_state,
		eye, sampled, muzzle, player.get_rid(), config, hit_exclusions)
	if server_ballistics:
		result["command"] = _shot_command
		result["tick"] = Engine.get_physics_frames()
	result["spread_degrees"] = cone
	result["shot_direction"] = sampled
	handling.record_shot(config)
	if float(result.get("damage", 0.0)) > 0.0:
		_register_hit(result)
	fired.emit(result)


func _shot_geometry() -> Transform3D:
	if server_ballistics:
		return (camera.get_parent() as Node3D).global_transform.orthonormalized()
	var center := camera.get_viewport().get_visible_rect().get_center()
	return Transform3D(Basis.looking_at(camera.project_ray_normal(center)), camera.project_ray_origin(center))


func _register_hit(result: Dictionary) -> void:
	hits += 1
	total_damage += float(result.damage)
	last_impact = result
	hit_flash = 0.16
	if result.killed:
		var target := int(result.target)
		kill_time = elapsed - float(_target_started.get(target, elapsed))
		_target_started.erase(target)
	elif not _target_started.has(int(result.target)):
		_target_started[int(result.target)] = elapsed


func reset_statistics() -> void:
	shots = 0
	hits = 0
	total_damage = 0.0
	last_impact = {}
	_target_started.clear()
	first_shot_time = -1.0
	kill_time = -1.0
	hit_flash = 0.0


func _reset_actions() -> void:
	cancel_input()
	handling.reset()
	reload_remaining = 0.0
