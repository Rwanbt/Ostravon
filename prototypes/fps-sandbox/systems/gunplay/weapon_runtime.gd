class_name GunplayWeapon
extends Node

signal fired(result: Dictionary)
signal statistics_reset
signal projectile_impact(result: Dictionary)
signal projectile_resolved(result: Dictionary)
signal reloading(duration: float)
signal equipment_changed(equipped: bool)
signal weapon_changed(slot: Slot)

enum Slot { PISTOL, SMG, SNIPER }

const DEFAULT_PISTOL := preload("res://systems/gunplay/pistol_config.tres")
const DEFAULT_SMG := preload("res://systems/gunplay/p90_config.tres")
const DEFAULT_SNIPER := preload("res://systems/gunplay/sniper_preview_config.tres")

enum FireStatus { NONE, FIRED, BUFFERED, COOLDOWN, EMPTY, STOWED, RELOADING, INCOMPATIBLE, CAPTURE_LOST, PROJECTILE_LIMIT, DRAWING }

const TRIGGER_BUFFER_SECONDS: float = 0.10

@export var config: GunplayConfig
@export var experimental_secondary: GunplayConfig
var arena_sniper := false
@onready var player := get_parent() as FpsController
@onready var camera := player.get_node("ViewPivot/FirstPersonCamera") as Camera3D

var ammo := GunplayAmmunition.new()
var resolver := GunplayHitscan.new()
var handling := GunplayHandling.new()
var spread_random := RandomNumberGenerator.new()
var current_slot: Slot = Slot.PISTOL
var weapon_revision := 0
var aim_recoil := Vector2.ZERO
var _configs: Array[GunplayConfig] = []
var _magazines: Array[GunplayAmmunition] = []
var _automatic_stream := false
var server_ballistics := false
# Assigned only by the combined local Movement/Gunplay Lab.
var projectile_manager: LabProjectileManager
var damage_policy: Callable
var projectile_damage_policy_factory: Callable
var third_person_aim := false
## +1 (right) or -1 (left). Pushed by FpsPresentation, which owns the camera
## side: the barrel, the shoulder line and the obstruction test all follow the
## shoulder the player is actually behind.
var aim_shoulder: float = 1.0
## Registered by GunplayWeaponVisual. Returns the barrel position of the mount
## that is actually drawn, or null when the weapon has no visible presentation.
var muzzle_provider: Callable
var hit_exclusions: Array[RID] = []
var _shot_command: int = 0
var equipped: bool = false
## Lab convenience, one switch for every carried weapon: the reserve never runs
## out, but a magazine still empties and must be reloaded, so the reload loop
## stays exactly the same. Kept out of _reset_actions so a respawn keeps it.
var infinite_ammo: float = 0.0
var aim_requested: bool = false
var cooldown: float = 0.0
## Time left before the drawn weapon is up and may fire. The duration is the
## weapon's own draw_time, so a heavy gun locks the trigger longer; the state is
## replicated so a client cannot fire before the server's body is ready either.
var draw_remaining: float = 0.0
var reload_remaining: float = 0.0
var reload_duration: float = 0.0
var melee_cooldown: float = 0.0
var shots: int = 0
var hits: int = 0
var total_damage: float = 0.0
var last_impact: Dictionary = {}
var hit_flash: float = 0.0
var elapsed: float = 0.0
var first_shot_time: float = -1.0
var kill_time: float = -1.0
## A survival session can carry no firearm at all. The node still exists because
## it also owns the melee presentation (bare-hand punch), but every draw, reload
## and shot is refused and ammunition stays at zero.
var firearms_enabled: bool = true
## Emitted by the presentation when the fist reaches the contact beat of the
## shared melee pose. Gameplay listens to it so a harvest lands on the impact
## instead of on the click.
signal strike_contact
var _target_started: Dictionary[int, float] = {}
var fire_status: FireStatus = FireStatus.NONE
var _trigger_expires: float = -1.0
var _trigger_down := false


