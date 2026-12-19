extends SceneTree

## Imports the raw Jalon A heightfield (Ostravon_2048_0_400.r16) into a
## dedicated Terrain3D region set: 2048 x 2048 pixels, uint16 little endian,
## 0-400 m, scale 1, offset 0, vertex spacing 1 m, 512 m regions, origin
## (-1024, 0, -1024). No normalisation on extremes, north stays -Z.
##
## Run: godot --headless --path <project> --script res://tools/valley/import_valley_terrain.gd

const R16_PATH := "res://world/valley/source/Ostravon_2048_0_400.r16"
const LAYOUT_PATH := "res://world/valley/source/layout.json"
const DATA_DIR := "res://world/valley/terrain3d_data"
const REPORT_PATH := "res://world/valley/source/terrain_import_report.json"
const PIXELS := 2048
const REGION_SIZE := 512
const VERTEX_SPACING := 1.0
const HEIGHT_SCALE := 400.0 / 65535.0
const ORIGIN := Vector3(-1024.0, 0.0, -1024.0)
const TEXTURE_DIR := "res://assets/environment/vs01/terrain/"
const GRASS_ID := 0
const DIRT_ID := 1
const ROCK_ID := 2
const ROCK_SLOPE := 0.62
const TEXTURES: Array[Dictionary] = [
	{"name": "forest_floor", "file": "forest_floor", "roughness": 0.92, "uv_scale": 0.24},
	{"name": "wet_earth", "file": "wet_earth", "roughness": 0.88, "uv_scale": 0.30},
	{"name": "rock", "file": "rock", "roughness": 0.82, "uv_scale": 0.22},
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var raw := FileAccess.get_file_as_bytes(R16_PATH)
	if raw.size() != PIXELS * PIXELS * 2:
		push_error("Unexpected r16 size: %d" % raw.size())
		quit(1)
		return
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	if layout.is_empty():
		push_error("Cannot parse layout.json")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
	var terrain: Variant = ClassDB.instantiate("Terrain3D")
	var node := terrain as Node3D
	node.name = "Terrain3D"
	node.set("region_size", REGION_SIZE)
	node.set("vertex_spacing", VERTEX_SPACING)
	node.set("collision_mode", 3)
	node.set("cast_shadows", true)
	node.set("data_directory", DATA_DIR)
	root.add_child(node)
	await process_frame
	await process_frame
	var data: Variant = node.get("data")
	if data == null:
		push_error("Terrain3D data unavailable")
		quit(1)
		return
	data.call("change_region_size", REGION_SIZE)
	node.set("free_editor_textures", false)
	var height := _height_image(raw)
	var imported: Variant = data.call("import_images", [height, null, null], ORIGIN, 0.0, 1.0)
	print("import_images -> ", imported)
	data.call("calc_height_range", true)
	_paint_control_map(data)
	_assign_textures(node)
	await process_frame
	var saved: Variant = data.call("save_directory", DATA_DIR)
	print("save_directory -> ", saved)
	await process_frame
	# Reload check in a second node reading only from the saved directory.
	var report := _reload_report(layout)
	report["import_images"] = str(imported)
	report["save_directory"] = str(saved)
	report["region_size"] = REGION_SIZE
	report["vertex_spacing"] = VERTEX_SPACING
	report["origin"] = [ORIGIN.x, ORIGIN.z]
	report["expected_height_min"] = _raw_min(raw) * HEIGHT_SCALE
	report["expected_height_max"] = _raw_max(raw) * HEIGHT_SCALE
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	node.queue_free()
	await process_frame
	print("VALLEY_TERRAIN_IMPORT ", JSON.stringify(report))
	quit(0)


func _height_image(raw: PackedByteArray) -> Image:
	var image := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RF)
	for z in range(PIXELS):
		for x in range(PIXELS):
			var offset := 2 * (z * PIXELS + x)
			var value := raw[offset] | (raw[offset + 1] << 8)
			image.set_pixel(x, z, Color(float(value) * HEIGHT_SCALE, 0.0, 0.0))
	return image


func _raw_min(raw: PackedByteArray) -> int:
	var minimum := 65535
	for index in range(0, raw.size(), 2):
		var value := raw[index] | (raw[index + 1] << 8)
		minimum = mini(minimum, value)
	return minimum


func _raw_max(raw: PackedByteArray) -> int:
	var maximum := 0
	for index in range(0, raw.size(), 2):
		var value := raw[index] | (raw[index + 1] << 8)
		maximum = maxi(maximum, value)
	return maximum


