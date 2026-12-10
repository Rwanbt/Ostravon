extends Control
## Lightweight north-up/heading-up plan of public static box geometry.
## No second 3D render and no remote actors, loot or unexplored-world data.

const INK := Color("#d6d2c4")
const ACCENT := Color("#b6af93")
const SHADOW := Color("#111417")
const WALL := Color("#d6d2c4")
const PADDING := 12.0
const UPDATE_INTERVAL := 0.1
const SQUARE_SIZE := 160.0
const CIRCLE_FACTOR := 2.0 / sqrt(PI)

var map_range := 40.0
var heading_up := false
var map_shape := "square"
var background_opacity := 0.5
var _footprints: Array[PackedVector2Array] = []
var _bounds: Array[Rect2] = []
var _center := Vector2.ZERO
var _heading := 0.0
var _elapsed := UPDATE_INTERVAL
var _initialized := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(queue_redraw)


func rebuild(world: Node) -> void:
	_footprints.clear()
	_bounds.clear()
	if is_instance_valid(world):
		_collect(world)
	_initialized = true
	queue_redraw()


func _collect(node: Node) -> void:
	# Never traverse characters, their equipment, or moving physics objects.
	if node.is_queued_for_deletion() or node is CharacterBody3D or node is RigidBody3D or node is ArenaNetworkAvatar:
		return
	if node is CSGBox3D and node.use_collision and node.operation == CSGShape3D.OPERATION_UNION:
		_add_box(node.global_transform, node.size)
	elif node is CollisionShape3D and node.shape is BoxShape3D and not node.disabled:
		var body := node.get_parent() as StaticBody3D
		if body != null and body.collision_layer != 0:
			_add_box(node.global_transform, node.shape.size)
	for child in node.get_children():
		_collect(child)


func _add_box(pose: Transform3D, dimensions: Vector3) -> void:
	var points := PackedVector2Array()
	for x in [-0.5, 0.5]:
		for y in [-0.5, 0.5]:
			for z in [-0.5, 0.5]:
				var world := pose * (dimensions * Vector3(x, y, z))
				points.append(Vector2(world.x, world.z))
	var hull := Geometry2D.convex_hull(points)
	if hull.size() < 4:
		return
	var bounds := Rect2(hull[0], Vector2.ZERO)
	for point in hull:
		bounds = bounds.expand(point)
	_footprints.append(hull)
	_bounds.append(bounds)


func configure(range_m: float, rotate: bool, shape: String = "square", opacity: float = 0.5) -> void:
	map_range = range_m
	heading_up = rotate
	map_shape = shape
	background_opacity = opacity
	custom_minimum_size = Vector2.ONE * preferred_size(shape)
	queue_redraw()


static func preferred_size(shape: String) -> float:
	var inner := SQUARE_SIZE - PADDING * 2.0
	return inner * (CIRCLE_FACTOR if shape == "circle" else 1.0) + PADDING * 2.0


func present(origin: Vector3, heading: float, delta: float) -> void:
	_elapsed += delta
	if _elapsed < UPDATE_INTERVAL:
		return
	_elapsed = 0.0
	var next := Vector2(origin.x, origin.z)
	if not next.is_equal_approx(_center) or not is_equal_approx(heading, _heading):
		_center = next
		_heading = heading
		queue_redraw()


func _map_point(point: Vector2, factor: float) -> Vector2:
	var offset := point - _center
	if heading_up:
		offset = offset.rotated(-deg_to_rad(_heading))
	return size * 0.5 + offset * factor


