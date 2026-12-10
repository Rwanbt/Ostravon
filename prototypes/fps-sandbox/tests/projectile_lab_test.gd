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
	create_timer(50.0).timeout.connect(func(): quit(1))
	var cfg := GunplayConfig.new()
	cfg.projectile_profile.initial_speed = 20.0
	cfg.projectile_profile.gravity = 8.0
	cfg.projectile_profile.damping = 0.0
	cfg.projectile_profile.maximum_distance = 40.0
	var state := LabProjectileState.new()
	var exclusions: Array[RID] = []
	state.setup(1, Vector3.ZERO, Vector3.FORWARD, cfg, exclusions)
	_expect(LabProjectileSimulator.step(state, 0.5, null).is_empty(), "Flight does not resolve immediately")
	_expect(state.position.is_equal_approx(Vector3(0, -1, -10)), "Free motion curves down")
	cfg.projectile_profile.gravity = 0.0
	_expect(state.config.projectile_profile.gravity == 8.0, "In-flight definition is isolated from tuning")
	var limited := LabProjectileState.new()
	cfg.projectile_profile.maximum_distance = 5.0
	limited.setup(2, Vector3.ZERO, Vector3.FORWARD, cfg, exclusions)
	var ended := LabProjectileSimulator.step(limited, 1.0, null)
	_expect(ended.get("kind") == &"expired" and is_equal_approx(limited.distance, 5.0), "Range clamps swept motion")
	_expect(LabProjectileSimulator.step(limited, 0.1, null).is_empty(), "Terminal event is emitted once")
	var damped := LabProjectileState.new()
	var segmented := LabProjectileState.new()
	cfg.projectile_profile.maximum_distance = 200.0
	cfg.projectile_profile.gravity = 9.81
	cfg.projectile_profile.damping = 0.2
	damped.setup(3, Vector3.ZERO, Vector3.FORWARD, cfg, exclusions)
	segmented.setup(4, Vector3.ZERO, Vector3.FORWARD, cfg, exclusions)
	_expect(LabProjectileSimulator.step(damped, 0.0, null).is_empty() and damped.age == 0.0, "Zero time does not expire a projectile")
	LabProjectileSimulator.step(damped, 1.0, null)
	for index in 60:
		LabProjectileSimulator.step(segmented, 1.0 / 60.0, null)
	_expect(damped.position.distance_to(segmented.position) < 0.001 and damped.velocity.distance_to(segmented.velocity) < 0.001, "Damped integration is independent of free-motion step subdivision")
	var pistol := preload("res://systems/gunplay/pistol_config.tres") as GunplayConfig
	var smg := preload("res://systems/gunplay/p90_config.tres") as GunplayConfig
	_expect(is_equal_approx(pistol.projectile_profile.gravity, smg.projectile_profile.gravity) and is_equal_approx(pistol.projectile_profile.gravity, 9.81), "Ordinary weapon profiles use the same gravity")
	_expect(pistol.projectile_profile.initial_speed != smg.projectile_profile.initial_speed and pistol.projectile_profile.maximum_distance != smg.projectile_profile.maximum_distance, "Weapon profiles differ in flight speed and range")
	_expect(pistol.projectile_profile.initial_speed >= 350.0 and smg.projectile_profile.initial_speed >= 350.0, "Default gameplay profiles are not slow-motion debug profiles")
	_expect(CombatSurface.profile(&"unknown") == CombatSurface.profile(CombatSurface.DEFAULT), "Unknown surfaces fall back consistently")

	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	await physics_frame
	await physics_frame
	var weapon := current_scene.get_node("Player/GunplayWeapon") as GunplayWeapon
	var manager := weapon.projectile_manager
	_expect(is_instance_valid(manager) and not manager.enabled, "Combined lab owns opt-in manager")
	var lab := current_scene.get_node("Zones/GunplayLab") as Node3D
	_expect(lab.get_node("Mark5").get_child_count() == 0, "Distance labels have no invisible hitboxes")
	for id in CombatSurface.SAMPLES:
		var sample := lab.get_node("Surface_%s" % id) as StaticBody3D
		var data := CombatSurface.profile(id)
		_expect(CombatSurface.identify(sample) == id and is_equal_approx(sample.physics_material_override.friction, float(data["friction"])) and is_equal_approx(sample.physics_material_override.bounce, float(data["bounce"])), "Surface sample uses its physical profile: %s" % id)
	var dummy := lab.get_node("Statique") as GunplayDummy
	var fatal := dummy.receive_hit(dummy.health)
	var repeated := dummy.receive_hit(10.0)
	_expect(fatal["killed"] and not repeated["killed"] and repeated["damage"] == 0.0, "Dead dummy cannot be killed a second time in one tick")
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
	cfg.projectile_profile.maximum_distance = 20.0
	cfg.projectile_profile.damping = 0.0
	cfg.projectile_profile.gravity = 0.0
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
	weapon.config.projectile_profile.initial_speed = 20.0
	weapon.config.projectile_profile.gravity = 0.0
	weapon.config.projectile_profile.damping = 0.0
	weapon.config.spread_base = 0.0
	weapon.config.spread_per_shot = 0.0
	weapon.config.spread_limit = 0.0
	# The equip at scene start is a draw: wait for the weapon to be up, or the
	# trigger lock would swallow the shot this check exists for.
	for index in 18:
		await physics_frame
	var drawing := 0
	while weapon.is_drawing() and drawing < 120:
		await physics_frame
		drawing += 1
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
	var sphere := lab.get_node("Targets/Plate5") as MeshInstance3D
	var reactive := sphere.get_child(0) as LabReactiveTarget
	_expect(not sphere.visible and reactive.collision_layer == 0, "Simulated projectile also deactivates the reactive sphere")
	weapon.reset_statistics()
	await physics_frame
	await physics_frame
	_expect(sphere.visible and reactive.collision_layer == GunplayHitbox.HIT_LAYER, "Statistics reset restores reactive targets immediately")
	print("Projectile Lab: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)
