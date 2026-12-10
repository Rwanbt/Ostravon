class_name GunplaySpreadReticle
extends Control

## Fixed-centre player crosshair.
##
## The reticle marks the middle of the viewport instead of following the
## projected impact. A world-space anchor inherits every camera-only offset
## (head bob, stair and landing smoothing, slide/roll framing, render
## interpolation) and can swing across silhouettes when the aim ray grazes
## geometry. That is unusable for competitive aim, and under a fast flick it
## can trail the camera through no fault of the aim. The firing axis lives in
## the weapon; the crosshair is a screen-fixed reference, so presentation can
## no longer move it. The hit marker is screen-fixed for the same reason.
##
## Cover feedback is a separate marker. It only reports a real near-cover
## obstruction (the weapon's eye -> muzzle segment), so geometry that merely
## sits under the aim ray cannot move or flash the crosshair. A short release
## hold and a fade keep the marker from flickering on silhouette edges.

const REFERENCE_HEIGHT: float = 720.0
const OPEN_RATE: float = 25.0
const CLOSE_RATE: float = 15.0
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
var _blocked_hold: float = 0.0


func _ready() -> void:
	rendered_angle = weapon.handling.spread(weapon.config)


func _physics_process(delta: float) -> void:
	# The obstruction query is the weapon's own eye -> muzzle rule, so this
	# marker and the actual shot can never disagree about what cover is.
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


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(weapon) or camera == null or not weapon.equipped:
		blocked = false
		blocked_alpha = 0.0
		hide()
		return
	rendered_angle = smooth_angle(rendered_angle, weapon.handling.spread(weapon.config), delta)
	var aim := weapon.handling.aim_fraction if not weapon.third_person_aim else 0.0
	var fade := smoothstep(0.45, 0.88, aim)
	visibility_alpha = (1.0 - fade) * (0.90 if weapon.can_act() else 0.32)
	scope_alpha = smoothstep(0.44, 0.83, aim) if weapon.config.scope_zoom > 1.0 else 0.0
	reflex_alpha = smoothstep(0.65, 0.90, aim) if weapon.current_slot == GunplayWeapon.Slot.SMG and weapon.config.scope_zoom <= 1.0 else 0.0
	visibility_alpha *= 1.0 - scope_alpha
	var strength := clampf(weapon.hit_flash / 0.16, 0.0, 1.0)
	var confirmed := float(weapon.last_impact.get("damage", 0.0)) > 0.0
	hit_alpha = smoothstep(0.0, 0.64, strength) if confirmed else 0.0
	var centre := get_viewport_rect().get_center()
	# Screen-fixed by contract: every per-frame offset between the camera that
	# draws and the body that fires is presentation, never aim.
	aim_screen = centre
	# The warning survives the ADS fade: the sights being hidden must not hide
	# the fact that the shot is stopped by cover.
	var show_block := blocked and _indicator_enabled()
	blocked_alpha = lerpf(blocked_alpha, 1.0 if show_block else 0.0,
		1.0 - exp(-BLOCK_FADE_RATE * delta))
	if blocked_alpha < 0.005:
		blocked_alpha = 0.0
	visible = maxf(blocked_alpha,
		maxf(scope_alpha, maxf(visibility_alpha, maxf(reflex_alpha, hit_alpha)))) > 0.01
	if visible or blocked_alpha > 0.01:
		pixel_radius = project_radius(camera, rendered_angle, aim_screen)
		queue_redraw()


## The indicator is a player preference: the HUD can be turned off without
## losing the fixed crosshair, and the value survives restarts.
func _indicator_enabled() -> bool:
	var preferences := get_node_or_null("/root/Preferences") as PlayerPreferences
	return preferences == null or bool(preferences.get_value(&"view", &"cover_indicator"))


static func smooth_angle(previous: float, desired: float, delta: float) -> float:
	var rate := OPEN_RATE if desired > previous else CLOSE_RATE
	return lerpf(previous, desired, 1.0 - exp(-rate * delta))


static func project_radius(camera: Camera3D, degrees: float, center: Vector2) -> float:
	var ray_point := camera.project_position(center, 1.0)
	var offset := camera.global_basis.x.normalized() * tan(deg_to_rad(degrees))
	return center.distance_to(camera.unproject_position(ray_point + offset))


