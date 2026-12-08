extends SceneTree

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
	print("%s %s" % ["PASS" if condition else "FAIL", message])


func _run() -> void:
	var cfg := GunplayConfig.new()
	cfg.lab_projectile_speed = 20.0
	cfg.lab_projectile_gravity = 8.0
	cfg.weapon_range = 40.0
	var state := LabProjectileState.new()
	var exclusions: Array[RID] = []
	state.setup(1, Vector3.ZERO, Vector3.FORWARD, cfg, exclusions)
	_expect(LabProjectileSimulator.step(state, 0.5, null).is_empty(), "Flight does not resolve immediately")
	_expect(state.position.is_equal_approx(Vector3(0, -1, -10)), "Free motion curves down")
	cfg.lab_projectile_gravity = 0.0
	_expect(state.config.lab_projectile_gravity == 8.0, "In-flight definition is isolated from tuning")
	var limited := LabProjectileState.new()
	cfg.weapon_range = 5.0
	limited.setup(2, Vector3.ZERO, Vector3.FORWARD, cfg, exclusions)
	var ended := LabProjectileSimulator.step(limited, 1.0, null)
	_expect(ended.get("kind") == &"expired" and is_equal_approx(limited.distance, 5.0), "Range clamps swept motion")

	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	await physics_frame
	await physics_frame
	var weapon := current_scene.get_node("Player/GunplayWeapon") as GunplayWeapon
	var manager := weapon.projectile_manager
	_expect(is_instance_valid(manager) and not manager.enabled, "Combined lab owns opt-in manager")
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.toggle()
	var toggle := panel.find_child("LabProjectileToggle", true, false) as CheckButton
	_expect(toggle != null and toggle.visible, "F1 exposes the projectile mode in the lab")
	if toggle != null:
		toggle.button_pressed = true
	_expect(manager.enabled, "Toggle selects simulated projectiles")
	panel.toggle()

	# Isolated thin surface in the existing world, above its other geometry.
	var body := StaticBody3D.new()
	body.set_meta(CombatSurface.META, &"metal")
	current_scene.add_child(body)
	body.global_position = Vector3(0, 25, -4)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 4, 0.02)
	shape.shape = box
	body.add_child(shape)
	await physics_frame
	await physics_frame
	cfg.weapon_range = 20.0
	var origin := Vector3(0, 25, 0)
	var events: Array[Dictionary] = []
	manager.resolved.connect(func(event: Dictionary): events.append(event))
	var departure := manager.launch(origin, origin, Vector3.FORWARD, cfg, exclusions)
	_expect(departure.get("kind") == &"launched" and events.is_empty(), "Launch and impact are separate events")
	for index in 30:
		await physics_frame
	_expect(events.size() == 1, "Exactly one terminal event for a swept thin obstacle")
	if not events.is_empty():
		_expect(events[0].get("surface") == &"metal" and events[0].get("blocked", false), "Impact identifies the surface")
		_expect(float(events[0].get("flight_time", 0.0)) > 0.0, "Impact contains non-zero flight time")
	_expect(manager.active.is_empty(), "Terminal projectile is retired")
	manager.clear()
	_expect(manager.last_event.is_empty(), "Reset clears diagnostics")

	# Exercise the real weapon, input buffer, ammo, target and hit statistics.
	var player := current_scene.get_node("Player") as FpsController
	var firing_line := current_scene.get_node("Zones/GunplayLab/FiringLine") as Marker3D
	player.set_spawn_transform(firing_line.global_transform)
	weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	weapon.config.lab_projectile_speed = 20.0
	weapon.config.lab_projectile_gravity = 0.0
	weapon.config.lab_projectile_drag = 0.0
	weapon.config.spread_base = 0.0
	weapon.config.spread_per_shot = 0.0
	weapon.config.spread_limit = 0.0
	for index in 18:
		await physics_frame
	weapon.reset_statistics()
	var loaded := weapon.ammo.loaded
	weapon.set_trigger(true)
	weapon.set_trigger(false)
	for index in 2:
		await physics_frame
	_expect(weapon.shots == 1 and weapon.ammo.loaded == loaded - 1, "A real lab shot spends ammo at departure")
	_expect(weapon.hits == 0 and manager.active.size() == 1, "No hit marker before arrival")
	for index in 30:
		await physics_frame
	_expect(weapon.hits == 1 and weapon.last_impact.get("zone") == &"plate", "Existing target receives delayed damage once")
	_expect(manager.active.is_empty(), "Real weapon projectile retires after collision")
	print("Projectile Lab: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)
