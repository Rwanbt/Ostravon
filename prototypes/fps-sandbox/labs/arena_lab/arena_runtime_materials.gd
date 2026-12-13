extends RefCounted
## Native resource review, not production promotion. No review-cache dependency.
const MetricBox = preload("res://labs/arena_lab/arena_metric_box_visual.gd")
const ROOT := "res://assets/materials/runtime_candidates/"
const MANIFEST := "res://runtime_manifest.json"
const MANIFEST_SHA := "17b9f3a6518a4a67cf63ad53ce2f591cbdc6934c1696c9283360e6a94d7212fc"
const SELECTION := "02cb89d3c3cae9af9ca73ee4883cc8d090a1456faeab932c6b6cb5a02d5b7e53"
const FEATURE := "material_runtime_review"
const IDS := ["asphalt_road","concrete_rough","concrete_smooth","steel_plate","wood_oak","aluminum_painted"]
const MAPS := ["albedo.png","normal.png","orm.png","depth.png"]
const ARENA := "res://labs/arena_lab/arena_lab.tscn"
const PAD := "res://labs/arena_lab/arena_jump_pad.tscn"
const ARENA_SHA := "e5982175e5d3e11dddb9a762e4410f34a4131bd880840e359a2f5458c3c874a3"
const PAD_SHA := "dfc47fad0f1469317840fb47f41626badec4a1a7dbde6f657ed0ce4208ecd254"
## Grouped verbatim from final18-arena-geometry-rtx3060.json, compressed run:
## evidence SHA 6625905c7859af5116334246a7b22c1eb067cac8f94d9f737627555248599a26.
## [authored subresource identity, candidate ID (empty = preserve), node paths].
const SURFACES := [
	["Asphalt","asphalt_road",["Ground"]],
	["Concrete","concrete_rough",["Perimeter/North","Perimeter/West","Perimeter/South","Perimeter/East","Warehouse/NorthWestWall","Warehouse/NorthEastWall","Warehouse/SouthWestWall","Warehouse/SouthEastWall","Courtyard/NorthLowWall","Courtyard/SouthLowWall","SideLanes/NorthDivider","SideLanes/SouthDivider"]],
	["West","",["Spawns/WestScreen","Spawns/WestReturn","Spawns/WestMark","PvpRoutes/SouthBarricade","PvpRoutes/WestRoofScreen"]],
	["East","",["Spawns/EastScreen","Spawns/EastReturn","Spawns/EastMark","PvpRoutes/NorthBarricade","PvpRoutes/EastRoofScreen"]],
	["Roof","concrete_smooth",["Warehouse/Deck"]],
	["Steel","steel_plate",["Warehouse/WestLintel","Warehouse/NorthRoofRail","Warehouse/WestRamp","Warehouse/EastLintel","Warehouse/SouthRoofRail","Warehouse/EastRamp","Courtyard/NorthContainer","Courtyard/SouthContainer","PvpRoutes/NorthUtilityChest","PvpRoutes/SouthUtilityChest"]],
	["Lane","",["Warehouse/NorthDoorMark","Warehouse/SouthDoorMark","SideLanes/NorthLaneMark","SideLanes/SouthLaneMark"]],
	["Cover","wood_oak",["Courtyard/NorthLoadingCrate","Courtyard/SouthLoadingCrate","SideLanes/NorthCrate","SideLanes/SouthCrate"]],
	["Cover","concrete_rough",["Courtyard/NorthVault","Courtyard/SouthVault"]],
	["Body","aluminum_painted",["PvpRoutes/WestNorthLift/Deck","PvpRoutes/WestSouthLift/Deck","PvpRoutes/EastNorthLift/Deck","PvpRoutes/EastSouthLift/Deck"]],
	["Stripe","",["PvpRoutes/WestNorthLift/FrontStripe","PvpRoutes/WestNorthLift/RearStripe","PvpRoutes/WestSouthLift/FrontStripe","PvpRoutes/WestSouthLift/RearStripe","PvpRoutes/EastNorthLift/FrontStripe","PvpRoutes/EastNorthLift/RearStripe","PvpRoutes/EastSouthLift/FrontStripe","PvpRoutes/EastSouthLift/RearStripe"]]]
var _saved: Array[Dictionary] = []
var _report := {"enabled":false,"error":"","mapped_surface_count":0,"material_count":0,
	"manifest_sha256":MANIFEST_SHA,"surfaces":[],"textures":[],"projection_overrides":[]}


