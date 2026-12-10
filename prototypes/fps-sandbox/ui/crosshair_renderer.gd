extends RefCounted

const REFERENCE_HEIGHT := 720.0
const MIN_VISIBLE_ALPHA := 0.01
const FEATHER_PX := 1.0
const MAX_FEATHER_MITER := 3.0
const MAX_CHEVRON_MITER := 4.0
const CIRCLE_SEGMENTS := 64
const CARDINALS := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
const DIAGONALS := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
## A T is a bar with a stem below: the top branch would hide what the sight frames.
const T_DIRECTIONS := [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]
const BRANCH_SHAPES := ["plus", "cross", "t", "chevron"]
const REFLEX_LEGACY_TINT := Color(1.0, 0.09, 0.045)
const SCOPE_LEGACY_TINT := Color(0.94, 0.17, 0.08)
const SCOPE_LEGACY_INK := Color(0.07, 0.08, 0.08)


## Call from a CanvasItem draw callback with local coordinates and a validated profile.
static func draw_reticle(canvas: CanvasItem, size_px: Vector2, aim_screen: Vector2,
		pixel_radius: float, visibility_alpha: float, profile: Dictionary,
		melee: bool = false, steady_screen: Vector2 = Vector2.INF, melee_in_range: bool = false) -> void:
	if visibility_alpha <= MIN_VISIBLE_ALPHA:
		return
	var melee_mode: Dictionary = profile["melee"]
	var use_melee: bool = melee and melee_mode["custom"]
	var mode: Dictionary = melee_mode if use_melee else profile["ranged"]
	var range_tint: Color = melee_mode["range_color"] if use_melee and melee_in_range and melee_mode["range_color_enabled"] else Color.TRANSPARENT
	var center := aim_screen if mode["dynamic"] or steady_screen == Vector2.INF else steady_screen
	var scale_px := _pixel_scale(size_px)
	var spread_limit := minf(size_px.x, size_px.y) * 0.325
	# Source-over blending leaves the steady sight and center readable over the spread.
	_draw_arms_layer(canvas, center, scale_px, visibility_alpha, mode["spread"], pixel_radius, spread_limit, range_tint)
	_draw_arms_layer(canvas, center, scale_px, visibility_alpha, mode["static"], 0.0, INF, range_tint)
	_draw_center_layer(canvas, center, scale_px, visibility_alpha, mode["center"], range_tint)


static func draw_scope(canvas: CanvasItem, size_px: Vector2, alpha: float,
		profile: Dictionary) -> void:
	if alpha <= MIN_VISIBLE_ALPHA:
		return
	var scope: Dictionary = profile["scope"]
	var center := size_px * 0.5
	var radius := minf(size_px.x, size_px.y) * 0.435
	var scale_px := _pixel_scale(size_px)
	_draw_scope_mask(canvas, center, radius, size_px.length(), scale_px, alpha)
	var shape_scale := scale_px * float(scope["scale"])
	var ticks_in_front: bool = scope.get("ticks_in_front", true)
	if scope["ticks_enabled"] and not ticks_in_front:
		_draw_scope_ticks(canvas, center, radius, shape_scale, alpha, scope)
	if scope["shape"] == "default":
		_draw_scope_sight(canvas, center, radius * float(scope["scale"]), shape_scale, alpha, scope)
		_draw_optic_overlays(canvas, center, shape_scale, alpha, scope, radius)
	else:
		# Branches stop at the aperture edge: past it they would cover the black mask.
		_draw_optic(canvas, center, shape_scale, alpha, scope, SCOPE_LEGACY_TINT, radius)
	if scope["ticks_enabled"] and ticks_in_front:
		_draw_scope_ticks(canvas, center, radius, shape_scale, alpha, scope)
	_draw_optic_center(canvas, center, shape_scale, alpha, scope)


static func draw_reflex(canvas: CanvasItem, size_px: Vector2, alpha: float,
		profile: Dictionary) -> void:
	if alpha <= MIN_VISIBLE_ALPHA:
		return
	var optics: Dictionary = profile["optics"]
	var center := size_px * 0.5
	var scale_px := _pixel_scale(size_px) * float(optics["scale"])
	if optics["shape"] == "default":
		var opacity := alpha * float(optics.get("opacity", 1.0))
		canvas.draw_circle(center, 3.3 * scale_px, Color(0.45, 0.018, 0.012, opacity * 0.8), true, -1.0, true)
		canvas.draw_circle(center, 1.7 * scale_px, _optic_color(optics, REFLEX_LEGACY_TINT, opacity), true, -1.0, true)
		_draw_optic_overlays(canvas, center, scale_px, alpha, optics)
	else:
		_draw_optic(canvas, center, scale_px, alpha, optics, REFLEX_LEGACY_TINT)
	_draw_optic_center(canvas, center, scale_px, alpha, optics)