# Sparse control painting along the three expedition roads, the sites and the
# river banks: wet earth on worn ground, lichen rock on the steepest river
# valley banks. Only touched vertices are written, so the 4 M-pixel map stays
# cheap to author.
func _paint_control_map(data: Variant) -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	if layout.is_empty():
		return
	var heights := {}
	var roads: Dictionary = layout.get("roads", {})
	for key: String in ["vallon_scierie", "scierie_refuge", "vallon_refuge"]:
		var road: Dictionary = roads.get(key, {})
		for segment_index in range(road.get("xyz", []).size() - 1):
			var a: Array = road["xyz"][segment_index]
			var b: Array = road["xyz"][segment_index + 1]
			var length := Vector2(float(b[0]) - float(a[0]), float(b[2]) - float(a[2])).length()
			var steps := int(length / 1.25)
			for step in range(steps + 1):
				var t := float(step) / maxf(1.0, float(steps))
				var x := lerpf(float(a[0]), float(b[0]), t)
				var z := lerpf(float(a[2]), float(b[2]), t)
				for radius in [0.0, 1.5, 3.0, 4.5]:
					for k in range(6 if radius > 0.0 else 1):
						var angle := TAU * float(k) / 6.0
						var px := roundf(x + cos(angle) * radius)
						var pz := roundf(z + sin(angle) * radius)
						heights[Vector2i(int(px), int(pz))] = 1
	var sites: Dictionary = layout.get("sites", {})
	for key: String in ["Vallon", "Scierie", "Refuge"]:
		var site: Array = sites.get(key, [])
		if site.is_empty():
			continue
		for dx in range(-16, 17, 2):
			for dz in range(-16, 17, 2):
				if dx * dx + dz * dz <= 16 * 16:
					heights[Vector2i(int(site[0]) + dx, int(site[2]) + dz)] = 1
	var river_step := 1
	for entry: Array in layout.get("river_xyz", []):
		var t: float = float(entry[2])
		if t < 140.0 or t > 640.0:
			continue
		for dx in range(-12, 13, 2):
			heights[Vector2i(int(round(float(entry[0]))) + dx, int(round(t)))] = river_step
	for key: Vector2i in heights:
		var position := Vector3(float(key.x), 0.0, float(key.y))
		var value: float = float(data.call("get_height", position))
		var height := value if not is_nan(value) else 0.0
		var hx: float = float(data.call("get_height", Vector3(position.x + 1.0, 0.0, position.z)))
		var hz: float = float(data.call("get_height", Vector3(position.x, 0.0, position.z + 1.0)))
		var slope := 0.0
		if not is_nan(hx) and not is_nan(hz):
			slope = Vector2(hx - height, hz - height).length()
		if key.x == 0 and key.y == 0:
			continue
		var river := _near_river(layout, position.x, position.z)
		data.call("set_control_base_id", position, GRASS_ID)
		if river and slope > ROCK_SLOPE * 0.5:
			data.call("set_control_overlay_id", position, ROCK_ID)
			data.call("set_control_blend", position, clampf((slope - 0.3) * 1.2, 0.0, 0.8))
		elif river:
			data.call("set_control_overlay_id", position, DIRT_ID)
			data.call("set_control_blend", position, 0.45)
		else:
			data.call("set_control_overlay_id", position, DIRT_ID)
			data.call("set_control_blend", position, 0.72 + 0.2 * clampf(slope, 0.0, 1.0))


func _near_river(layout: Dictionary, x: float, z: float) -> bool:
	for entry: Array in layout.get("river_xyz", []):
		if absf(float(entry[2]) - z) <= 2.0 and absf(float(entry[0]) - x) <= 12.0:
			return true
	return false


func _assign_textures(node: Variant) -> void:
	var assets: Variant = node.get("assets")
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


func _reload_report(layout: Dictionary) -> Dictionary:
	var reloaded: Variant = ClassDB.instantiate("Terrain3D")
	var node := reloaded as Node3D
	node.name = "Terrain3DCheck"
	node.set("region_size", REGION_SIZE)
	node.set("vertex_spacing", VERTEX_SPACING)
	node.set("data_directory", DATA_DIR)
	root.add_child(node)
	var data: Variant = node.get("data")
	var sites: Dictionary = {}
	var max_error := 0.0
	for name: String in layout.get("sites", {}):
		var site: Array = layout["sites"][name]
		var actual := float(data.call("get_height", Vector3(float(site[0]), 0.0, float(site[2]))))
		var error := absf(actual - float(site[1]))
		sites[name] = {"expected": site[1], "actual": snappedf(actual, 0.001),
			"error": snappedf(error, 0.001)}
		if name != "Barrage":
			max_error = maxf(max_error, error)
	var regions: Variant = data.call("get_region_count")
	return {"reloaded_region_count": int(regions), "sites": sites,
		"max_error_non_barrage": snappedf(max_error, 0.001)}
