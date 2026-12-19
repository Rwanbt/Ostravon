extends RefCounted

## Single owner of the Jalon A valley manifest and the dedicated Terrain3D
## region set. The terrain is imported once from Ostravon_2048_0_400.r16 into
## res://world/valley/terrain3d_data (see tools/valley/import_valley_terrain.gd).

const MANIFEST_PATH := "res://world/valley/valley_manifest.json"
const DATA_DIR := "res://world/valley/terrain3d_data"
const REGION_SIZE := 512
const VERTEX_SPACING := 1.0
const COLLISION_FULL_GAME := 3
const TEXTURE_DIR := "res://assets/environment/vs01/terrain/"
const TEXTURES: Array[Dictionary] = [
	{"name": "forest_floor", "file": "forest_floor", "roughness": 0.92, "uv_scale": 0.24},
	{"name": "wet_earth", "file": "wet_earth", "roughness": 0.88, "uv_scale": 0.30},
	{"name": "rock", "file": "rock", "roughness": 0.82, "uv_scale": 0.22},
]


static func load_manifest() -> Dictionary:
	var text := FileAccess.get_file_as_string(MANIFEST_PATH)
	if text.is_empty():
		push_error("Valley manifest missing: %s" % MANIFEST_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("Valley manifest is not a JSON object")
		return {}
	return parsed


static func vec3(raw: Variant) -> Vector3:
	if not raw is Array or (raw as Array).size() < 3:
		return Vector3.ZERO
	var values: Array = raw
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func vec2(raw: Variant) -> Vector2:
	if not raw is Array or (raw as Array).size() < 2:
		return Vector2.ZERO
	var values: Array = raw
	return Vector2(float(values[0]), float(values[1]))


static func create_terrain() -> Node3D:
	var terrain: Variant = ClassDB.instantiate("Terrain3D")
	var node := terrain as Node3D
	if node == null:
		push_error("Terrain3D class is unavailable")
		return null
	node.name = "Terrain3D"
	node.set("region_size", REGION_SIZE)
	node.set("vertex_spacing", VERTEX_SPACING)
	node.set("collision_mode", COLLISION_FULL_GAME)
	node.set("cast_shadows", true)
	node.set("data_directory", DATA_DIR)
	node.set("free_editor_textures", false)
	return node


# The material/assets objects exist once the Terrain3D node entered the tree.
# Textures are assigned from the shared VS01 terrain palette so the valley
# region set reuses existing PBR maps instead of duplicating them.
static func assign_textures(node: Node3D) -> void:
	var assets: Variant = node.get("assets")
	if assets == null:
		push_error("Valley Terrain3D assets unavailable")
		return
	for index in range(TEXTURES.size()):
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


# Runtime ground height from the rendered Terrain3D data (not from a separate
# analytic field) so every placement sits on the reloaded regions.
static func height_at(terrain_data: Object, x: float, z: float) -> float:
	if terrain_data == null:
		return 0.0
	var value: float = float(terrain_data.call("get_height", Vector3(x, 0.0, z)))
	return value if is_finite(value) else 0.0
