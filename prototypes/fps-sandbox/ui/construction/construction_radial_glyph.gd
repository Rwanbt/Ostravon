class_name ConstructionRadialGlyph
extends RefCounted

## Code-drawn fallback glyphs for pieces whose real thumbnail is not ready yet.
## Kept out of the radial host to bound its size; the radial still exposes
## `_draw_piece_glyph` as required by P0.1.2 tests.

const Palette = preload("res://ui/inventory/inventory_theme.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")


static func draw_piece_glyph(canvas: CanvasItem, center: Vector2, radius: float,
		profile: Dictionary, color: Color) -> void:
	var role := str(profile.get("role", ""))
	var size := Factory.profile_size(profile)
	var line_color := Color(color.r, color.g, color.b, 0.92)
	var fill_color := Color(color.r, color.g, color.b, 0.24)
	match role:
		"foundation":
			var slab := Rect2(center - Vector2(radius * 0.9, radius * 0.18),
				Vector2(radius * 1.8, radius * 0.36))
			canvas.draw_rect(slab, fill_color, true)
			canvas.draw_rect(slab, line_color, false, 2.0)
			canvas.draw_line(center + Vector2(-radius * 0.55, radius * 0.3),
				center + Vector2(-radius * 0.55, radius * 0.72), line_color, 2.0)
			canvas.draw_line(center + Vector2(radius * 0.55, radius * 0.3),
				center + Vector2(radius * 0.55, radius * 0.72), line_color, 2.0)
		"floor", "small_floor":
			var width_scale := 0.62 if role == "small_floor" else 0.95
			var points := PackedVector2Array([
				center + Vector2(-radius * width_scale, -radius * 0.12),
				center + Vector2(radius * width_scale, -radius * 0.34),
				center + Vector2(radius * width_scale, radius * 0.22),
				center + Vector2(-radius * width_scale, radius * 0.44),
			])
			canvas.draw_colored_polygon(points, fill_color)
			canvas.draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]),
				line_color, 2.0)
			for plank in range(1, 4):
				var t := float(plank) / 4.0
				canvas.draw_line(points[0].lerp(points[3], t), points[1].lerp(points[2], t),
					Color(line_color.r, line_color.g, line_color.b, 0.55), 1.0)
		"wall", "half_wall":
			var width_scale := 0.55 if role == "half_wall" else 0.85
			var panel := Rect2(center - Vector2(radius * width_scale, radius * 0.62),
				Vector2(radius * width_scale * 2.0, radius * 1.24))
			canvas.draw_rect(panel, fill_color, true)
			canvas.draw_rect(panel, line_color, false, 2.0)
			for row in range(1, 4):
				var y := panel.position.y + panel.size.y * float(row) / 4.0
				canvas.draw_line(Vector2(panel.position.x + 2.0, y),
					Vector2(panel.end.x - 2.0, y),
					Color(line_color.r, line_color.g, line_color.b, 0.55), 1.0)
		"door_frame":
			var half := radius * 0.72
			var side := radius * 0.30
			var top := radius * 0.30
			var left := Rect2(center + Vector2(-half, -radius * 0.7), Vector2(side, radius * 1.4))
			var right := Rect2(center + Vector2(half - side, -radius * 0.7), Vector2(side, radius * 1.4))
			var lintel := Rect2(center + Vector2(-half, -radius * 0.7), Vector2(half * 2.0, top))
			for piece: Rect2 in [left, right, lintel]:
				canvas.draw_rect(piece, fill_color, true)
				canvas.draw_rect(piece, line_color, false, 2.0)
		"window_wall":
			var half := radius * 0.78
			var full := Rect2(center + Vector2(-half, -radius * 0.72), Vector2(half * 2.0, radius * 1.44))
			var clear := Rect2(center + Vector2(-radius * 0.36, -radius * 0.26),
				Vector2(radius * 0.72, radius * 0.58))
			canvas.draw_rect(Rect2(full.position, Vector2(full.size.x, clear.position.y - full.position.y)),
				fill_color, true)
			canvas.draw_rect(Rect2(Vector2(full.position.x, clear.end.y),
				Vector2(full.size.x, full.end.y - clear.end.y)), fill_color, true)
			canvas.draw_rect(Rect2(full.position, Vector2(clear.position.x - full.position.x, full.size.y)),
				fill_color, true)
			canvas.draw_rect(Rect2(Vector2(clear.end.x, full.position.y),
				Vector2(full.end.x - clear.end.x, full.size.y)), fill_color, true)
			canvas.draw_rect(full, line_color, false, 2.0)
			canvas.draw_rect(clear, Palette.WARN, false, 2.0)
		"post":
			var post_rect := Rect2(center - Vector2(radius * 0.24, radius * 0.72),
				Vector2(radius * 0.48, radius * 1.44))
			canvas.draw_rect(post_rect, fill_color, true)
			canvas.draw_rect(post_rect, line_color, false, 2.0)
			canvas.draw_line(center + Vector2(0.0, -radius * 0.55),
				center + Vector2(0.0, radius * 0.55),
				Color(line_color.r, line_color.g, line_color.b, 0.5), 1.0)
		"beam":
			var length_scale := clampf(size.x / 2.0, 0.55, 1.0)
			var beam_rect := Rect2(center - Vector2(radius * 0.9 * length_scale, radius * 0.22),
				Vector2(radius * 1.8 * length_scale, radius * 0.44))
			canvas.draw_rect(beam_rect, fill_color, true)
			canvas.draw_rect(beam_rect, line_color, false, 2.0)
			canvas.draw_line(center + Vector2(-radius * 0.55 * length_scale, 0.0),
				center + Vector2(radius * 0.55 * length_scale, 0.0),
				Color(line_color.r, line_color.g, line_color.b, 0.5), 1.0)
		"stair":
			var points := PackedVector2Array()
			var steps := 4
			var run := radius * 1.7 / float(steps)
			var rise := radius * 1.25 / float(steps)
			var origin := center + Vector2(-radius * 0.85, radius * 0.62)
			points.append(origin)
			for step in range(steps):
				var x := origin.x + float(step + 1) * run
				var y_before := origin.y - float(step) * rise
				var y_after := origin.y - float(step + 1) * rise
				points.append(Vector2(x, y_before))
				points.append(Vector2(x, y_after))
			points.append(Vector2(origin.x + radius * 1.7, origin.y))
			points.append(origin)
			canvas.draw_polyline(points, line_color, 2.0)
			var fill_points := PackedVector2Array(points)
			canvas.draw_colored_polygon(fill_points, fill_color)
		"workbench":
			var table := Rect2(center - Vector2(radius * 0.82, radius * 0.28),
				Vector2(radius * 1.64, radius * 0.28))
			canvas.draw_rect(table, fill_color, true)
			canvas.draw_rect(table, line_color, false, 2.0)
			canvas.draw_line(center + Vector2(-radius * 0.58, 0.0),
				center + Vector2(-radius * 0.58, radius * 0.7), line_color, 2.0)
			canvas.draw_line(center + Vector2(radius * 0.58, 0.0),
				center + Vector2(radius * 0.58, radius * 0.7), line_color, 2.0)
			canvas.draw_line(center + Vector2(-radius * 0.58, radius * 0.38),
				center + Vector2(radius * 0.58, radius * 0.38), line_color, 1.5)
		"roof_slope", "roof_overhang":
			var run_scale := 0.95 if role == "roof_slope" else 0.55
			var slope_points := PackedVector2Array([
				center + Vector2(-radius * 0.95, radius * 0.18),
				center + Vector2(radius * run_scale, -radius * 0.58),
				center + Vector2(radius * run_scale, -radius * 0.26),
				center + Vector2(-radius * 0.95, radius * 0.5),
			])
			canvas.draw_colored_polygon(slope_points, fill_color)
			canvas.draw_polyline(PackedVector2Array([slope_points[0], slope_points[1],
				slope_points[2], slope_points[3], slope_points[0]]), line_color, 2.0)
		"roof_ridge":
			var ridge_points := PackedVector2Array([
				center + Vector2(-radius * 0.95, radius * 0.28),
				center + Vector2(0.0, -radius * 0.42),
				center + Vector2(radius * 0.95, radius * 0.28),
				center + Vector2(radius * 0.95, radius * 0.58),
				center + Vector2(0.0, -radius * 0.12),
				center + Vector2(-radius * 0.95, radius * 0.58),
			])
			canvas.draw_colored_polygon(ridge_points, fill_color)
			canvas.draw_polyline(PackedVector2Array([ridge_points[0], ridge_points[1],
				ridge_points[2], ridge_points[3], ridge_points[4], ridge_points[5],
				ridge_points[0]]), line_color, 2.0)
		"roof_gable":
			var gable_points := PackedVector2Array([
				center + Vector2(-radius * 0.9, radius * 0.62),
				center + Vector2(radius * 0.9, radius * 0.62),
				center + Vector2(0.0, -radius * 0.68),
			])
			canvas.draw_colored_polygon(gable_points, fill_color)
			canvas.draw_polyline(PackedVector2Array([gable_points[0], gable_points[1],
				gable_points[2], gable_points[0]]), line_color, 2.0)
		"roof_rafter":
			var rafter_a := center + Vector2(-radius * 0.9, radius * 0.45)
			var rafter_b := center + Vector2(radius * 0.9, -radius * 0.5)
			canvas.draw_line(rafter_a, rafter_b, line_color, 5.0)
			canvas.draw_line(rafter_a + Vector2(0.0, radius * 0.16), rafter_b + Vector2(0.0, radius * 0.16),
				Color(line_color.r, line_color.g, line_color.b, 0.55), 2.0)
		"roof_ridge_beam":
			var ridge_beam := Rect2(center - Vector2(radius * 0.95, radius * 0.22),
				Vector2(radius * 1.9, radius * 0.44))
			canvas.draw_rect(ridge_beam, fill_color, true)
			canvas.draw_rect(ridge_beam, line_color, false, 2.0)
		_:
			canvas.draw_rect(Rect2(center - Vector2(radius * 0.6, radius * 0.6),
				Vector2(radius * 1.2, radius * 1.2)), line_color, false, 2.0)
