class_name GunplaySpreadReticle
extends Control

const REFERENCE_HEIGHT: float = 720.0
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
var _aim_direction := Vector3.FORWARD
var _aim_point := Vector3.ZERO
var _has_aim := false


func _ready() -> void:
	rendered_angle = weapon.handling.spread(weapon.config)


func _physics_process(_delta: float) -> void:
	_has_aim = is_instance_valid(weapon) and weapon.equipped
	if not _has_aim:
		return
	_aim_direction = weapon.aim_ray_direction()
	if weapon.third_person_aim:
		_aim_point = weapon.preview_impact()


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(weapon) or camera == null or not weapon.equipped:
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
	var center := get_viewport_rect().get_center()
	# The first-person eye is the shot origin, so the crosshair is the shot
	# DIRECTION seen by the camera: projecting the impact point instead would let
	# every camera-only offset (head bob, stair and landing smoothing, slide and
	# roll framing, render interpolation) drag the crosshair across the screen,
	# and near geometry that drag grows with 1 / distance. The shoulder camera
	# sits behind the weapon, so there the crosshair must stay on the real impact
	# point: its geometry has no camera-only offset to cancel.
	if not _has_aim:
		aim_screen = center
	elif weapon.third_person_aim:
		aim_screen = _screen_point(camera, _aim_point, center)
	else:
		aim_screen = direction_screen(camera, _aim_direction, center,
			get_viewport_rect().size.y)
	# The hit marker is a real world point, so it keeps the camera projection.
	_hit_screen = _screen_point(camera, weapon.last_impact.get("position", Vector3.ZERO),
		aim_screen) if hit_alpha > 0.0 else aim_screen
	visible = maxf(scope_alpha, maxf(visibility_alpha, maxf(reflex_alpha, hit_alpha))) > 0.01
	if visible:
		pixel_radius = project_radius(camera, rendered_angle, aim_screen)
		queue_redraw()


## @return where a world direction appears on screen from the camera's
## orientation alone, independent of its position and of the hit distance. The
## focal length follows the camera's current field of view, so ADS and scope
## zoom keep the crosshair on the same direction.
static func direction_screen(camera: Camera3D, direction: Vector3, center: Vector2,
		viewport_height: float) -> Vector2:
	var local := camera.global_basis.orthonormalized().inverse() * direction
	if local.z >= -0.0001:
		return center
	var focal := (viewport_height * 0.5) / tan(deg_to_rad(camera.fov) * 0.5)
	return center + Vector2(local.x / -local.z, -local.y / -local.z) * focal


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
	var sight := aim_screen if center.distance_to(aim_screen) <= radius * 0.46 else center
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
		var inner := _hit_screen + diagonal * 4.0 * scale_px
		var outer := _hit_screen + diagonal * 9.0 * scale_px
		draw_line(inner, outer, Color(0.03, 0.04, 0.055, hit_alpha), 4.0 * scale_px, true)
		draw_line(inner, outer, tint, 2.0 * scale_px, true)