func _ready() -> void:
	_configs.assign([config, defaults_for(Slot.SMG).duplicate() as GunplayConfig,
		DEFAULT_SNIPER.duplicate() as GunplayConfig])
	# Each carried weapon owns its mutable tuning; the authored resources remain defaults.
	for definition in _configs:
		definition.projectile_profile = definition.projectile_profile.snapshot()
	_magazines.assign([ammo, GunplayAmmunition.new(), GunplayAmmunition.new()])
	restock()
	player.respawned.connect(_reset_actions)


func attach_lab_projectiles(manager: LabProjectileManager) -> void:
	if projectile_manager == manager:
		return
	if is_instance_valid(projectile_manager):
		projectile_manager.resolved.disconnect(_on_projectile_resolved)
		player.respawned.disconnect(projectile_manager.clear)
	projectile_manager = manager
	if is_instance_valid(manager):
		manager.resolved.connect(_on_projectile_resolved)
		player.respawned.connect(manager.clear)


## Called by the presenting visual, which alone knows which mount is drawn.
func set_muzzle_provider(provider: Callable) -> void:
	muzzle_provider = provider


func _on_projectile_resolved(result: Dictionary) -> void:
	if float(result.get("damage", 0.0)) > 0.0:
		_register_hit(result)
	if result.has("normal"):
		projectile_impact.emit(result)
	projectile_resolved.emit(result)


func present_confirmed_projectile(result: Dictionary, local: bool) -> void:
	if local and float(result.get("damage", 0.0)) > 0.0:
		_register_hit(result)
	if result.has("normal"):
		projectile_impact.emit(result)
	projectile_resolved.emit(result)


func config_for(slot: Slot) -> GunplayConfig:
	return _configs[slot]


func defaults_for(slot: Slot) -> GunplayConfig:
	if slot == Slot.SMG:
		return experimental_secondary if experimental_secondary != null else DEFAULT_SMG
	return DEFAULT_SNIPER if slot == Slot.SNIPER else DEFAULT_PISTOL


func ammo_for(slot: Slot) -> GunplayAmmunition:
	return _magazines[slot]


func restock() -> void:
	for slot in _magazines.size():
		var definition := _configs[slot]
		if firearms_enabled:
			_magazines[slot].stock(definition.capacity(), definition.reserve_capacity)
		else:
			_magazines[slot].stock(0, 0)


## Removes every firearm from a session: no ammunition, no draw, no input.
## @pre Call after the node is ready, so the magazines exist.
func disable_firearms() -> void:
	firearms_enabled = false
	ammo.stock(0, 0)
	for magazine: GunplayAmmunition in _magazines:
		magazine.stock(0, 0)
	set_equipped(false)
	var input := get_node_or_null("Input") as Node
	if input != null:
		input.set_process_unhandled_input(false)
		input.set_physics_process(false)


## Presentation-only fist strike. It reuses the shared melee pose (first-person
## arms, torso accent and the world punch) without damage, ammunition or a
## drawn weapon; strike_contact marks the impact beat.
func present_bare_strike() -> void:
	fired.emit({"melee": true, "bare_hands": true})


func select_weapon(slot: Slot) -> void:
	if not firearms_enabled:
		return
	if slot != current_slot:
		_change_weapon(slot, weapon_revision + 1)
	set_equipped(true)


func replicate_weapon(slot: int, revision: int) -> bool:
	if revision < weapon_revision or slot < Slot.PISTOL or slot > Slot.SNIPER or (slot == Slot.SNIPER and not arena_sniper):
		return false
	if slot != current_slot:
		_change_weapon(slot as Slot, revision)
	else:
		weapon_revision = revision
	return true


func _change_weapon(slot: Slot, revision: int) -> void:
	current_slot = slot
	weapon_revision = revision
	config = _configs[slot]
	ammo = _magazines[slot]
	_reset_actions()
	# The incoming weapon has to come up before it can fire: a switch is a draw.
	draw_remaining = config.draw_time if equipped else 0.0
	weapon_changed.emit(slot)


func sensitivity_multiplier() -> float:
	return lerpf(1.0, config.aim_sensitivity, handling.aim_fraction)


