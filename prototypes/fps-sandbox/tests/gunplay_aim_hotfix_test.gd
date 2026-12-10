extends SceneTree

class Target extends Node3D:
	var health := 100.0

	func receive_hit(damage: float) -> Dictionary:
		health -= damage
		return {"damage": damage, "health": health, "killed": health <= 0.0, "target": get_instance_id()}

var _player: FpsController
var _weapon: GunplayWeapon
var _presentation: FpsPresentation
var _reticle: GunplaySpreadReticle
var _shots: Array[Dictionary] = []
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(12.0).timeout.connect(func(): quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, "user://__gunplay_hotfix_test.json")
	if change_scene_to_file("res://labs/arena_lab/arena_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_reticle = current_scene.get_node("FpsDebugHud/SpreadReticle") as GunplaySpreadReticle
	_weapon.fired.connect(func(result: Dictionary): _shots.append(result))
	var p90 := _weapon.ammo_for(GunplayWeapon.Slot.SMG)
	_expect(p90.loaded == 30 and p90.reserve == 90, "P90 starts with 30 / 90 in solo")
	for slot: GunplayWeapon.Slot in [GunplayWeapon.Slot.PISTOL, GunplayWeapon.Slot.SMG]:
		await _check_view(slot, FpsPresentation.CameraView.FIRST_PERSON)
		await _check_view(slot, FpsPresentation.CameraView.THIRD_PERSON)
	await _check_cover()
	_check_empty_stock()
	await _check_holstered_reticle()
	print("Gunplay aim: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _position(slot: GunplayWeapon.Slot, view: FpsPresentation.CameraView, aiming: bool) -> void:
	_player.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-6, 0.05, 12.7)))
	_weapon.select_weapon(slot)
	_weapon.config.spread_base = 0.0
	_weapon.config.spread_per_shot = 0.0
	_weapon.config.aim_recoil_scale = 0.0
	_weapon.config.recoil_camera = 0.0
	_weapon.aim_requested = aiming
	_weapon.cooldown = 0.0
	_weapon.hit_flash = 0.0
	_presentation.set_camera_view(view)
	await _frames(32)


func _check_view(slot: GunplayWeapon.Slot, view: FpsPresentation.CameraView) -> void:
	var third := view == FpsPresentation.CameraView.THIRD_PERSON
	await _position(slot, view, slot == GunplayWeapon.Slot.SMG and not third)
	var camera := root.get_camera_3d()
	var target := _target(camera.project_position(root.get_visible_rect().get_center(), 7.0))
	await _frames(4)
	var label := "%s %s" % [_weapon.config.display_name, "shoulder" if third else "FPS"]
	var before := target.health
	var on_target := weapon_preview_near(target)
	_expect(on_target and target.health == before, "%s previews the visible target without damage" % label)
	if third:
		_expect(_reticle.visibility_alpha > 0.7, "%s has dynamic crosshair in shoulder view" % label)
	elif slot == GunplayWeapon.Slot.SMG:
		_expect(_reticle.reflex_alpha > 0.9 and _reticle.scope_alpha == 0.0
			and _reticle.aim_screen.distance_to(camera.unproject_position(_weapon.preview_impact())) < 1.0,
			"P90 ADS selects only reflex and preserves the projected bullet aim point")
	var count := _shots.size()
	_tap()
	await _frames(3)
	var impact: Dictionary = _shots.back() if _shots.size() > count else {}
	_expect(float(impact.get("damage", 0.0)) > 0.0 and target.health < before
		and _reticle.hit_alpha > 0.0, "%s deals confirmed damage and displays a hitmarker" % label)
	target.queue_free()
	await _frames(3)


func _check_cover() -> void:
	await _position(GunplayWeapon.Slot.PISTOL, FpsPresentation.CameraView.THIRD_PERSON, false)
	var camera := root.get_camera_3d()
	var target := _target(camera.project_position(root.get_visible_rect().get_center(), 7.0))
	var wall := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.13, 2.4, 0.65)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wall.add_child(collision)
	current_scene.add_child(wall)
	wall.position = Vector3(-5.65, 1.35, 12.7)
	await _frames(4)
	var count := _shots.size()
	_tap()
	await _frames(3)
	var impact: Dictionary = _shots.back() if _shots.size() > count else {}
	_expect(target.health == 100.0 and impact.get("blocked", false) and _reticle.hit_alpha == 0.0,
		"Shoulder camera cannot deal damage through near cover or display a false marker")
	target.queue_free()
	wall.queue_free()


func weapon_preview_near(target: Target) -> bool:
	return _weapon.preview_impact().distance_to(target.global_position) < 0.38


func _target(at: Vector3) -> Target:
	var actor := Target.new()
	var area := GunplayHitbox.new()
	area.zone = &"torso"
	area.receiver = actor
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.54, 0.54, 0.54)
	collision.shape = shape
	area.add_child(collision)
	actor.add_child(area)
	current_scene.add_child(actor)
	actor.position = at
	return actor


func _check_empty_stock() -> void:
	_weapon.select_weapon(GunplayWeapon.Slot.SMG)
	var p90 := _weapon.ammo
	var remaining := p90.loaded + p90.reserve
	for index in remaining:
		if p90.loaded == 0:
			p90.refill(_weapon.config.capacity())
		p90.consume()
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	_weapon.select_weapon(GunplayWeapon.Slot.SMG)
	_expect(_weapon.ammo.loaded == 0 and _weapon.ammo.reserve == 0
		and _weapon.ammo_status().contains("Épuisé"), "A legitimately depleted P90 preserves 0 / 0 and labels it")


func _check_holstered_reticle() -> void:
	await _position(GunplayWeapon.Slot.SMG, FpsPresentation.CameraView.FIRST_PERSON, true)
	_weapon.config.scope_zoom = 2.0
	await _frames(4)
	_expect(_reticle.scope_alpha > 0.9 and _reticle.reflex_alpha == 0.0,
		"A scoped SMG selects scope without drawing reflex")
	_weapon.set_equipped(false)
	await _frames(4)
	var fallback := current_scene.get_node("FpsDebugHud/Hud/Reticle") as Label
	_expect(_reticle.visible and _reticle.aim_screen == root.get_visible_rect().get_center()
		and _reticle.pixel_radius == 0.0 and _reticle.reflex_alpha == 0.0
		and _reticle.scope_alpha == 0.0 and not fallback.visible,
		"Holster keeps one centered custom reticle with neither optic")


func _tap() -> void:
	_weapon.set_trigger(true)
	_weapon.set_trigger(false)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		push_error("FAIL: " + label)
