class_name GunplayFalloffPlot
extends Control

var config: GunplayConfig


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var area := Rect2(Vector2(28, 22), Vector2(maxf(1.0, size.x - 42.0), maxf(1.0, size.y - 44.0)))
	var panel := get_theme_stylebox("panel", &"DiagnosticsPlot")
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	var font := get_theme_default_font()
	if config == null:
		return
	draw_string(font, Vector2(9, 15), "Dégâts au torse selon la distance", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	draw_line(area.position, Vector2(area.position.x, area.end.y), Color("#a0a9ad"))
	draw_line(Vector2(area.position.x, area.end.y), area.end, Color("#a0a9ad"))
	var peak := config.damage_at(0.0, &"torso")
	var maximum := maxf(peak, 1.0)
	var points := PackedVector2Array()
	for index in range(41):
		var phase := float(index) / 40.0
		var amount := config.damage_at(phase * config.weapon_range, &"torso")
		points.append(Vector2(area.position.x + area.size.x * phase, area.end.y - area.size.y * amount / maximum))
	draw_polyline(points, Color("#b6af93"), 2.0, true)
	draw_string(font, Vector2(4, 27), "%.0f" % peak, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	draw_string(font, Vector2(area.position.x, size.y - 7), "0 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	var range_text := "%.0f m" % config.weapon_range
	var range_width := font.get_string_size(range_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font, Vector2(area.end.x - range_width, size.y - 7), range_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)