func set_equipped(value: bool) -> void:
	if value and not firearms_enabled:
		return
	if equipped == value:
		return
	equipped = value
	_reset_actions()
	draw_remaining = config.draw_time if value else 0.0
	equipment_changed.emit(value)


## @return true while the drawn weapon is still coming up: the trigger is locked
## for the weapon's own draw time.
func is_drawing() -> bool:
	return draw_remaining > 0.0


func set_trigger(pressed: bool) -> void:
	var fresh := pressed and not _trigger_down
	_trigger_down = pressed
	if not pressed or fresh:
		_automatic_stream = false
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
	if not config.automatic:
		set_trigger(false)
	if _trigger_expires >= 0.0:
		_shot_command = command


func present_confirmed_shot(result: Dictionary, ordinal: int, local: bool) -> void:
	shots = ordinal
	if local and float(result.get("damage", 0.0)) > 0.0:
		_register_hit(result)
	var revision: int = result.get("weapon_revision", weapon_revision)
	if not replicate_weapon(int(result.get("weapon_slot", current_slot)), revision):
		return
	set_equipped(true)
	aim_recoil = result.get("aim_recoil", aim_recoil)
	# The server has no barrel to draw, so it publishes the logical muzzle. The
	# local client owns the presentation and restores the visible one.
	var rendered: Variant = _rendered_muzzle() if local else null
	if rendered != null and result.has("tracer_origin"):
		result = result.duplicate()
		result["tracer_origin"] = rendered
	fired.emit(result)


func present_confirmed_melee(result: Dictionary, local: bool) -> void:
	if local and float(result.get("damage", 0.0)) > 0.0:
		_register_hit(result)
	fired.emit(result)


func cancel_input() -> void:
	if _trigger_expires >= 0.0:
		fire_status = FireStatus.CAPTURE_LOST
	_trigger_expires = -1.0
	_trigger_down = false
	_automatic_stream = false
	aim_requested = false


func can_act() -> bool:
	return _posture_refusal() == FireStatus.NONE


func _posture_refusal() -> FireStatus:
	if not equipped:
		return FireStatus.STOWED
	if player.swimming or player.floating_prone or player.is_parkouring() or GunplayHandling.stance_for(player.get_movement_state()) == GunplayHandling.Stance.HANDS_BUSY:
		return FireStatus.INCOMPATIBLE
	return FireStatus.NONE


func _fire_refusal() -> FireStatus:
	var blocked := _posture_refusal()
	if blocked != FireStatus.NONE:
		return blocked
	if is_drawing():
		return FireStatus.DRAWING
	if reload_remaining > 0.0:
		return FireStatus.RELOADING
	if ammo.loaded <= 0:
		return FireStatus.EMPTY
	if _uses_lab_projectiles() and not projectile_manager.has_capacity():
		return FireStatus.PROJECTILE_LIMIT
	return FireStatus.NONE


func _uses_lab_projectiles() -> bool:
	return is_instance_valid(projectile_manager) and projectile_manager.enabled


## Cycles to the other carried weapon. The wheel is the natural control, so the
## refusal rules are the ones the slot keys already obey.
func cycle_weapon(step: int = 1) -> bool:
	if _hands_busy():
		return false
	var slots: Array[Slot] = [Slot.PISTOL, Slot.SMG]
	if arena_sniper:
		slots.append(Slot.SNIPER)
	var next := slots[(slots.find(current_slot) + step + slots.size()) % slots.size()]
	select_weapon(next)
	return true


## Player-requested selection (slot keys, network EQUIP): refused, like the
## wheel, while both hands are busy. select_weapon stays unconditional for
## respawn and replication.
func request_weapon(slot: Slot) -> bool:
	if _hands_busy() or (slot == Slot.SNIPER and not arena_sniper):
		return false
	select_weapon(slot)
	return true


func _hands_busy() -> bool:
	return player.swimming or player.floating_prone or player.is_parkouring() or GunplayHandling.stance_for(player.get_movement_state()) \
		== GunplayHandling.Stance.HANDS_BUSY