func _draw() -> void:
	var size_px := get_viewport_rect().size
	var scale_px := clampf(size_px.y / REFERENCE_HEIGHT, 0.7, 2.5)
	if scope_alpha > 0.01:
		_draw_scope(size_px, scale_px)
	if visibility_alpha > 0.01:
		if weapon.config.dynamic_reticle >= 0.5:
			_draw_spread(scale_px, size_px)
		else:
			draw_circle(aim_screen, 2.0 * scale_px, Color(0.03, 0.04, 0.055, visibility_alpha), true, -1.0, true)
			draw_circle(aim_screen, scale_px, Color(0.97, 0.99, 1.0, visibility_alpha), true, -1.0, true)
	if reflex_alpha > 0.01:
		draw_circle(aim_screen, 3.3 * scale_px, Color(0.45, 0.018, 0.012, reflex_alpha * 0.8), true, -1.0, true)
		draw_circle(aim_screen, 1.7 * scale_px, Color(1.0, 0.09, 0.045, reflex_alpha), true, -1.0, true)
	if blocked_alpha > 0.01:
		_draw_blocked(scale_px)
	if hit_alpha > 0.01:
		_draw_hit(scale_px)


func _draw_scope(size_px: Vector2, scale_px: float) -> void:
	var center := size_px * 0.5
	var radius := minf(size_px.x, size_px.y) * 0.435
	var mask := Color(0.012, 0.015, 0.018, scope_alpha)
	var outer := size_px.length()
	const SEGMENTS := 64
	for index in SEGMENTS:
		var first := Vector2.from_angle(TAU * float(index) / SEGMENTS)
		var second := Vector2.from_angle(TAU * float(index + 1) / SEGMENTS)
		draw_colored_polygon(PackedVector2Array([
			center + first * radius, center + first * outer,
			center + second * outer, center + second * radius]), mask)
	draw_arc(center, radius, 0.0, TAU, SEGMENTS, Color(0.24, 0.29, 0.30, scope_alpha), 1.4 * scale_px, true)
	var sight := aim_screen
	var ink := Color(0.07, 0.08, 0.08, scope_alpha)
	var edge := Color(0.9, 0.91, 0.86, scope_alpha * 0.68)
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var inner := sight + direction * 3.0 * scale_px
		var finish := sight + direction * radius * 0.45
		draw_line(inner, finish, edge, 2.4 * scale_px, true)
		draw_line(inner, finish, ink, 1.2 * scale_px, true)
		for index in range(1, 5):
			var mark := sight + direction * radius * 0.095 * index
			var across := direction.orthogonal() * (3.0 if index % 2 == 0 else 1.8) * scale_px
			draw_line(mark - across, mark + across, ink, 1.3 * scale_px, true)
	draw_circle(sight, 1.35 * scale_px, Color(0.94, 0.17, 0.08, scope_alpha), true, -1.0, true)


func _draw_blocked(scale_px: float) -> void:
	var badge := aim_screen + Vector2(0.0, BLOCK_BADGE_OFFSET * scale_px)
	var half := BLOCK_BADGE_HALF * scale_px
	var ink := Color(BLOCK_MARKER_COLOR, blocked_alpha)
	draw_rect(Rect2(badge - Vector2(half, half), Vector2(half, half) * 2.0),
		ink, false, 1.5 * scale_px, true)
	draw_line(badge + Vector2(-half, half), badge + Vector2(half, -half),
		ink, 1.5 * scale_px, true)


func _draw_spread(scale_px: float, size_px: Vector2) -> void:
	var gap := minf(pixel_radius + 2.0 * scale_px, minf(size_px.x, size_px.y) * 0.325)
	var line_length := (6.0 + minf(pixel_radius * 0.25, 4.0)) * scale_px
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var inner := aim_screen + direction * gap
		var outer := inner + direction * line_length
		draw_line(inner, outer, Color(0.03, 0.04, 0.055, visibility_alpha), 3.6 * scale_px, true)
		draw_line(inner, outer, Color(0.97, 0.99, 1.0, visibility_alpha), 1.6 * scale_px, true)


func _draw_hit(scale_px: float) -> void:
	var tint := Color(1.0, 0.58, 0.26, hit_alpha) if weapon.last_impact.get("zone") == &"head" else Color(1, 1, 1, hit_alpha)
	for diagonal: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var inner := aim_screen + diagonal * 4.0 * scale_px
		var outer := aim_screen + diagonal * 9.0 * scale_px
		draw_line(inner, outer, Color(0.03, 0.04, 0.055, hit_alpha), 4.0 * scale_px, true)
		draw_line(inner, outer, tint, 2.0 * scale_px, true)
