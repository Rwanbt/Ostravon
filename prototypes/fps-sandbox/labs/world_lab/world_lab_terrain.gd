extends RefCounted

# Deterministic heightfield used by the World Lab. It owns both the visual mesh
# and the collision shape so a placement can always be resolved against the
# same surface the player walks on. Native Godot only: Terrain3D v1.1.0 loads
# under 4.7.2, but the first playable map must not depend on its editor workflow.

const Layout = preload("res://labs/world_lab/world_lab_layout.gd")

## A trail must be walkable: its height is sampled along the polyline and
## smoothed, instead of simply following the noise underneath.
const PATH_SAMPLE_STEP := 2.0
const PATH_SMOOTH_PASSES := 40
const PATH_PIN_METERS := 6.0
## Blend shoulder outside the tread so the trail never forms a step.
const PATH_SHOULDER := 1.2
## The tread sits slightly below the surrounding ground, like a worn path.
const PATH_DEPRESSION := 0.06

var _height_noise := FastNoiseLite.new()
var _detail_noise := FastNoiseLite.new()
var _paths: Array[PackedVector2Array] = []
var _path_profiles: Array[Dictionary] = []
var _pads: Array[Dictionary] = []
var _height_offset := 0.0


func _init() -> void:
	_height_noise.seed = Layout.SEED
	_height_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_height_noise.frequency = 0.0055
	_height_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_height_noise.fractal_octaves = 5
	_height_noise.fractal_lacunarity = 2.0
	_height_noise.fractal_gain = 0.52
	_detail_noise.seed = Layout.SEED + 17
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail_noise.frequency = 0.022
	_detail_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_detail_noise.fractal_octaves = 3
	_paths = Layout.paths()
	_height_offset = -_raw_height(Layout.SPAWN.x, Layout.SPAWN.y)
	for pad: Dictionary in Layout.pads():
		var center: Vector2 = pad["center"]
		var target := _raw_height(center.x, center.y) + float(pad["raise"])
		_pads.append({
			"center": center,
			"radius": float(pad["radius"]),
			"core": float(pad.get("core", 0.55)),
			"target": target,
		})
	_build_path_profiles()


func height_at(x: float, z: float) -> float:
	var height := _pad_height(x, z)
	var nearest := nearest_path(x, z)
	var distance := float(nearest["distance"])
	if distance < Layout.PATH_HALF_WIDTH + PATH_SHOULDER:
		var target := _profile_height(nearest) - PATH_DEPRESSION
		var weight := 1.0 - smoothstep(Layout.PATH_HALF_WIDTH * 0.45,
			Layout.PATH_HALF_WIDTH + PATH_SHOULDER, distance)
		height = lerp(height, target, weight)
	return height


func slope_at(x: float, z: float) -> float:
	var epsilon := 1.5
	var dx := height_at(x + epsilon, z) - height_at(x - epsilon, z)
	var dz := height_at(x, z + epsilon) - height_at(x, z - epsilon)
	return Vector2(dx, dz).length() / (2.0 * epsilon)


func nearest_path(x: float, z: float) -> Dictionary:
	var best := {"distance": INF, "point": Vector2.ZERO, "profile": -1, "index": 0,
		"t": 0.0}
	var query := Vector2(x, z)
	for profile_index in _path_profiles.size():
		var points: PackedVector2Array = _path_profiles[profile_index]["points"]
		for index in range(points.size() - 1):
			var start := points[index]
			var end := points[index + 1]
			var point := Geometry2D.get_closest_point_to_segment(query, start, end)
			var distance := query.distance_to(point)
			if distance >= float(best["distance"]):
				continue
			var length := start.distance_to(end)
			var t := 0.0 if length <= 0.0 else clampf(
				start.distance_to(point) / length, 0.0, 1.0)
			best = {"distance": distance, "point": point, "profile": profile_index,
				"index": index, "t": t}
	return best