func melee_refusal() -> FireStatus:
	if _hands_busy():
		return FireStatus.INCOMPATIBLE
	return FireStatus.COOLDOWN if melee_cooldown > 0.0 else FireStatus.NONE


## Strikes in front of the player without spending ammunition. Returns true when
## the strike landed, so the caller can confirm it to the local client.
func request_melee() -> bool:
	if melee_refusal() != FireStatus.NONE:
		return false
	melee_cooldown = GunplayMelee.COOLDOWN_SECONDS
	var aim := _shot_geometry()
	var exclusions := hit_exclusions.duplicate()
	exclusions.append(player.get_rid())
	var result := GunplayMelee.resolve(player.get_world_3d().direct_space_state, aim.origin,
		_intended_direction(aim), exclusions, damage_policy)
	# The strike always reports, so the viewmodel can swing on a miss as well;
	# only the returned value says whether something was actually in reach.
	var landed := not result.is_empty()
	result["weapon_slot"] = current_slot
	result["weapon_revision"] = weapon_revision
	result["melee"] = true
	if float(result.get("damage", 0.0)) > 0.0:
		_register_hit(result)
	fired.emit(result)
	return landed


func can_reload_here() -> bool:
	# Reload is independent of firing and aim. Only a holster or an action
	# requiring both hands on the environment prevents magazine manipulation.
	return equipped and not player.is_parkouring()


func request_reload() -> void:
	if can_reload_here() and reload_remaining <= 0.0 and cooldown <= 0.0 \
			and ammo.loaded < config.capacity() \
			and (infinite_ammo >= 0.5 or ammo.reserve > 0):
		reload_duration = config.reload_time
		reload_remaining = reload_duration
		_trigger_expires = -1.0
		reloading.emit(reload_duration)


func reload_progress() -> float:
	return 1.0 - reload_remaining / reload_duration if reload_remaining > 0.0 else 0.0


func _physics_process(delta: float) -> void:
	elapsed += delta
	draw_remaining = maxf(0.0, draw_remaining - delta)
	melee_cooldown = maxf(0.0, melee_cooldown - delta)
	hit_flash = maxf(0.0, hit_flash - delta)
	var minimum := -delta if _automatic_stream and _trigger_down else 0.0
	cooldown = maxf(minimum, cooldown - delta)
	aim_recoil *= exp(-config.aim_recoil_return * delta)
	ammo.reconcile_capacity(config.capacity())
	if reload_remaining > 0.0:
		if not can_reload_here():
			reload_remaining = 0.0
		else:
			reload_remaining = maxf(0.0, reload_remaining - delta)
			if reload_remaining <= 0.0:
				if infinite_ammo >= 0.5:
					# The reserve is endless, so the magazine fills without drawing from it.
					ammo.loaded = config.capacity()
				else:
					ammo.refill(config.capacity())
	var stance := GunplayHandling.stance_for(player.get_movement_state())
	var speed_ratio := player.horizontal_speed / maxf(player.sprint_speed, 0.01)
	var scope_ready := config.scope_zoom <= 1.0 or stance != GunplayHandling.Stance.SPRINT
	handling.advance(delta, stance, speed_ratio, can_act() and aim_requested and scope_ready and reload_remaining <= 0.0, config)
	_consume_trigger()


func _consume_trigger() -> void:
	var held := config.automatic and _trigger_down
	if _trigger_expires < 0.0 and not held:
		return
	var refusal := _fire_refusal()
	if refusal != FireStatus.NONE:
		_trigger_expires = -1.0
		fire_status = refusal
	elif not held and elapsed > _trigger_expires + 0.00001:
		_trigger_expires = -1.0
		fire_status = FireStatus.COOLDOWN
	elif cooldown <= 0.00001:
		_trigger_expires = -1.0
		_fire()