static func draw_hitmarker(canvas: CanvasItem, size_px: Vector2, hit_screen: Vector2,
		alpha: float, outcome: Variant, profile: Dictionary = {}) -> void:
	if alpha <= MIN_VISIBLE_ALPHA:
		return
	var scale_px := _pixel_scale(size_px)
	if outcome is bool:
		_draw_legacy_hitmarker(canvas, hit_screen, scale_px, alpha, outcome)
		return
	var markers: Dictionary = profile.get("hitmarkers", {})
	var layer: Dictionary = markers.get(outcome, {})
	if not layer.is_empty():
		_draw_arms_layer(canvas, hit_screen, scale_px, alpha, layer, 0.0, INF)


static func hitmarker_alpha(remaining_seconds: float, duration_seconds: float) -> float:
	if duration_seconds <= 0.0:
		return 0.0
	return smoothstep(0.0, 0.64, remaining_seconds / duration_seconds)


static func _draw_legacy_hitmarker(canvas: CanvasItem, hit_screen: Vector2,
		scale_px: float, alpha: float, headshot: bool) -> void:
	var tint := Color(1.0, 0.58, 0.26, alpha) if headshot else Color(1, 1, 1, alpha)
	for diagonal: Vector2 in DIAGONALS:
		var inner := hit_screen + diagonal * 4.0 * scale_px
		var outer := hit_screen + diagonal * 9.0 * scale_px
		canvas.draw_line(inner, outer, Color(0.03, 0.04, 0.055, alpha), 4.0 * scale_px, true)
		canvas.draw_line(inner, outer, tint, 2.0 * scale_px, true)


static func _pixel_scale(size_px: Vector2) -> float:
	return clampf(size_px.y / REFERENCE_HEIGHT, 0.7, 2.5)


static func _with_opacity(tint: Color, opacity: float) -> Color:
	return Color(tint, tint.a * opacity)


static func _draw_center_layer(canvas: CanvasItem, center: Vector2, scale_px: float,
		alpha: float, layer: Dictionary, range_tint: Color) -> void:
	if not layer["enabled"]:
		return
	var radius: float = layer["radius"] * scale_px
	var outline: float = layer["outline_thickness"] * scale_px
	var edge := _with_opacity(layer["outline_color"], alpha * float(layer["outline_opacity"]))
	var tint := _with_opacity(range_tint if range_tint.a > 0.0 else layer["color"], alpha * float(layer["opacity"]))
	var shape: String = layer["shape"]
	if outline > 0.0 and edge.a > 0.0:
		if shape == "ring":
			canvas.draw_circle(center, radius, edge, false, radius * 0.4 + outline * 2.0, true)
		else:
			_draw_center_shape(canvas, center, shape, radius + outline, edge)
	if tint.a > 0.0:
		_draw_center_shape(canvas, center, shape, radius, tint)


static func _draw_center_shape(canvas: CanvasItem, center: Vector2, shape: String,
		radius: float, tint: Color) -> void:
	if radius <= 0.0:
		return
	match shape:
		"dot":
			canvas.draw_circle(center, radius, tint, true, -1.0, true)
		"ring":
			canvas.draw_circle(center, radius, tint, false, radius * 0.4, true)
		"square":
			var extent := Vector2.ONE * radius
			canvas.draw_rect(Rect2(center - extent, extent * 2.0), tint)
		"diamond":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
				center + Vector2.DOWN * radius, center + Vector2.LEFT * radius]), tint)


static func _draw_arms_layer(canvas: CanvasItem, center: Vector2, scale_px: float,
		alpha: float, layer: Dictionary, radial_offset: float, gap_limit: float,
		range_tint: Color = Color.TRANSPARENT) -> void:
	if not layer["enabled"]:
		return
	var gap := minf(float(layer["gap"]) * scale_px + radial_offset, gap_limit)
	var length: float = layer["length"] * scale_px
	var thickness: float = layer["thickness"] * scale_px
	var waist := _waist(layer, scale_px)
	if length <= 0.0 or maxf(thickness, maxf(float(layer["tip_thickness"]) * scale_px, waist.x)) <= 0.0:
		return
	var outline: float = layer["outline_thickness"] * scale_px
	var edge := _with_opacity(layer["outline_color"], alpha * float(layer["outline_opacity"]))
	var tint := _with_opacity(range_tint if range_tint.a > 0.0 else layer["color"], alpha * float(layer["opacity"]))
	var shape: String = layer["shape"]
	if shape == "ring":
		_draw_ring(canvas, center, gap + length * 0.5, thickness, tint, edge, outline)
		return
	var widths := Vector2(thickness, float(layer["tip_thickness"]) * scale_px)
	_draw_branches(canvas, center, branch_directions(shape, layer), gap, length, widths, waist, tint, edge, outline)