# Each polyline is resampled at a fixed step, graded by smoothing, then pinned
# back to the real ground at both ends so it still meets its zones.
func _build_path_profiles() -> void:
	for polyline: PackedVector2Array in _paths:
		var points := PackedVector2Array()
		var heights := PackedFloat32Array()
		for index in range(polyline.size() - 1):
			var start := polyline[index]
			var end := polyline[index + 1]
			var steps := maxi(1, int(ceil(start.distance_to(end) / PATH_SAMPLE_STEP)))
			for step in steps:
				var point := start.lerp(end, float(step) / float(steps))
				points.append(point)
				heights.append(_pad_height(point.x, point.y))
		var last := polyline[polyline.size() - 1]
		points.append(last)
		heights.append(_pad_height(last.x, last.y))
		var ground := heights.duplicate()
		heights = _pin_ends(_smoothed(heights), ground)
		_path_profiles.append({"points": points, "heights": heights})


func _smoothed(source: PackedFloat32Array) -> PackedFloat32Array:
	var current := source.duplicate()
	for pass_index in PATH_SMOOTH_PASSES:
		var next := current.duplicate()
		for index in range(1, current.size() - 1):
			next[index] = (current[index - 1] + current[index] * 2.0 \
				+ current[index + 1]) * 0.25
		current = next
	return current


func _pin_ends(heights: PackedFloat32Array,
		ground: PackedFloat32Array) -> PackedFloat32Array:
	var result := heights.duplicate()
	var count := result.size()
	var pin := maxi(1, int(round(PATH_PIN_METERS / PATH_SAMPLE_STEP)))
	for index in mini(pin, count):
		var weight := 1.0 - float(index) / float(pin)
		result[index] = lerp(result[index], ground[index], weight)
		var mirrored := count - 1 - index
		result[mirrored] = lerp(result[mirrored], ground[mirrored], weight)
	return result


func _profile_height(nearest: Dictionary) -> float:
	var profile_index := int(nearest.get("profile", -1))
	if profile_index < 0:
		var point: Vector2 = nearest["point"]
		return _pad_height(point.x, point.y)
	var profile: Dictionary = _path_profiles[profile_index]
	var heights: PackedFloat32Array = profile["heights"]
	var index := clampi(int(nearest["index"]), 0, heights.size() - 2)
	return lerp(heights[index], heights[index + 1], float(nearest["t"]))


func build_mesh() -> ArrayMesh:
	var count := Layout.GRID
	var step := Layout.MAP_SIZE / float(count - 1)
	var half := Layout.MAP_SIZE * 0.5
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	vertices.resize(count * count)
	normals.resize(count * count)
	colors.resize(count * count)
	uvs.resize(count * count)
	for zi in count:
		for xi in count:
			var x := -half + float(xi) * step
			var z := -half + float(zi) * step
			var height := height_at(x, z)
			var index := zi * count + xi
			var dx := height_at(x + step, z) - height_at(x - step, z)
			var dz := height_at(x, z + step) - height_at(x, z - step)
			var slope := Vector2(dx, dz).length() / (2.0 * step)
			vertices[index] = Vector3(x, height, z)
			normals[index] = Vector3(-dx, 2.0 * step, -dz).normalized()
			colors[index] = color_at(x, z, slope)
			uvs[index] = Vector2(float(xi) / float(count - 1),
				float(zi) / float(count - 1))
	var indices := PackedInt32Array()
	indices.resize((count - 1) * (count - 1) * 6)
	var cursor := 0
	for zi in count - 1:
		for xi in count - 1:
			var a := zi * count + xi
			var b := a + 1
			var c := a + count
			var d := c + 1
			indices[cursor] = a
			indices[cursor + 1] = b
			indices[cursor + 2] = c
			indices[cursor + 3] = b
			indices[cursor + 4] = d
			indices[cursor + 5] = c
			cursor += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, ground_material())
	return mesh


func build_collision(mesh: ArrayMesh) -> ConcavePolygonShape3D:
	var shape := mesh.create_trimesh_shape()
	# The player must never fall through a ground face whose winding slipped;
	# back-face colliders make the terrain solid from both sides.
	shape.backface_collision = true
	return shape