func _fire() -> void:
	if not ammo.consume():
		return
	fire_status = FireStatus.FIRED
	# Retain a fractional tick within a burst so 12.5 shots/s does not round down to 12.
	var carry := minf(0.0, cooldown) if _automatic_stream else 0.0
	cooldown = 1.0 / maxf(config.fire_rate, 0.1) + carry
	_automatic_stream = config.automatic and _trigger_down
	shots += 1
	if first_shot_time < 0.0:
		first_shot_time = elapsed
	var aim := _shot_geometry()
	var eye := aim.origin
	var direction := _intended_direction(aim)
	var muzzle := _muzzle(aim)
	# Presentation starts where the drawn barrel is; the simulation keeps the
	# logical muzzle so a hidden or observer weapon still shoots consistently.
	var rendered: Variant = _rendered_muzzle()
	var visible_muzzle: Vector3 = muzzle if rendered == null else rendered
	var cone := handling.spread(config)
	var sampled := handling.sample(direction, cone, spread_random.randf(), spread_random.randf())
	var result: Dictionary
	if _uses_lab_projectiles():
		var exclusions := hit_exclusions.duplicate()
		exclusions.append(player.get_rid())
		var policy: Callable = projectile_damage_policy_factory.call() if projectile_damage_policy_factory.is_valid() \
			else damage_policy
		result = projectile_manager.launch(eye, visible_muzzle, sampled, config, exclusions, policy)
	else:
		result = resolver.resolve(player.get_world_3d().direct_space_state,
			eye, sampled, muzzle, player.get_rid(), config, hit_exclusions, true, damage_policy)
		# Render only along the verified segment; do not draw through close cover.
		if (result["position"] as Vector3 - muzzle).dot(sampled) > 0.0:
			result["tracer_origin"] = visible_muzzle
	if server_ballistics:
		result["command"] = _shot_command
		result["tick"] = Engine.get_physics_frames()
	result["spread_degrees"] = cone
	result["shot_direction"] = sampled
	result["aim_direction"] = direction
	result["weapon_slot"] = current_slot
	result["weapon_revision"] = weapon_revision
	_apply_aim_impulse()
	result["aim_recoil"] = aim_recoil
	handling.record_shot(config)
	if float(result.get("damage", 0.0)) > 0.0:
		_register_hit(result)
	fired.emit(result)


## The aim axis of the weapon frame, before the shoulder convergence.
func aim_direction() -> Vector3:
	return -_shot_geometry().basis.z


## The exact direction the next shot will take, spread excluded. The reticle
## draws this in first person, where the eye is the shot origin.
func aim_ray_direction() -> Vector3:
	return _intended_direction(_shot_geometry())


## @return the world point the next shot aims at, before spread. In local
## shoulder view it is the point the active camera sees at the screen centre, so
## the impact projects onto the fixed crosshair. Everywhere else it is the
## deterministic shoulder target the server, replicas and headless runs resolve.
func aim_point() -> Vector3:
	var aim := _shot_geometry()
	var exclusions := hit_exclusions.duplicate()
	exclusions.append(player.get_rid())
	return _aim_point(aim, exclusions)


## Whether a holstered player has a melee target in reach and not behind cover.
## The reticle tint uses it; it resolves no damage and stays local.
func preview_melee_reach() -> bool:
	if equipped or _hands_busy():
		return false
	var aim := _shot_geometry()
	var exclusions := hit_exclusions.duplicate()
	exclusions.append(player.get_rid())
	return GunplayMelee.has_reachable_target(player.get_world_3d().direct_space_state,
		aim.origin, _intended_direction(aim), exclusions)


func preview_impact() -> Vector3:
	var aim := _shot_geometry()
	var direction := _intended_direction(aim)
	return resolver.resolve(player.get_world_3d().direct_space_state, aim.origin, direction,
		_muzzle(aim), player.get_rid(), config, hit_exclusions, false)["position"]


## @return true when world geometry crosses the eye -> logical-muzzle segment,
## i.e. when _fire would resolve on near cover instead of the aimed target. A
## hitbox on that segment is a point-blank target, not cover. Side-effect free:
## no damage, no statistics, no cooldown.
func shot_obstructed() -> bool:
	var aim := _shot_geometry()
	var exclusions := hit_exclusions.duplicate()
	exclusions.append(player.get_rid())
	return resolver.obstructed(player.get_world_3d().direct_space_state, aim.origin,
		_muzzle(aim), exclusions)


