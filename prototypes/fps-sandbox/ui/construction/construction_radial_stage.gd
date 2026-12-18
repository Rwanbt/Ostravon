class_name ConstructionRadialStage
extends RefCounted

## Shared offscreen presentation stage for the radial V2 thumbnails and the
## live centre preview: one isometric orthographic camera rule, one neutral
## lighting rig and one transparent background. Owning this here keeps every
## thumbnail and the enlarged preview visually homogeneous.

const ISO_ELEVATION_DEGREES := 35.264
const ISO_AZIMUTH_DEGREES := 45.0
const THUMBNAIL_MARGIN := 1.10
const ROTATING_MARGIN := 1.06
const MIN_EXTENT_METERS := 0.05

const KEY_LIGHT_ENERGY := 1.35
const FILL_LIGHT_ENERGY := 0.45
const AMBIENT_LIGHT_ENERGY := 0.72


static func rendering_available() -> bool:
	return DisplayServer.get_name() != "headless"


static func build_environment() -> WorldEnvironment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.92, 0.95, 1.0)
	environment.ambient_light_energy = AMBIENT_LIGHT_ENERGY
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.name = "RadialStageEnvironment"
	world_environment.environment = environment
	return world_environment


static func build_lights() -> Array[DirectionalLight3D]:
	var key_light := _make_light(Vector3(-0.45, -0.8, -0.4), KEY_LIGHT_ENERGY,
		Color(1.0, 0.98, 0.95))
	var fill_light := _make_light(Vector3(0.6, -0.35, 0.7), FILL_LIGHT_ENERGY,
		Color(0.82, 0.9, 1.0))
	return [key_light, fill_light]


static func build_camera() -> Camera3D:
	var camera := Camera3D.new()
	camera.name = "RadialStageCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	return camera


## Returns {"found": bool, "bounds": AABB} in the visual root's coordinate space.
static func visual_bounds(root: Node3D) -> Dictionary:
	var found := false
	var bounds := AABB()
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var relative: Transform3D = item[1]
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			if mesh_instance.mesh != null:
				var local := relative * mesh_instance.transform
				var box: AABB = local * mesh_instance.get_aabb()
				if found:
					bounds = bounds.merge(box)
				else:
					bounds = box
					found = true
		for child: Node in node.get_children():
			var child_relative := relative
			if child is Node3D:
				child_relative = relative * (child as Node3D).transform
			stack.append([child, child_relative])
	return {"found": found, "bounds": bounds}


## Frames an orthographic isometric camera on the bounds. Rotation-safe framing
## fits the bounding sphere so a slowly spinning preview never clips.
static func frame_camera(camera: Camera3D, bounds: AABB,
		elevation_degrees: float = ISO_ELEVATION_DEGREES,
		azimuth_degrees: float = ISO_AZIMUTH_DEGREES,
		margin: float = THUMBNAIL_MARGIN, rotation_safe: bool = false) -> bool:
	if bounds.size.length() < MIN_EXTENT_METERS * 0.5:
		return false
	var center := bounds.get_center()
	var direction := _camera_direction(elevation_degrees, azimuth_degrees)
	var basis := Basis.looking_at(-direction, Vector3.UP)
	var horizontal := basis.x
	var vertical := basis.y
	var minimum_x := INF
	var maximum_x := -INF
	var minimum_y := INF
	var maximum_y := -INF
	for corner: Vector3 in _bounds_corners(bounds):
		var offset := corner - center
		var projected_x := offset.dot(horizontal)
		var projected_y := offset.dot(vertical)
		minimum_x = minf(minimum_x, projected_x)
		maximum_x = maxf(maximum_x, projected_x)
		minimum_y = minf(minimum_y, projected_y)
		maximum_y = maxf(maximum_y, projected_y)
	var extent := maxf(maximum_x - minimum_x, maximum_y - minimum_y)
	if rotation_safe:
		extent = maxf(extent, bounds.size.length())
	extent = maxf(extent, MIN_EXTENT_METERS)
	var distance := maxf(extent, bounds.size.length()) * 2.0 + 2.0
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = extent * margin
	camera.near = 0.01
	camera.far = distance + extent + bounds.size.length() + 10.0
	camera.transform = Transform3D(basis, center + direction * distance)
	return true


static func _camera_direction(elevation_degrees: float, azimuth_degrees: float) -> Vector3:
	var elevation := deg_to_rad(elevation_degrees)
	var azimuth := deg_to_rad(azimuth_degrees)
	return Vector3(cos(elevation) * sin(azimuth), sin(elevation),
		cos(elevation) * cos(azimuth)).normalized()


static func _bounds_corners(bounds: AABB) -> Array[Vector3]:
	var corners: Array[Vector3] = []
	for x: float in [bounds.position.x, bounds.end.x]:
		for y: float in [bounds.position.y, bounds.end.y]:
			for z: float in [bounds.position.z, bounds.end.z]:
				corners.append(Vector3(x, y, z))
	return corners


static func _make_light(travel_direction: Vector3, energy: float, color: Color) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.light_energy = energy
	light.light_color = color
	light.shadow_enabled = false
	light.transform = Transform3D(
		Basis.looking_at(travel_direction.normalized(), Vector3.UP), Vector3.ZERO)
	return light
