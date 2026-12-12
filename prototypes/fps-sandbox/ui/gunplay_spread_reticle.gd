class_name GunplaySpreadReticle
extends Control

## Fixed-centre player crosshair, drawn by the shared reticle renderer.
##
## The reticle marks the middle of the viewport instead of following the
## projected impact. A world-space anchor inherits every camera-only offset
## (head bob, stair and landing smoothing, slide/roll framing, render
## interpolation) and can swing across silhouettes when the aim ray grazes
## geometry. That is unusable for competitive aim, and under a fast flick it
## can trail the camera through no fault of the aim. The firing axis lives in
## the weapon; the crosshair is a screen-fixed reference, so presentation can no
## longer move it. The hit marker is screen-fixed for the same reason.
##
## A profile may opt into following the aim point instead (`dynamic`), which
## restores exactly that instability: it is a deliberate, documented choice.
##
## Cover feedback is a separate marker. It only reports a real near-cover
## obstruction (the weapon's eye -> muzzle segment), so geometry that merely
## sits under the aim ray cannot move or flash the crosshair. A short release
## hold and a fade keep the marker from flickering on silhouette edges.

const Renderer = preload("res://ui/crosshair_renderer.gd")
const OPEN_RATE: float = 25.0
const CLOSE_RATE: float = 15.0
const MELEE_PRESENTATION_SECONDS: float = 0.25
## The melee reach query runs a handful of rays; a tenth of a second is enough
## for a colour hint and keeps the per-frame cost flat.
const MELEE_REACH_INTERVAL: float = 0.1
## Hold the warning after the obstruction clears: an edge crossing must not
## flicker the marker on and off frame by frame.
const BLOCK_RELEASE_SECONDS: float = 0.12
const BLOCK_FADE_RATE: float = 22.0
# Compact "no shot" badge under the crosshair. It is anchored to the screen, not
# to the spread, so obstacle flicker can never move it.
const BLOCK_BADGE_OFFSET: float = 28.0
const BLOCK_BADGE_HALF: float = 4.6
const BLOCK_MARKER_COLOR := Color(1.0, 0.72, 0.30)

var weapon: GunplayWeapon
var rendered_angle: float = 0.0
var pixel_radius: float = 0.0
var visibility_alpha: float = 0.0
var reflex_alpha: float = 0.0
var scope_alpha: float = 0.0
var hit_alpha: float = 0.0
var aim_screen := Vector2.ZERO
## True while the next shot would be stopped by near cover. Exposed for tests.
var blocked: bool = false
var blocked_alpha: float = 0.0

var _hit_screen := Vector2.ZERO
var _preview: Vector3
var _has_preview := false
var _profile: Dictionary
var _preferences: PlayerPreferences
var _melee_remaining := 0.0
var _melee_reach_remaining := 0.0
var _melee_in_range := false
var _seen_hits := 0
var _hit_outcome := ""
var _hit_duration := 0.0
var _hit_remaining := 0.0
var _blocked_hold: float = 0.0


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
	_update_blocked(delta)
	_update_melee_reach(delta)


## The obstruction query is the weapon's own eye -> muzzle rule, so this
## marker and the actual shot can never disagree about what cover is.
func _update_blocked(delta: float) -> void:
	var ready := is_instance_valid(weapon) and weapon.equipped and weapon.can_act()
	if not ready:
		blocked = false
		_blocked_hold = 0.0
		return
	if weapon.shot_obstructed():
		_blocked_hold = BLOCK_RELEASE_SECONDS
	else:
		_blocked_hold = maxf(0.0, _blocked_hold - delta)
	blocked = _blocked_hold > 0.0


## Only a holstered player can strike: the ranged weapon must never learn
## anything from this hint.
func _update_melee_reach(delta: float) -> void:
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
		blocked = false
		blocked_alpha = 0.0
		hide()
		return
	rendered_angle = smooth_angle(rendered_angle, weapon.handling.spread(weapon.config), delta)
	_update_reticle_visibility()
	_update_hitmarker(delta)
	var centre := get_viewport_rect().get_center()
	# Screen-fixed by contract unless the profile explicitly asks to follow aim.
	var follows_aim: bool = _profile["ranged"]["dynamic"] and weapon.equipped
	aim_screen = _screen_point(camera, _preview, centre) if follows_aim and _has_preview else centre
	_hit_screen = _screen_point(camera, weapon.last_impact.get("position", _preview), aim_screen) \
		if follows_aim and hit_alpha > 0.0 else aim_screen
	# The warning survives the ADS fade: the sights being hidden must not hide
	# the fact that the shot is stopped by cover.
	var show_block := blocked and _indicator_enabled()
	blocked_alpha = lerpf(blocked_alpha, 1.0 if show_block else 0.0, 1.0 - exp(-BLOCK_FADE_RATE * delta))
	if blocked_alpha < 0.005:
		blocked_alpha = 0.0
	visible = maxf(blocked_alpha,
		maxf(scope_alpha, maxf(visibility_alpha, maxf(reflex_alpha, hit_alpha)))) > 0.01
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


## The indicator is a player preference: the HUD can be turned off without
## losing the fixed crosshair, and the value survives restarts.
func _indicator_enabled() -> bool:
	return _preferences == null or bool(_preferences.get_value(&"view", &"cover_indicator"))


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
	if not is_instance_valid(weapon):
		return
	if _profile.is_empty():
		return
	var viewport_size := get_viewport_rect().size
	Renderer.draw_scope(self, viewport_size, scope_alpha, _profile)
	Renderer.draw_reticle(self, viewport_size, aim_screen, pixel_radius, visibility_alpha,
		_profile, not weapon.equipped or _melee_remaining > 0.0, viewport_size * 0.5,
		not weapon.equipped and _melee_in_range)
	Renderer.draw_reflex(self, viewport_size, reflex_alpha, _profile)
	if blocked_alpha > 0.01:
		_draw_blocked(viewport_size.y / 720.0)
	Renderer.draw_hitmarker(self, viewport_size, _hit_screen, hit_alpha, _hit_outcome, _profile)


func _draw_blocked(scale_px: float) -> void:
	var badge := aim_screen + Vector2(0.0, BLOCK_BADGE_OFFSET * scale_px)
	var half := BLOCK_BADGE_HALF * scale_px
	var ink := Color(BLOCK_MARKER_COLOR, blocked_alpha)
	draw_rect(Rect2(badge - Vector2(half, half), Vector2(half, half) * 2.0),
		ink, false, 1.5 * scale_px, true)
	draw_line(badge + Vector2(-half, half), badge + Vector2(half, -half),
		ink, 1.5 * scale_px, true)
