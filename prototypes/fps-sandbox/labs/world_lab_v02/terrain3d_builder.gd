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

const TEXTURE_DIR := "res://assets/environment/terrain/"
const TEXTURES: Array[Dictionary] = [
	{"name": "grass", "file": "grass", "roughness": 0.94, "uv_scale": 0.18},
	{"name": "dirt", "file": "dirt", "roughness": 0.97, "uv_scale": 0.22},
	{"name": "rock", "file": "rock", "roughness": 0.86, "uv_scale": 0.26},
]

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


# Dirt follows the trails, rock takes over on slopes and in the rocky sector.
func _weights_at(layout_x: float, layout_z: float) -> Vector2:
	var slope := _heightfield.slope_at(layout_x, layout_z)
	var path_distance := float(_heightfield.nearest_path(layout_x, layout_z)["distance"])
	var dirt := 1.0 - smoothstep(Layout.PATH_HALF_WIDTH * 0.75,
		Layout.PATH_HALF_WIDTH * 3.2, path_distance)
	var rock := smoothstep(0.26, 0.62, slope)
	var rocky_distance := Vector2(layout_x, layout_z).distance_to(Layout.ROCKY)
	rock = maxf(rock, clampf(1.0 - rocky_distance / 30.0, 0.0, 1.0) * 0.85)
	return Vector2(dirt, rock)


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
