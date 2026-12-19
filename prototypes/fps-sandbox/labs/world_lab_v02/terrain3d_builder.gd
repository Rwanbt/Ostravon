extends RefCounted

# Builds a real Terrain3D terrain from the V0.1 heightfield. The heightfield
# stays the single source of truth: the map is resampled from
# world_lab_terrain.gd, never redrawn by hand, so V0.1 and V0.2 share the same
# relief and can be compared.
#
# Coordinate contract: the map stays centred on the origin (-256..256), so a
# placement keeps the coordinates used by V0.1 and by the manifest. Regions are
# aligned to region_size, hence the import origin sits at -256 and the 512 m map
# covers exactly four 256 m regions.

const Layout = preload("res://labs/world_lab/world_lab_layout.gd")
const V1Terrain = preload("res://labs/world_lab/world_lab_terrain.gd")

const ORIGIN := Vector3(-256.0, 0.0, -256.0)
const REGION_SIZE := 256
const VERTEX_SPACING := 1.0
const PIXELS := 512
const DATA_DIR := "res://labs/world_lab_v02/terrain3d_data"

const GRASS_ID := 0
const DIRT_ID := 1
const ROCK_ID := 2
const COLLISION_FULL_GAME := 3

# VS01 terrain palette: mossy leaf litter, dark wet earth, lichen-covered rock.
# Ids stay 0/1/2 so V0.5, V0.4.1, sandbox and network scenes remain compatible.
const TEXTURE_DIR := "res://assets/environment/vs01/terrain/"
const TEXTURES: Array[Dictionary] = [
	{"name": "forest_floor", "file": "forest_floor", "roughness": 0.92, "uv_scale": 0.24},
	{"name": "wet_earth", "file": "wet_earth", "roughness": 0.88, "uv_scale": 0.30},
	{"name": "rock", "file": "rock", "roughness": 0.82, "uv_scale": 0.22},
]
# The hidden pumping station sits west of the trail in a muddy forest clearing
# kept clear of every harvestable edge pine. World = spawn (0, 12) + rel (-12, 23.5).
const INDUSTRIAL_CENTER := Vector2(-12.0, 35.5)
const INDUSTRIAL_YARD_RADIUS := 9.0
const APPROACH_POINTS: Array[Vector2] = [
	Vector2(7.0, 19.0), Vector2(1.5, 24.5), Vector2(-4.0, 28.5), Vector2(-10.0, 31.3)]

var _heightfield := V1Terrain.new()
# Bound to the live Terrain3D data once the node is in the tree: placements are
# then anchored on the rendered surface, not on the analytic heightfield.
var _data: Variant = null


func bind(node: Node3D) -> void:
	_data = node.get("data")


func height_at(world_x: float, world_z: float) -> float:
	if _data != null:
		var height: Variant = _data.call("get_height", Vector3(world_x, 0.0, world_z))
		if not is_nan(float(height)):
			return float(height)
	return _heightfield.height_at(world_x, world_z)


func create_node() -> Node3D:
	var terrain: Variant = ClassDB.instantiate("Terrain3D")
	var node := terrain as Node3D
	node.name = "Terrain3D"
	node.set("region_size", REGION_SIZE)
	node.set("vertex_spacing", VERTEX_SPACING)
	node.set("collision_mode", COLLISION_FULL_GAME)
	node.set("cast_shadows", true)
	node.set("data_directory", DATA_DIR)
	return node


# The node only creates its data, material and asset list when it enters the
# tree, so import runs after add_child() and one frame.
func import(node: Node3D) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
	node.set("data_directory", DATA_DIR)
	node.call("change_region_size", REGION_SIZE)
	node.set("free_editor_textures", false)
	var data: Variant = node.get("data")
	if data == null:
		return false
	var height: Image = _maps()[0]
	data.call("import_images", [height, null, null], ORIGIN, 0.0, 1.0)
	data.call("calc_height_range", true)
	_paint_controls(data)
	_assign_textures(node)
	return true


# Control maps are painted through the documented setters instead of a raw
# image: the byte layout of the imported RGBA control map is an internal
# detail, and guessing it made every vertex read as the dirt overlay.
func _paint_controls(data: Object) -> void:
	for zi in PIXELS:
		for xi in PIXELS:
			var layout_x := ORIGIN.x + float(xi)
			var layout_z := ORIGIN.z + float(zi)
			var weights := _weights_at(layout_x, layout_z)
			var blend := maxf(weights.x, weights.y)
			if blend <= 0.04:
				continue
			var overlay := ROCK_ID if weights.y >= weights.x else DIRT_ID
			var position := Vector3(layout_x, 0.0, layout_z)
			data.call("set_control_base_id", position, GRASS_ID)
			data.call("set_control_overlay_id", position, overlay)
			data.call("set_control_blend", position, blend)


func save(node: Node3D) -> Error:
	var data: Variant = node.get("data")
	var error: Variant = data.call("save_directory", DATA_DIR)
	return error if error is int else OK