## Unit directions of the branches of a shape, in screen space (y down).
static func branch_directions(shape: String, style: Dictionary) -> Array:
	match shape:
		"cross":
			return DIAGONALS
		"t":
			return T_DIRECTIONS
		"chevron":
			# ʌ: both branches leave the apex downward, each at the angle from the vertical.
			var angle := deg_to_rad(float(style.get("chevron_angle", 45.0)))
			return [Vector2(-sin(angle), cos(angle)), Vector2(sin(angle), cos(angle))]
	return CARDINALS


## Draws branches with an optional outline drawn first, slightly larger on every side.
static func _draw_branches(canvas: CanvasItem, center: Vector2, directions: Array, gap: float,
		length: float, widths: Vector2, waist: Vector2, tint: Color, edge: Color, outline: float) -> void:
	if outline > 0.0 and edge.a > 0.0:
		var outlined_gap := maxf(gap - outline, 0.0)
		var outlined_waist := Vector2(waist.x + outline * 2.0 if waist.x > 0.0 else 0.0, waist.y)
		_draw_arms(canvas, center, directions, outlined_gap, gap + length + outline - outlined_gap,
			widths + Vector2.ONE * outline * 2.0, edge, outlined_waist)
	if tint.a > 0.0:
		_draw_arms(canvas, center, directions, gap, length, widths, tint, waist)


static func _draw_ring(canvas: CanvasItem, center: Vector2, radius: float, thickness: float,
		tint: Color, edge: Color, outline: float) -> void:
	if radius <= 0.0 or thickness <= 0.0:
		return
	if outline > 0.0 and edge.a > 0.0:
		canvas.draw_circle(center, radius, edge, false, thickness + outline * 2.0, true)
	if tint.a > 0.0:
		canvas.draw_circle(center, radius, tint, false, thickness, true)


## Waist width in pixels and its position along the branch, from inner (0) to outer (1) end.
static func _waist(style: Dictionary, scale_px: float) -> Vector2:
	return Vector2(float(style.get("waist_thickness", 0.0)) * scale_px, float(style.get("waist_position", 0.5)))


static func _draw_arms(canvas: CanvasItem, center: Vector2, directions: Array,
		gap: float, length: float, widths: Vector2, tint: Color, waist := Vector2(0.0, 0.5)) -> void:
	if length <= 0.0:
		return
	for axis: Vector2 in directions:
		var outline := branch_outline(center, axis.normalized(), gap, length, widths, waist)
		if outline.size() == 2:
			canvas.draw_line(outline[0], outline[1], tint, widths.x, true)
		elif outline.size() >= 3:
			draw_feathered_polygon(canvas, outline, tint)


## Fills a convex polygon with a one-pixel alpha feather around its edges.
## WHY: draw_colored_polygon is aliased; at 2–4 px wide a tapered branch snapped
## to whole pixels reads as a stub plus a hairline instead of a triangle.
## One triangle array per polygon keeps the cost to a single canvas command.
static func draw_feathered_polygon(canvas: CanvasItem, points: PackedVector2Array, tint: Color) -> void:
	var count := points.size()
	var centroid := Vector2.ZERO
	for point: Vector2 in points:
		centroid += point
	centroid /= count
	var vertices := PackedVector2Array(points)
	var colors := PackedColorArray()
	colors.resize(count * 2)
	var clear := Color(tint, 0.0)
	for index in count:
		vertices.append(points[index] + _feather_offset(points, index, centroid))
		colors[index] = tint
		colors[count + index] = clear
	var indices := PackedInt32Array()
	for index in range(1, count - 1):
		indices.append_array(PackedInt32Array([0, index, index + 1]))
	for index in count:
		var next := (index + 1) % count
		indices.append_array(PackedInt32Array([index, next, count + next, index, count + next, count + index]))
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, vertices, colors)


