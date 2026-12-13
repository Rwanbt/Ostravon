extends RefCounted
## Local visual review only. All material assignments are per-instance and reversible.
const REVIEW := "res://.godot/material-compressed-review/run04-final18"
const MANIFEST_SHA := "02cb89d3c3cae9af9ca73ee4883cc8d090a1456faeab932c6b6cb5a02d5b7e53"
const EXPORT_EVIDENCE := "res://docs/material-evidence/final18-compressed-export-rtx3060.json"
const EXPORT_SHA := "1d12f1d4be7b551738acc26fc696160c8bb8fe028068f71b1897da38d158edfb"
const ARENA_EVIDENCE := "res://docs/material-evidence/final18-arena-geometry-rtx3060.json"
const ARENA_EVIDENCE_SHA := "6625905c7859af5116334246a7b22c1eb067cac8f94d9f737627555248599a26"
const ARENA_SCENE := "res://labs/arena_lab/arena_lab.tscn"
const PAD_SCENE := "res://labs/arena_lab/arena_jump_pad.tscn"
const IDS := ["asphalt_road", "concrete_rough", "concrete_smooth", "steel_plate", "wood_oak", "aluminum_painted"]
const MAPS := ["albedo.png", "normal.png", "orm.png"]
var _saved: Array[Dictionary] = []
var _report := {"enabled":false, "error":"", "mapped_surface_count":0, "material_count":0,
	"manifest_sha256":MANIFEST_SHA, "surfaces":[], "textures":[]}


func report() -> Dictionary:
	return _report.duplicate(true)


func reject(message: String) -> bool:
	_report["error"] = message
	return false


static func _read_pinned(path: String, digest: String) -> Dictionary:
	if FileAccess.get_sha256(path) != digest:
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


static func local_allowed(arena: Node3D) -> bool:
	if arena == null or Engine.is_editor_hint() or OS.has_feature("dedicated_server") or not OS.has_feature("editor"):
		return false
	for arg: String in OS.get_cmdline_user_args():
		if arg in ["--server", "--join", "--probe"] or arg.begins_with("--join=") or arg.begins_with("--probe="):
			return false
	if arena.is_inside_tree():
		var peer := arena.multiplayer.multiplayer_peer
		if peer != null and not peer is OfflineMultiplayerPeer:
			return false
	return true


func enable(arena: Node3D) -> bool:
	if not local_allowed(arena):
		return reject("Candidate review requires a local editor build, outside multiplayer/server mode.")
	if not _saved.is_empty():
		return true if _saved[0]["arena"] == arena else reject("Review already active on another arena.")
	var manifest := _read_pinned(REVIEW + "/review_manifest.json", MANIFEST_SHA)
	var exported := _read_pinned(EXPORT_EVIDENCE, EXPORT_SHA)
	var geometry := _read_pinned(ARENA_EVIDENCE, ARENA_EVIDENCE_SHA)
	if manifest.is_empty() or exported.is_empty() or geometry.is_empty() or exported.get("selection") != manifest:
		return reject("Final run04 selection or versioned evidence missing/changed.")
	var run: Dictionary = geometry["runs"][0]
	if run["mode"] != "compressed" or run["manifest_sha256"] != MANIFEST_SHA \
			or FileAccess.get_sha256(ARENA_SCENE) != run["scene_sha256"] \
			or FileAccess.get_sha256(PAD_SCENE) != run["pad_sha256"]:
		return reject("Authored arena or reviewed geometry identity changed.")
	var selected := {}
	for entry: Dictionary in manifest["materials"]:
		selected[entry["id"]] = entry
	var imports := {}
	for artifact: Dictionary in exported["imports"]:
		imports[artifact["path"]] = artifact
	var pending: Array[Dictionary] = []
	var surfaces: Array[Dictionary] = []
	var required := {}
	var seen := {}
	# Preflight the complete reviewed set (including all untouched markings).
	for row: Dictionary in run["surfaces"]:
		var path: String = row["node"].trim_prefix("./").replace("/./", "/")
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
		if original == null or original.resource_path.get_slice("::", 1) != row["authored_material"]:
			return reject("Authored surface material changed: " + path)
		if row["preserved"]:
			continue
		var id: String = row["candidate"]
		if id not in IDS or not selected.has(id) or row["revision"] != selected[id]["revision"] \
				or row["tile_meters"] != selected[id]["tile_meters"]:
			return reject("Surface candidate differs from reviewed selection: " + path)
		required[id] = true
		pending.append({"arena":arena, "node":node, "property":property, "original":node.get(property), "candidate":id})
		surfaces.append({"node":path, "candidate":id, "revision":row["revision"], "tile_meters":row["tile_meters"]})
	if pending.size() != 34 or required.size() != 6 or seen.size() != 56:
		return reject("Incomplete reviewed surface set.")
	var materials := {}
	var textures: Array[Dictionary] = []
	for id: String in IDS:
		var material := _load_material(selected[id], imports, textures)
		if material == null:
			return false
		materials[id] = material
	# No await, no tree mutation: commit only after every surface and texture passed.
	for item: Dictionary in pending:
		item["node"].set(item["property"], materials[item["candidate"]])
	_saved = pending
	_report = {"enabled":true, "error":"", "mapped_surface_count":pending.size(),
		"material_count":materials.size(), "manifest_sha256":MANIFEST_SHA,
		"surfaces":surfaces, "textures":textures, "preserved_surface_count":22}
	return true