func report() -> Dictionary:
	return _report.duplicate(true)


func reject(message: String) -> bool:
	_report["error"] = message
	return false


static func local_allowed(arena: Node3D) -> bool:
	if arena == null or Engine.is_editor_hint() or OS.has_feature("dedicated_server") \
			or not (OS.has_feature("editor") or OS.has_feature(FEATURE)):
		return false
	for arg: String in OS.get_cmdline_user_args():
		if arg in ["--server","--join","--probe"] or arg.begins_with("--join=") or arg.begins_with("--probe="):
			return false
	if arena.is_inside_tree():
		var peer := arena.multiplayer.multiplayer_peer
		if peer != null and not peer is OfflineMultiplayerPeer:
			return false
	return true


func enable(arena: Node3D) -> bool:
	if not local_allowed(arena):
		return reject("Native material review requires a local editor or material_runtime_review export, without multiplayer.")
	if not _saved.is_empty():
		return true if _saved[0]["arena"] == arena else reject("Native review already active elsewhere.")
	if FileAccess.get_sha256(MANIFEST) != MANIFEST_SHA:
		return reject("Pinned runtime-final18-v3 manifest missing or changed.")
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not manifest is Dictionary or manifest.get("contract") != "runtime-material-library-v1" \
			or manifest.get("selection_sha256") != SELECTION or manifest.get("materials",[]).size() != 18:
		return reject("Unexpected runtime material library.")
	# Text scene sources are absent in some exported packs. In that case the
	# exact live path/type/subresource checks below remain mandatory.
	if (FileAccess.file_exists(ARENA) and FileAccess.get_sha256(ARENA) != ARENA_SHA) \
			or (FileAccess.file_exists(PAD) and FileAccess.get_sha256(PAD) != PAD_SHA):
		return reject("Authored scene differs from reviewed source.")
	var selected := {}
	for entry: Dictionary in manifest["materials"]:
		if entry["id"] in IDS:
			if selected.has(entry["id"]):
				return reject("Duplicate native material ID.")
			selected[entry["id"]] = entry
	if selected.size() != 6:
		return reject("Incomplete native arena material selection.")
	var pending: Array[Dictionary] = []
	var surfaces: Array[Dictionary] = []
	var seen := {}
	var required := {}
	for group: Array in SURFACES:
		var id: String = group[1]
		for path: String in group[2]:
			var node := arena.get_node_or_null(NodePath(path))
			if node == null or seen.has(path):
				return reject("Missing or repeated surface: " + path)
			seen[path] = true
			var original: Material
			var property := ""
			if node is CSGBox3D:
				if node.material_override != null:
					return reject("Unexpected CSG material override: " + path)
				original = node.material
				property = "material"
			elif node is MeshInstance3D and node.mesh != null and node.mesh.get_surface_count() == 1:
				original = node.material_override
				if original == null:
					original = node.get_surface_override_material(0)
				if original == null:
					original = node.mesh.surface_get_material(0)
				property = "material_override"
			else:
				return reject("Unexpected surface type: " + path)
			if original == null or original.resource_path.get_slice("::",1) != group[0]:
				return reject("Authored surface identity changed: " + path)
			if id.is_empty():
				continue
			required[id] = true
			pending.append({"arena":arena,"node":node,"property":property,"original":node.get(property),"candidate":id})
			surfaces.append({"node":path,"candidate":id,"revision":selected[id]["revision"],"tile_meters":selected[id]["tile_meters"]})
	if pending.size() != 34 or required.size() != 6 or seen.size() != 56:
		return reject("Incomplete reviewed surface mapping.")
	var materials := {}
	var textures: Array[Dictionary] = []
	var metric_count := 0
	for id: String in IDS:
		var material := _load_material(selected[id],textures)
		if material == null:
			return false
		materials[id] = material
	# All resources and metric geometry are preflighted before mutation.
	for item: Dictionary in pending:
		var material: ORMMaterial3D = materials[item["candidate"]]
		if not material.uv1_triplanar:
			if not item["node"] is CSGBox3D:
				return reject("Directional material requires a reviewed metric box.")
			var prepared := MetricBox.prepare(item["node"],material)
			if prepared.is_empty():
				return reject("Metric box preflight failed: "+str(item["node"].name))
			item["metric"] = prepared
			metric_count += 1
	if metric_count != 14:
		return reject("Incomplete directional metric geometry.")
	var applied: Array[Dictionary] = []
	for item: Dictionary in pending:
		if item.has("metric"):
			if not MetricBox.apply(item["metric"]):
				for prior: Dictionary in applied:
					_restore_item(prior)
				return reject("Metric box activation failed; rolled back.")
		else:
			item["node"].set(item["property"],materials[item["candidate"]])
		applied.append(item)
	_saved = pending
	_report = {"enabled":true,"error":"","mapped_surface_count":34,"preserved_surface_count":22,
		"material_count":6,"manifest_sha256":MANIFEST_SHA,"selection_sha256":SELECTION,
		"surfaces":surfaces,"textures":textures,"projection_overrides":[],"metric_directional_surfaces":metric_count,
		"qualification":"Metric UV and tangent visual children on 14 directional CSG boxes; original collision retained; depth verified but not sampled."}
	return true