static func _feather_offset(points: PackedVector2Array, index: int, centroid: Vector2) -> Vector2:
	var count := points.size()
	var previous := points[(index + count - 1) % count]
	var current := points[index]
	var following := points[(index + 1) % count]
	var normal_in := _outward_normal(previous, current, centroid)
	var normal_out := _outward_normal(current, following, centroid)
	var bisector := (normal_in + normal_out).normalized()
	if bisector == Vector2.ZERO:
		return normal_out * FEATHER_PX
	# A sharp tip would need an unbounded miter; capping it keeps a soft point.
	var miter := FEATHER_PX / maxf(bisector.dot(normal_out), 1.0 / MAX_FEATHER_MITER)
	return bisector * miter


static func _outward_normal(start: Vector2, end: Vector2, centroid: Vector2) -> Vector2:
	var normal := (end - start).orthogonal().normalized()
	return -normal if normal.dot((start + end) * 0.5 - centroid) < 0.0 else normal


## Convex outline of one branch: the hull of its inner end, outer end and waist.
## Equal ends give a rectangle (returned as a two-point line for antialiasing),
## unequal ends a trapezoid, one zero end a triangle, two zero ends a diamond.
## A waist narrower than the straight profile at its position adds no vertex.
static func branch_outline(center: Vector2, direction: Vector2, gap: float, length: float,
		widths: Vector2, waist: Vector2) -> PackedVector2Array:
	var inner := center + direction * gap
	var outer := inner + direction * length
	var position := clampf(waist.y, 0.0, 1.0)
	var bulges := waist.x > lerpf(widths.x, widths.y, position)
	if not bulges and is_equal_approx(widths.x, widths.y):
		return PackedVector2Array([inner, outer]) if widths.x > 0.0 else PackedVector2Array()
	var across := direction.orthogonal()
	var stations: Array[Vector3] = [Vector3(inner.x, inner.y, widths.x * 0.5)]
	if bulges:
		var middle := inner.lerp(outer, position)
		stations.append(Vector3(middle.x, middle.y, waist.x * 0.5))
	stations.append(Vector3(outer.x, outer.y, widths.y * 0.5))
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for station: Vector3 in stations:
		var at := Vector2(station.x, station.y)
		if station.z > 0.0:
			left.append(at + across * station.z)
			right.append(at - across * station.z)
		else:
			left.append(at)
	right.reverse()
	left.append_array(right)
	return left if left.size() >= 3 else PackedVector2Array()


static func _optic_color(optics: Dictionary, original: Color, alpha: float) -> Color:
	var tint: Color = optics["color"] if optics["override_color"] else original
	return _with_opacity(tint, alpha)


## Symbol of a reflex or scope sight, with its outline and optional ring.
## `aperture_radius` > 0 stops branches at the scope edge.
static func _draw_optic(canvas: CanvasItem, sight: Vector2, scale_px: float, alpha: float,
		style: Dictionary, legacy_tint: Color, aperture_radius := 0.0) -> void:
	var opacity := alpha * float(style.get("opacity", 1.0))
	var tint := _optic_color(style, legacy_tint, opacity)
	var outline := float(style.get("outline_thickness", 0.0)) * scale_px
	var edge := _optic_edge(style, opacity)
	var shape: String = style["shape"]
	var gap := float(style["gap"]) * scale_px
	var length := float(style["length"]) * scale_px
	var thickness := float(style["thickness"]) * scale_px
	match shape:
		"dot":
			if outline > 0.0 and edge.a > 0.0:
				canvas.draw_circle(sight, 1.7 * scale_px + outline, edge, true, -1.0, true)
			_draw_center_shape(canvas, sight, shape, 1.7 * scale_px, tint)
		"ring":
			_draw_ring(canvas, sight, gap + length * 0.5, thickness, tint, edge, outline)
		"chevron":
			if aperture_radius > 0.0:
				length = minf(length, aperture_radius)
			var tapers := Vector2(thickness, float(style["tip_thickness"]) * scale_px)
			_draw_chevron(canvas, sight, branch_directions(shape, style), length, tapers, tint, edge, outline)
		_:
			if aperture_radius > 0.0:
				length = minf(length, maxf(aperture_radius - gap, 0.0))
			var widths := Vector2(thickness, float(style["tip_thickness"]) * scale_px)
			_draw_branches(canvas, sight, branch_directions(shape, style), gap, length, widths,
				_waist(style, scale_px), tint, edge, outline)
	_draw_optic_overlays(canvas, sight, scale_px, alpha, style, aperture_radius)