func _load_material(entry: Dictionary, imports: Dictionary, textures: Array[Dictionary]) -> ORMMaterial3D:
	var id: String = entry["id"]
	var maps := {}
	for key: String in MAPS:
		var suffix := ".s3tc.ctex" if key == "normal.png" else ".bptc.ctex"
		var artifact := ""
		for path: String in entry["maps"][key]["expected_import_files"]:
			if path.ends_with(suffix):
				artifact = path
		if artifact.is_empty() or not imports.has(artifact):
			reject("Missing desktop import evidence: " + id + "/" + key)
			return null
		var evidence: Dictionary = imports[artifact]
		var path := REVIEW + "/" + artifact.trim_prefix("res://")
		if FileAccess.get_sha256(path) != evidence["sha256"]:
			reject("Compressed artifact digest mismatch: " + id + "/" + key)
			return null
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() != int(evidence["bytes"]):
			reject("Compressed artifact length mismatch: " + id + "/" + key)
			return null
		file.close()
		var texture := CompressedTexture2D.new()
		if texture.load(path) != OK or FileAccess.get_sha256(path) != evidence["sha256"]:
			reject("Compressed artifact load failed: " + id + "/" + key)
			return null
		var expected: Array = entry["runtime_size"]
		if texture.get_size() != Vector2(float(expected[0]), float(expected[1])):
			reject("Compressed artifact dimensions mismatch: " + id + "/" + key)
			return null
		maps[key] = texture
		textures.append({"id":id, "map":key, "sha256":evidence["sha256"], "bytes":int(evidence["bytes"])})
	var tile: Array = entry["tile_meters"]
	var material := ORMMaterial3D.new()
	material.albedo_texture = maps["albedo.png"]
	material.normal_texture = maps["normal.png"]
	material.orm_texture = maps["orm.png"]
	material.normal_enabled = true
	material.ao_enabled = true
	material.roughness = 1.0
	material.metallic = 1.0
	material.uv1_scale = Vector3.ONE / float(tile[0])
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


func disable() -> bool:
	for item: Dictionary in _saved:
		if is_instance_valid(item["node"]):
			item["node"].set(item["property"], item["original"])
	_saved.clear()
	_report = {"enabled":false, "error":"", "mapped_surface_count":0, "material_count":0,
		"manifest_sha256":MANIFEST_SHA, "surfaces":[], "textures":[]}
	return true
