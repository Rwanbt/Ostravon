class_name GunplaySpreadReticle
extends Control

const REFERENCE_HEIGHT: float = 720.0
const OPEN_RATE: float = 25.0
const CLOSE_RATE: float = 15.0

var weapon: GunplayWeapon
var rendered_angle: float = 0.0
var pixel_radius: float = 0.0
var visibility_alpha: float = 0.0
var _perspective: FpsPresentation


func _ready() -> void:
	_perspective = weapon.player.get_node("Presentation") as FpsPresentation
	rendered_angle = weapon.handling.spread(weapon.config)


func _process(delta: float) -> void:
	if not is_instance_valid(weapon):
		hide()
		return
	var angle := weapon.handling.spread(weapon.config)
	rendered_angle = smooth_angle(rendered_angle, angle, delta)
	var camera := get_viewport().get_camera_3d()
	var first := _perspective.get_camera_view() != FpsPresentation.CameraView.THIRD_PERSON
	var aim := weapon.handling.aim_fraction if first else 0.0
	visibility_alpha = (1.0 - smoothstep(0.45, 0.88, aim)) * (0.90 if weapon.can_act() else 0.32)
	visible = camera != null and weapon.equipped and weapon.config.dynamic_reticle >= 0.5 \
		and visibility_alpha > 0.01
	if visible:
		pixel_radius = project_radius(camera, rendered_angle, get_viewport_rect().get_center())
		queue_redraw()


static func smooth_angle(previous: float, desired: float, delta: float) -> float:
	var rate := OPEN_RATE if desired > previous else CLOSE_RATE
	return lerpf(previous, desired, 1.0 - exp(-rate * delta))


static func project_radius(camera: Camera3D, degrees: float, center: Vector2) -> float:
	var ray_point := camera.project_position(center, 1.0)
	var offset := camera.global_basis.x.normalized() * tan(deg_to_rad(degrees))
	return center.distance_to(camera.unproject_position(ray_point + offset))


func _draw() -> void:
	var size_px := get_viewport_rect().size
	var center := get_viewport_rect().get_center()
	var scale_px := clampf(size_px.y / REFERENCE_HEIGHT, 0.7, 2.5)
	var gap := minf(pixel_radius + 2.0 * scale_px, minf(center.x, center.y) * 0.65)
	var line_length := (6.0 + minf(pixel_radius * 0.25, 4.0)) * scale_px
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var inner := center + direction * gap
		var outer := inner + direction * line_length
		draw_line(inner, outer, Color(0.03, 0.04, 0.055, visibility_alpha), 3.6 * scale_px, true)
		draw_line(inner, outer, Color(0.97, 0.99, 1.0, visibility_alpha), 1.6 * scale_px, true)

