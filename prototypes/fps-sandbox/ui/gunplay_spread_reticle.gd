class_name GunplaySpreadReticle
extends Control

const Renderer = preload("res://ui/crosshair_renderer.gd")
const MELEE_PRESENTATION_SECONDS: float = 0.25
const MELEE_REACH_INTERVAL: float = 0.1

var _melee_reach_remaining := 0.0
var _melee_in_range := false
const OPEN_RATE: float = 25.0
const CLOSE_RATE: float = 15.0

var weapon: GunplayWeapon
var rendered_angle: float = 0.0
var pixel_radius: float = 0.0
var visibility_alpha: float = 0.0
var reflex_alpha: float = 0.0
var scope_alpha: float = 0.0
var hit_alpha: float = 0.0
var aim_screen := Vector2.ZERO
var _hit_screen := Vector2.ZERO
var _preview: Vector3
var _has_preview := false
var _profile: Dictionary
var _preferences: PlayerPreferences
var _melee_remaining := 0.0
var _seen_hits := 0
var _hit_outcome := ""
var _hit_duration := 0.0
var _hit_remaining := 0.0


func _ready() -> void:
	rendered_angle = weapon.handling.spread(weapon.config)
	_preferences = get_node_or_null("/root/Preferences") as PlayerPreferences
	if _preferences != null:
		_profile = _preferences.crosshair_profile()
		_preferences.changed.connect(_on_preferences_changed)
	else:
		_profile = CrosshairPreferences.preset("precision")
	_seen_hits = weapon.hits
	weapon.fired.connect(_on_weapon_fired)
	weapon.statistics_reset.connect(_on_statistics_reset)


func _on_preferences_changed(section: StringName, key: StringName) -> void:
	if section == PlayerPreferences.CROSSHAIR_SECTION and key == &"active":
		_profile = _preferences.crosshair_profile()
		queue_redraw()


func _on_weapon_fired(result: Dictionary) -> void:
	if result.get("melee", false):
		_melee_remaining = MELEE_PRESENTATION_SECONDS


func _physics_process(delta: float) -> void:
	_has_preview = is_instance_valid(weapon) and weapon.equipped
	if _has_preview:
		_preview = weapon.preview_impact()
	var melee: Dictionary = _profile.get("melee", {})
	if not is_instance_valid(weapon) or weapon.equipped \
			or not melee.get("custom", false) or not melee.get("range_color_enabled", false):
		_melee_reach_remaining = 0.0
		_melee_in_range = false
		return
	_melee_reach_remaining -= delta
	if _melee_reach_remaining <= 0.0:
		_melee_reach_remaining = MELEE_REACH_INTERVAL
		_melee_in_range = weapon.preview_melee_reach()


func _process(delta: float) -> void:
	_melee_remaining = maxf(0.0, _melee_remaining - delta)
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(weapon) or camera == null:
		hide()
		return
	rendered_angle = smooth_angle(rendered_angle, weapon.handling.spread(weapon.config), delta)
	_update_reticle_visibility()
	_update_hitmarker(delta)
	var center := get_viewport_rect().get_center()
	aim_screen = _screen_point(camera, _preview, center) if weapon.equipped and _has_preview else center
	_hit_screen = _screen_point(camera, weapon.last_impact.get("position", _preview), aim_screen) if hit_alpha > 0.0 else aim_screen
	visible = maxf(scope_alpha, maxf(visibility_alpha, maxf(reflex_alpha, hit_alpha))) > 0.01
	if visible:
		pixel_radius = project_radius(camera, rendered_angle, aim_screen) if weapon.equipped else 0.0
		queue_redraw()


func _update_reticle_visibility() -> void:
	scope_alpha = 0.0
	reflex_alpha = 0.0
	if not weapon.equipped:
		visibility_alpha = 0.90
		return
	var aim := weapon.handling.aim_fraction if not weapon.third_person_aim else 0.0
	var fade := smoothstep(0.45, 0.88, aim)
	visibility_alpha = (1.0 - fade) * (0.90 if weapon.can_act() else 0.32)
	if weapon.config.scope_zoom > 1.0:
		scope_alpha = smoothstep(0.44, 0.83, aim)
		visibility_alpha *= 1.0 - scope_alpha
	elif weapon.current_slot == GunplayWeapon.Slot.SMG:
		reflex_alpha = smoothstep(0.65, 0.90, aim)


func _on_statistics_reset() -> void:
	_seen_hits = 0
	_hit_remaining = 0.0


func _update_hitmarker(delta: float) -> void:
	_hit_remaining = maxf(0.0, _hit_remaining - delta)
	if weapon.hits > _seen_hits:
		_hit_outcome = hitmarker_outcome(weapon.last_impact)
		_hit_duration = _profile["hitmarkers"][_hit_outcome]["duration"]
		_hit_remaining = _hit_duration
	_seen_hits = weapon.hits
	hit_alpha = Renderer.hitmarker_alpha(_hit_remaining, _hit_duration) if _hit_duration > 0.0 else 0.0


static func hitmarker_outcome(impact: Dictionary) -> String:
	if impact.get("killed", false):
		return "elimination"
	if impact.get("critical", false) == true:
		return "critical"
	return "head" if impact.get("zone") == &"head" else "hit"


func _screen_point(camera: Camera3D, at: Vector3, fallback: Vector2) -> Vector2:
	if camera.is_position_behind(at):
		return fallback
	var screen := camera.unproject_position(at)
	return screen if get_viewport_rect().has_point(screen) else fallback


static func smooth_angle(previous: float, desired: float, delta: float) -> float:
	var rate := OPEN_RATE if desired > previous else CLOSE_RATE
	return lerpf(previous, desired, 1.0 - exp(-rate * delta))


static func project_radius(camera: Camera3D, degrees: float, center: Vector2) -> float:
	var ray_point := camera.project_position(center, 1.0)
	var offset := camera.global_basis.x.normalized() * tan(deg_to_rad(degrees))
	return center.distance_to(camera.unproject_position(ray_point + offset))


func _draw() -> void:
	if _profile.is_empty():
		return
	var viewport_size := get_viewport_rect().size
	Renderer.draw_scope(self, viewport_size, scope_alpha, _profile)
	Renderer.draw_reticle(self, viewport_size, aim_screen, pixel_radius, visibility_alpha,
		_profile, not weapon.equipped or _melee_remaining > 0.0, viewport_size * 0.5,
		not weapon.equipped and _melee_in_range)
	Renderer.draw_reflex(self, viewport_size, reflex_alpha, _profile)
	Renderer.draw_hitmarker(self, viewport_size, _hit_screen, hit_alpha, _hit_outcome, _profile)