static func _draw_chevron(canvas: CanvasItem, apex: Vector2, directions: Array, length: float,
		widths: Vector2, tint: Color, edge: Color, outline: float) -> void:
	if outline > 0.0 and edge.a > 0.0:
		for arm: PackedVector2Array in chevron_outlines(apex, directions, length + outline, widths + Vector2.ONE * outline * 2.0):
			draw_feathered_polygon(canvas, arm, edge)
	if tint.a > 0.0:
		for arm: PackedVector2Array in chevron_outlines(apex, directions, length, widths):
			draw_feathered_polygon(canvas, arm, tint)


## Both arms of a ʌ, joined at the apex by a mitre on the vertical axis instead of
## two square-cut ends, so the chevron reads as one continuous stroke. Each arm is
## convex: its inner edge is the mitre segment, its outer edge the tapered tip.
static func chevron_outlines(apex: Vector2, directions: Array, length: float,
		widths: Vector2) -> Array[PackedVector2Array]:
	var arms: Array[PackedVector2Array] = []
	var half_inner := widths.x * 0.5
	var half_outer := widths.y * 0.5
	if length <= 0.0 or maxf(half_inner, half_outer) <= 0.0:
		return arms
	for direction: Vector2 in directions:
		var across := direction.orthogonal()
		var tip := apex + direction * length
		var outline := PackedVector2Array()
		for side: float in [1.0, -1.0]:
			var shifted := apex + across * half_inner * side
			# Slide along the arm until the edge meets the symmetry axis; capped so a
			# very narrow angle gives a short bevel rather than an unbounded spike.
			var travel := clampf(-(shifted.x - apex.x) / direction.x if not is_zero_approx(direction.x) else 0.0,
				-MAX_CHEVRON_MITER * half_inner, MAX_CHEVRON_MITER * half_inner)
			var mitre := shifted + direction * travel
			var tip_corner := tip + across * half_outer * side
			if side > 0.0:
				outline.append(mitre)
				outline.append(tip_corner)
			else:
				if half_outer > 0.0:
					outline.append(tip_corner)
				outline.append(mitre)
		if half_inner <= 0.0:
			outline.remove_at(0)
		if outline.size() >= 3:
			arms.append(outline)
	return arms


static func _optic_edge(style: Dictionary, opacity: float) -> Color:
	return _with_opacity(style.get("outline_color", Color.BLACK), opacity * float(style.get("outline_opacity", 0.0)))


## Ring drawn around any optic symbol, independent of its shape.
static func _draw_optic_overlays(canvas: CanvasItem, sight: Vector2, scale_px: float, alpha: float,
		style: Dictionary, aperture_radius := 0.0) -> void:
	if not style.get("ring_enabled", false):
		return
	var opacity := alpha * float(style.get("opacity", 1.0))
	var radius := float(style["ring_radius"]) * scale_px
	if aperture_radius > 0.0:
		radius = minf(radius, aperture_radius)
	_draw_ring(canvas, sight, radius, float(style["ring_thickness"]) * scale_px,
		_with_opacity(style["ring_color"], opacity), _optic_edge(style, opacity),
		float(style.get("outline_thickness", 0.0)) * scale_px)


## Centre dot drawn last, above the symbol, ticks and ring.
static func _draw_optic_center(canvas: CanvasItem, sight: Vector2, scale_px: float, alpha: float,
		style: Dictionary) -> void:
	if not style.get("center_enabled", false):
		return
	var opacity := alpha * float(style.get("opacity", 1.0))
	var radius := float(style["center_radius"]) * scale_px
	var outline := float(style.get("outline_thickness", 0.0)) * scale_px
	var edge := _optic_edge(style, opacity)
	if outline > 0.0 and edge.a > 0.0:
		canvas.draw_circle(sight, radius + outline, edge, true, -1.0, true)
	canvas.draw_circle(sight, radius, _with_opacity(style["center_color"], opacity), true, -1.0, true)


static func _draw_scope_mask(canvas: CanvasItem, center: Vector2, radius: float,
		outer: float, scale_px: float, alpha: float) -> void:
	const CACHE_KEY := &"_crosshair_scope_mask"
	# The mask changes only on resize; aim and ADS opacity do not affect its geometry.
	var cached: Dictionary = canvas.get_meta(CACHE_KEY, {})
	if cached.get("center") != center:
		cached = {"center": center, "mesh": _scope_mask_mesh(center, radius, outer)}
		canvas.set_meta(CACHE_KEY, cached)
	canvas.draw_mesh(cached["mesh"], null, Transform2D.IDENTITY, Color(0.012, 0.015, 0.018, alpha))
	canvas.draw_arc(center, radius, 0.0, TAU, CIRCLE_SEGMENTS, Color(0.24, 0.29, 0.30, alpha), 1.4 * scale_px, true)