func _load_material(entry: Dictionary, textures: Array[Dictionary]) -> ORMMaterial3D:
	var id: String = entry["id"]
	var folder := ROOT + id + "/"
	var path := folder + "material.tres"
	if entry["material_path"] != path or (FileAccess.file_exists(path) and FileAccess.get_sha256(path) != entry["material_sha256"]):
		reject("Native material path or source digest mismatch: " + id)
		return null
	var material := ResourceLoader.load(path,"ORMMaterial3D") as ORMMaterial3D
	if material == null or material.resource_name != id:
		reject("Missing native ORM resource: " + id)
		return null
	var settings: Dictionary = entry["settings"]
	var scale: Array = settings["uv1_scale"]
	if not material.uv1_scale.is_equal_approx(Vector3(scale[0],scale[1],scale[2])) \
			or not is_equal_approx(material.normal_scale,float(settings["normal_scale"])) \
			or material.normal_enabled != settings["normal_enabled"] or material.ao_enabled != settings["ao_enabled"] \
			or material.heightmap_enabled != settings["heightmap_enabled"] or material.texture_filter != int(settings["texture_filter"]) \
			or material.uv1_triplanar != settings["uv1_triplanar"] or material.uv1_world_triplanar != settings["uv1_world_triplanar"] \
			or material.anisotropy_enabled != settings["anisotropy_enabled"] \
			or (material.anisotropy_enabled and not is_equal_approx(material.anisotropy,float(settings["anisotropy"]))) \
			or material.albedo_color != Color.WHITE:
		reject("Native ORM property mismatch: " + id)
		return null
	var maps := {"albedo.png":material.albedo_texture,"normal.png":material.normal_texture,
		"orm.png":material.orm_texture,"depth.png":ResourceLoader.load(folder+"depth.png","CompressedTexture2D")}
	var dimension := int(entry["runtime_size"][0])
	for key: String in MAPS:
		var texture := maps[key] as CompressedTexture2D
		var row: Dictionary = entry["maps"][key]
		if row["path"] != folder+key or texture == null or texture.resource_path != folder+key \
				or Vector2i(texture.get_size()) != Vector2i(dimension,dimension):
			reject("Native map identity mismatch: " + id + "/" + key)
			return null
		if FileAccess.file_exists(folder+key):
			if not OS.has_feature("editor") or FileAccess.get_sha256(folder+key) != row["sha256"]:
				reject("Unexpected raw map or source digest mismatch: " + id + "/" + key)
				return null
		var img := texture.get_image()
		if img == null or img.is_empty() or not img.has_mipmaps() \
				or img.get_mipmap_count() != (11 if dimension == 2048 else 10) \
				or img.is_compressed() != (key != "depth.png"):
			reject("Native map mip or compression mismatch: " + id + "/" + key)
			return null
		textures.append({"id":id,"map":key,"format":img.get_format(),"bytes":img.get_data().size(),
			"mip_levels":img.get_mipmap_count()+1,"sampled":key != "depth.png","source_sha256":row["sha256"]})
	return material


func _restore_item(item: Dictionary) -> void:
	if item.has("metric"):
		MetricBox.restore(item["metric"])
	elif is_instance_valid(item["node"]):
		item["node"].set(item["property"],item["original"])


func disable() -> bool:
	for item: Dictionary in _saved:
		_restore_item(item)
	_saved.clear()
	_report = {"enabled":false,"error":"","mapped_surface_count":0,"material_count":0,
		"manifest_sha256":MANIFEST_SHA,"surfaces":[],"textures":[],"projection_overrides":[]}
	return true