func ground_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = "WorldLabGround"
	# Vertex colors carry grass, dirt and rock; culling is disabled so the
	# generated winding can never hide the ground from the player.
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.95
	material.metallic = 0.0
	# A generated noise breaks the flat-shaded look without shipping a texture
	# asset. Triplanar projection avoids stretching on the slopes.
	material.albedo_texture = _ground_detail_texture()
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3(0.22, 0.22, 0.22)
	return material


func _ground_detail_texture() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = Layout.SEED + 91
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.09
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	# The texture multiplies the albedo, so it stays close to 1: it must break
	# the flat shading, not darken the ground.
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.78, 0.78, 0.78))
	ramp.set_color(1, Color(1.06, 1.06, 1.06))
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.color_ramp = ramp
	texture.noise = noise
	return texture


func color_at(x: float, z: float, slope: float) -> Color:
	var variation := _detail_noise.get_noise_2d(x * 1.7, z * 1.7) * 0.5 + 0.5
	var mottle := _detail_noise.get_noise_2d(x * 7.0, z * 7.0) * 0.5 + 0.5
	var grass := Color(0.24, 0.35, 0.15).lerp(Color(0.35, 0.45, 0.22), variation)
	var rock := Color(0.40, 0.40, 0.38).lerp(Color(0.52, 0.51, 0.48), variation)
	var dirt := Color(0.42, 0.33, 0.22).lerp(Color(0.52, 0.42, 0.28), variation)
	var color := grass
	var rocky_distance := Vector2(x, z).distance_to(Layout.ROCKY)
	var rocky_weight := clampf(1.0 - rocky_distance / 34.0, 0.0, 1.0) * 0.55
	color = color.lerp(rock, maxf(rocky_weight, smoothstep(0.42, 0.85, slope)))
	var path_distance := float(nearest_path(x, z)["distance"])
	var path_weight := 1.0 - smoothstep(Layout.PATH_HALF_WIDTH * 0.55,
		Layout.PATH_HALF_WIDTH, path_distance)
	color = color.lerp(dirt, minf(1.0, path_weight * 1.35))
	var clearing_distance := Vector2(x, z).distance_to(Layout.CLEARING)
	var clearing_weight := clampf(1.0 - clearing_distance / 26.0, 0.0, 1.0) * 0.22
	color = color.lerp(Color(0.32, 0.42, 0.20), clearing_weight)
	color = color * lerp(0.88, 1.10, mottle)
	# Vertex colours feed the albedo in linear space, so authored sRGB values
	# must be converted or the grass renders washed out.
	return color.srgb_to_linear()


# Pads are applied in order, each one pulling the surface toward its own
# target. The later pad wins inside its flat core, so the refuge stays level
# even where it overlaps the clearing, and the rocky rises spread their slope
# over almost the whole radius instead of forming a cliff at the rim.
func _pad_height(x: float, z: float) -> float:
	var height := _raw_height(x, z)
	for pad: Dictionary in _pads:
		var center: Vector2 = pad["center"]
		var radius := float(pad["radius"])
		var distance := Vector2(x, z).distance_to(center)
		if distance >= radius:
			continue
		var core := clampf(float(pad["core"]), 0.05, 0.95)
		var weight := 1.0 - smoothstep(radius * core, radius, distance)
		height = lerp(height, float(pad["target"]), weight)
	return height


func _raw_height(x: float, z: float) -> float:
	var height := _height_noise.get_noise_2d(x, z) * 11.0
	height += _detail_noise.get_noise_2d(x, z) * 1.4
	var ridge_x := clampf(1.0 - absf((x - 168.0) / 86.0), 0.0, 1.0)
	var ridge_z := clampf(1.0 - absf((z - 78.0) / 190.0), 0.0, 1.0)
	height += ridge_x * ridge_z * 18.0
	var hill_x := x - 20.0
	var hill_z := z + 120.0
	height += 6.0 * exp(-(hill_x * hill_x + hill_z * hill_z) / (2.0 * 58.0 * 58.0))
	return height + _height_offset