static func _scope_mask_mesh(center: Vector2, radius: float, outer: float) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	for index in range(CIRCLE_SEGMENTS + 1):
		var direction := Vector2.from_angle(TAU * float(index) / CIRCLE_SEGMENTS)
		vertices.append(center + direction * radius)
		vertices.append(center + direction * outer)
		if index < CIRCLE_SEGMENTS:
			var start := index * 2
			indices.append_array(PackedInt32Array([
				start, start + 1, start + 3, start, start + 3, start + 2,
			]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh


static func _draw_scope_sight(canvas: CanvasItem, sight: Vector2, radius: float,
		scale_px: float, alpha: float, optics: Dictionary) -> void:
	var ink := _optic_color(optics, Color(0.07, 0.08, 0.08), alpha)
	var edge := Color(0.9, 0.91, 0.86, alpha * 0.68)
	for direction: Vector2 in CARDINALS:
		var inner := sight + direction * 3.0 * scale_px
		var finish := sight + direction * radius * 0.45
		canvas.draw_line(inner, finish, edge, 2.4 * scale_px, true)
		canvas.draw_line(inner, finish, ink, 1.2 * scale_px, true)


static func _draw_scope_ticks(canvas: CanvasItem, center: Vector2, radius: float,
		scale_px: float, alpha: float, scope: Dictionary) -> void:
	var spacing := float(scope["tick_spacing"]) * scale_px
	var half_length := float(scope["tick_length"]) * scale_px * 0.5
	var widths := Vector2(float(scope["tick_thickness"]), float(scope.get("tick_end_thickness", scope["tick_thickness"]))) * scale_px
	if spacing <= 0.0 or half_length <= 0.0 or maxf(widths.x, widths.y) <= 0.0:
		return
	var tint := _with_opacity(scope.get("tick_color", SCOPE_LEGACY_INK), alpha * float(scope.get("opacity", 1.0)))
	var growth := float(scope.get("tick_growth", 0.0)) * scale_px * 0.5
	for index in range(1, int(scope["tick_count"]) + 1):
		var drop := spacing * index
		var bottom := drop + maxf(widths.x, widths.y) * 0.5
		if bottom >= radius:
			break
		var tick_half := maxf(half_length + growth * (index - 1), 0.5 * scale_px)
		var extent := minf(tick_half, sqrt(radius * radius - bottom * bottom))
		_draw_tick(canvas, center + Vector2.DOWN * drop, extent, widths, tint)


## One horizontal tick, symmetric about its middle: `widths.x` at the middle, `widths.y`
## at both ends. Each half is the same branch geometry as the crosshair branches.
static func _draw_tick(canvas: CanvasItem, mark: Vector2, extent: float, widths: Vector2, tint: Color) -> void:
	if is_equal_approx(widths.x, widths.y):
		canvas.draw_line(mark + Vector2.LEFT * extent, mark + Vector2.RIGHT * extent, tint, widths.x, true)
		return
	var outline := tick_outline(mark, extent, widths)
	if outline.is_empty():
		for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT]:
			var half := branch_outline(mark, direction, 0.0, extent, widths, Vector2(0.0, 0.5))
			if half.size() >= 3:
				draw_feathered_polygon(canvas, half, tint)
	else:
		draw_feathered_polygon(canvas, outline, tint)


## Single convex outline of a tick when its middle is at least as wide as its ends
## (hexagon, or diamond with pointed ends). Wider ends make it concave: returns empty
## and the caller draws two halves instead.
static func tick_outline(mark: Vector2, extent: float, widths: Vector2) -> PackedVector2Array:
	if widths.y > widths.x:
		return PackedVector2Array()
	var middle := widths.x * 0.5
	var end := widths.y * 0.5
	var points := PackedVector2Array()
	var left := mark + Vector2.LEFT * extent
	var right := mark + Vector2.RIGHT * extent
	for at: Vector2 in [left, mark, right]:
		var half := middle if at == mark else end
		points.append(at + Vector2.UP * half)
	if end > 0.0:
		points.append(right + Vector2.DOWN * end)
	points.append(mark + Vector2.DOWN * middle)
	if end > 0.0:
		points.append(left + Vector2.DOWN * end)
	return points