func ammo_status() -> String:
	if infinite_ammo >= 0.5:
		return "%d / ∞" % ammo.loaded
	var stock := "%d / %d" % [ammo.loaded, ammo.reserve]
	return stock + " · Épuisé" if ammo.loaded == 0 and ammo.reserve == 0 else stock


func _muzzle(aim: Transform3D) -> Vector3:
	var offset := config.hip_muzzle_offset.lerp(config.aim_muzzle_offset, handling.aim_fraction)
	# The drawn weapon is on the camera's shoulder, so the logical barrel follows
	# the same side instead of staying on the authored right-hand calibration.
	offset.x *= aim_shoulder
	return aim * offset


## @return the barrel of the mount that is drawn, or null when the visual has no
## weapon to show. Gameplay never requires it: the logical muzzle stays the
## authority for the shot, this only places what the player can see.
func _rendered_muzzle() -> Variant:
	if not muzzle_provider.is_valid():
		return null
	return muzzle_provider.call()


## @return the shoulder target the deterministic model resolves, or, when this
## body owns a local shoulder camera, the point that camera sees at screen
## centre. The camera point is presentation-only: server ballistics, replicas,
## network clients without a resolving weapon and headless bodies keep the
## shoulder model so the wire and the server never diverge.
func _aim_point(aim: Transform3D, exclusions: Array[RID]) -> Vector3:
	var centred := _camera_centre_point(aim, exclusions)
	if centred.is_finite():
		return centred
	var pivot := (camera.get_parent() as Node3D).global_transform.orthonormalized()
	return resolver.shoulder_target(player.get_world_3d().direct_space_state, pivot, aim_recoil,
		handling.aim_fraction, handling.stance, config.weapon_range, exclusions, aim_shoulder)


func _camera_centre_point(aim: Transform3D, exclusions: Array[RID]) -> Vector3:
	if not third_person_aim or server_ballistics or not is_physics_processing():
		return Vector3.INF
	if player.get_node_or_null("LocalInput") == null:
		return Vector3.INF
	var active := player.get_viewport().get_camera_3d()
	# The first-person eye is the shot origin, so only a distinct active camera
	# (the shoulder rig) needs the shot to converge on what it shows.
	if active == null or active == camera:
		return Vector3.INF
	var origin := active.global_position
	var point := resolver.camera_target(player.get_world_3d().direct_space_state,
		active.global_transform, aim.origin, config.weapon_range, exclusions)
	# A clipped shoulder camera can see the body it rides: a target between the
	# camera and the eye is not a shot target, so the shoulder model stays.
	if origin.distance_to(point) <= origin.distance_to(aim.origin):
		return Vector3.INF
	if aim.origin.direction_to(point).dot(-aim.basis.z) <= 0.05:
		return Vector3.INF
	return point


func _intended_direction(aim: Transform3D) -> Vector3:
	if not third_person_aim:
		return -aim.basis.z
	var exclusions := hit_exclusions.duplicate()
	exclusions.append(player.get_rid())
	var toward := aim.origin.direction_to(_aim_point(aim, exclusions))
	# A wall clipped by the shoulder camera can be behind the player.
	return toward if toward.dot(-aim.basis.z) > 0.05 else -aim.basis.z


func _shot_geometry() -> Transform3D:
	var pivot := (camera.get_parent() as Node3D).global_transform.orthonormalized()
	var recoil := Vector3(deg_to_rad(aim_recoil.x), deg_to_rad(aim_recoil.y), 0.0)
	return Transform3D(pivot.basis * Basis.from_euler(recoil), pivot.origin)


func _apply_aim_impulse() -> void:
	var side := 1.0 if shots % 2 == 0 else -1.0
	var impulse := Vector2(config.recoil_vertical, config.recoil_horizontal * side)
	aim_recoil = (aim_recoil + impulse * config.aim_recoil_scale * handling.modifiers.y).limit_length(10.0)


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
	statistics_reset.emit()
	if is_instance_valid(projectile_manager):
		projectile_manager.clear()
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
	aim_recoil = Vector2.ZERO
	reload_remaining = 0.0