func _draw() -> void:
	var font := get_theme_font(&"font", &"DataLabel")
	var center := size * 0.5
	var side := minf(size.x, size.y)
	if side <= PADDING * 2.0:
		return
	var frame := Rect2((size - Vector2.ONE * side) * 0.5 + Vector2.ONE * PADDING,
		Vector2.ONE * (side - PADDING * 2.0))
	var radius := frame.size.x * 0.5
	var round_map := map_shape == "circle"
	var background := Color(SHADOW, background_opacity)
	var border := Color("#d6d2c4b0")
	if round_map:
		draw_circle(center, radius, background, true, -1.0, true)
		draw_arc(center, radius, 0.0, TAU, 96, border, 1.0, true)
	else:
		draw_rect(frame, background)
		draw_rect(frame, border, false, 1.0)
	var factor := radius / (map_range * (CIRCLE_FACTOR if round_map else 1.0))
	var extent := map_range * sqrt(2.0)
	var world_bounds := Rect2(_center - Vector2.ONE * extent, Vector2.ONE * extent * 2.0)
	for index in _footprints.size():
		if not _bounds[index].intersects(world_bounds, true):
			continue
		var line := PackedVector2Array()
		for point in _footprints[index]:
			line.append(_map_point(point, factor))
		for index_point in range(line.size() - 1):
			var segment := _clip_circle(line[index_point], line[index_point + 1], center, radius - 1.0) if round_map else _clip_segment(line[index_point], line[index_point + 1], frame.grow(-1.0))
			if segment.size() == 2:
				draw_line(segment[0], segment[1], SHADOW, 2.0, true)
				draw_line(segment[0], segment[1], WALL, 1.0, true)
	var angle := 0.0 if heading_up else deg_to_rad(_heading)
	var arrow := PackedVector2Array()
	for point in [Vector2(0, -8), Vector2(6, 6), Vector2(0, 3), Vector2(-6, 6)]:
		arrow.append(center + point.rotated(angle))
	draw_colored_polygon(arrow, ACCENT)
	arrow.append(arrow[0])
	draw_polyline(arrow, SHADOW, 1.5, true)
	var north := center + Vector2(0, -radius + 12).rotated(-deg_to_rad(_heading) if heading_up else 0.0)
	_text(font, "N", north - Vector2(4, -4))
	var range_text := "±%d m" % roundi(map_range * (CIRCLE_FACTOR if round_map else 1.0))
	var text_width := font.get_string_size(range_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_text(font, range_text, center + Vector2(-text_width * 0.5, radius - 9.0))
	if not _initialized:
		_text(font, "—", center + Vector2(12, 4))


# Liang-Barsky segment clipping.
static func _clip_segment(a: Vector2, b: Vector2, rect: Rect2) -> PackedVector2Array:
	var delta := b - a
	var lower := 0.0
	var upper := 1.0
	var p := [-delta.x, delta.x, -delta.y, delta.y]
	var q := [a.x - rect.position.x, rect.end.x - a.x, a.y - rect.position.y, rect.end.y - a.y]
	for index in 4:
		if is_zero_approx(p[index]):
			if q[index] < 0:
				return PackedVector2Array()
			continue
		var ratio: float = q[index] / p[index]
		if p[index] < 0:
			lower = maxf(lower, ratio)
		else:
			upper = minf(upper, ratio)
		if lower > upper:
			return PackedVector2Array()
	return PackedVector2Array([a + delta * lower, a + delta * upper])


# Clip a finite segment against the disk, including outside-to-outside crossings.
static func _clip_circle(a: Vector2, b: Vector2, center: Vector2, radius: float) -> PackedVector2Array:
	var delta := b - a
	var offset := a - center
	var length_squared := delta.length_squared()
	if length_squared <= 0.000001:
		return PackedVector2Array()
	var projection := offset.dot(delta)
	var discriminant := projection * projection - length_squared * (offset.length_squared() - radius * radius)
	if discriminant < 0.0:
		return PackedVector2Array()
	var root := sqrt(discriminant)
	var lower := maxf(0.0, (-projection - root) / length_squared)
	var upper := minf(1.0, (-projection + root) / length_squared)
	if lower > upper:
		return PackedVector2Array()
	return PackedVector2Array([a + delta * lower, a + delta * upper])


func _text(font: Font, value: String, point: Vector2) -> void:
	draw_string_outline(font, point, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, SHADOW)
	draw_string(font, point, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
