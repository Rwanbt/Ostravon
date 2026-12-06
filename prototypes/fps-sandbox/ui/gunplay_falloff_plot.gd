class_name GunplayFalloffPlot
extends Control

var config: GunplayConfig


func _draw() -> void:
	var area := Rect2(Vector2(30, 21), Vector2(214, 64))
	draw_rect(Rect2(Vector2.ZERO, Vector2(266, 112)), Color(0.03, 0.06, 0.09, 0.83))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(9, 15), "Dégâts au torse selon la distance", HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	draw_line(area.position, Vector2(area.position.x, area.end.y), Color(0.54, 0.63, 0.70))
	draw_line(Vector2(area.position.x, area.end.y), area.end, Color(0.54, 0.63, 0.70))
	var peak := config.damage_at(0.0, &"torso")
	var maximum := maxf(peak, 1.0)
	var points := PackedVector2Array()
	for index in range(41):
		var phase := float(index) / 40.0
		var amount := config.damage_at(phase * config.weapon_range, &"torso")
		points.append(Vector2(area.position.x + area.size.x * phase, area.end.y - area.size.y * amount / maximum))
	draw_polyline(points, Color(0.31, 0.91, 0.75), 2.0, true)
	draw_string(font, Vector2(4, 27), "%.0f" % peak, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	draw_string(font, Vector2(area.position.x, 101), "0 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	draw_string(font, Vector2(207, 101), "%.0f m" % config.weapon_range, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)