# Terrain3D import expects exactly three maps: height, control, color. Height is
# in metres (RF), control carries the two texture ids and their blend.
func _maps() -> Array[Image]:
	var height := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RF)
	for zi in PIXELS:
		for xi in PIXELS:
			var layout_x := ORIGIN.x + float(xi) * VERTEX_SPACING
			var layout_z := ORIGIN.z + float(zi) * VERTEX_SPACING
			height.set_pixel(xi, zi, Color(_heightfield.height_at(layout_x, layout_z),
				0.0, 0.0))
	return [height]


# Wet earth follows the narrow meandering tread, the industrial approach and
# irregular forest hollows. Rock takes over on slopes, outcrops and the rocky
# sector. X = wet earth blend, Y = rock blend.
func _weights_at(layout_x: float, layout_z: float) -> Vector2:
	var point := Vector2(layout_x, layout_z)
	var slope := _heightfield.slope_at(layout_x, layout_z)
	var path_distance := float(_heightfield.nearest_path(layout_x, layout_z)["distance"])
	var broad := _noise2(layout_x * 0.065, layout_z * 0.065, 17)
	var fine := _noise2(layout_x * 0.23, layout_z * 0.23, 41)
	var wet_noise := _noise2(layout_x * 0.095 + 3.1, layout_z * 0.095 - 1.7, 73)
	var rock_noise := _noise2(layout_x * 0.055 - 7.3, layout_z * 0.055 + 2.2, 29)
	# Narrow, slightly meandering tread: 1.0–1.55 m wide instead of the old 3.3 m core.
	var half := 0.50 + 0.28 * broad
	var dirt := 1.0 - smoothstep(half, half + 0.75 + 0.45 * fine, path_distance)
	# Worn approach from the main trail to the hidden pumping station.
	var approach_distance := INF
	var previous: Vector2 = APPROACH_POINTS[0]
	for index in range(1, APPROACH_POINTS.size()):
		var current: Vector2 = APPROACH_POINTS[index]
		approach_distance = minf(approach_distance,
			point.distance_to(Geometry2D.get_closest_point_to_segment(point, previous, current)))
		previous = current
	dirt = maxf(dirt, 1.0 - smoothstep(0.30, 1.15 + 0.35 * fine, approach_distance))
	# Muddy clearing around the industrial ruin, broken up by noise.
	var yard_distance := point.distance_to(INDUSTRIAL_CENTER)
	var yard := 1.0 - smoothstep(INDUSTRIAL_YARD_RADIUS - 2.5 + broad * 2.0,
		INDUSTRIAL_YARD_RADIUS + 2.0 + broad * 2.0, yard_distance)
	var yard_mud := yard * (0.62 + 0.30 * fine + 0.20 * wet_noise)
	dirt = maxf(dirt, clampf(yard_mud, 0.0, 0.95))
	# Wet hollows in flatter ground.
	var wet_patch := smoothstep(0.62, 0.78, wet_noise) * smoothstep(0.32, 0.08, slope)
	dirt = maxf(dirt, wet_patch * 0.72)
	# Lichen rock on slopes, plus organic outcrops and the historic rocky sector.
	var rock := smoothstep(0.25, 0.56, slope + (rock_noise - 0.5) * 0.12)
	var outcrop := smoothstep(0.68, 0.82, rock_noise) * 0.70
	rock = maxf(rock, outcrop)
	var rocky_distance := point.distance_to(Layout.ROCKY)
	rock = maxf(rock, clampf(1.0 - rocky_distance / 30.0, 0.0, 1.0) * 0.85)
	rock *= smoothstep(0.0, 0.5, 1.0 - dirt) * (1.0 - yard)
	return Vector2(clampf(dirt, 0.0, 1.0), clampf(rock, 0.0, 1.0))


func _noise2(x: float, z: float, seed_value: int) -> float:
	var x0 := floori(x)
	var z0 := floori(z)
	var fx := x - float(x0)
	var fz := z - float(z0)
	var u := fx * fx * (3.0 - 2.0 * fx)
	var v := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(x0, z0, seed_value)
	var b := _hash2(x0 + 1, z0, seed_value)
	var c := _hash2(x0, z0 + 1, seed_value)
	var d := _hash2(x0 + 1, z0 + 1, seed_value)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


func _hash2(x: int, z: int, seed_value: int) -> float:
	var value: int = x * 374761393 + z * 668265263 + seed_value * 1442695041
	value = (value ^ (value >> 13)) * 1274126177
	value = value ^ (value >> 16)
	return float(value & 0xFFFF) / 65535.0


func _assign_textures(node: Node3D) -> void:
	var assets: Variant = node.get("assets")
	for index in TEXTURES.size():
		var definition: Dictionary = TEXTURES[index]
		var file := str(definition["file"])
		var asset: Variant = ClassDB.instantiate("Terrain3DTextureAsset")
		asset.call("set_asset_name", str(definition["name"]))
		asset.call("set_albedo_texture", load(TEXTURE_DIR + file + "_albedo.jpg"))
		asset.call("set_normal_texture", load(TEXTURE_DIR + file + "_normal.jpg"))
		asset.call("set_roughness", float(definition["roughness"]))
		asset.call("set_ao_strength", 1.0)
		asset.call("set_uv_scale", float(definition["uv_scale"]))
		assets.call("set_texture_asset", index, asset)
	assets.call("update_texture_list")
