extends Control
## World convention: north = -Z, east = +X. Heading follows the active camera.

const CARDINALS := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
const TICK_STEP := 5
const HALF_RANGE := 60.0
const TEXT := Color("#f2f1ec")
const MUTED := Color("#a0a9ad")
const ACCENT := Color("#b6af93")
const SHADOW := Color("#111417")

var heading := 0.0
var available := false


static func heading_from_forward(forward: Vector3, fallback: float = 0.0) -> float:
	var horizontal := Vector2(forward.x, -forward.z)
	if horizontal.length_squared() < 0.000001:
		return fposmod(fallback, 360.0)
	return fposmod(rad_to_deg(atan2(horizontal.x, horizontal.y)), 360.0)


func present_heading(camera: Camera3D, body: Node3D) -> void:
	var valid := is_instance_valid(camera) or is_instance_valid(body)
	var next := heading
	if is_instance_valid(body):
		next = heading_from_forward(-body.global_basis.z, next)
	if is_instance_valid(camera):
		next = heading_from_forward(-camera.global_basis.z, next)
	if valid != available or absf(angle_difference(deg_to_rad(heading), deg_to_rad(next))) > 0.001:
		available = valid
		heading = next
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(queue_redraw)


func _draw() -> void:
	var font := get_theme_font(&"font", &"DataLabel")
	var center := size.x * 0.5
	if not available:
		_draw_centered(font, "—", center, 26.0, 14, TEXT)
		return
	var pixels_per_degree := size.x / (HALF_RANGE * 2.0)
	var first_tick := floori((heading - HALF_RANGE) / TICK_STEP) * TICK_STEP
	for tick in range(first_tick, first_tick + 130, TICK_STEP):
		var x := center + (float(tick) - heading) * pixels_per_degree
		if x < 14.0 or x > size.x - 14.0:
			continue
		var degrees := posmod(tick, 360)
		var major := degrees % 15 == 0
		draw_line(Vector2(x, 25), Vector2(x, 35 if major else 30), MUTED, 1.0, true)
		if degrees % 45 == 0:
			_draw_centered(font, CARDINALS[degrees / 45], x, 19.0, 14, TEXT)
		elif major:
			_draw_centered(font, str(degrees), x, 18.0, 11, MUTED)
	draw_colored_polygon(PackedVector2Array([Vector2(center - 4, 38), Vector2(center + 4, 38),
		Vector2(center, 43)]), ACCENT)
	_draw_centered(font, "%03d°" % posmod(roundi(heading), 360), center, 58.0, 14, TEXT)


func _draw_centered(font: Font, caption: String, x: float, y: float, font_size: int, color: Color) -> void:
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var point := Vector2(x - width * 0.5, y)
	draw_string_outline(font, point, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, SHADOW)
	draw_string(font, point, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
