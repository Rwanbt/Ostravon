class_name GeneratedPlasterPreview
extends RefCounted
## Editor-only, hash-checked review of staged candidates. Not a production loader.

const ORGANIC_RGB_SHA := "5d2d0483ddc7fbf30e93ada53973f6b41d02770e8857fc1c389854ea2ceb0e00"
const ORGANIC_RGB := {"concrete_smooth": Vector2(2.08, 0.002), "concrete_rough": Vector2(1.23, 0.007), "asphalt_road": Vector2(3.0, 0.008)}
# Family profiles remain strictly identified; no arbitrary manifest can opt in.
const EQUIPMENT_RGB_SHA := "c556bacc2c36bd95fd0466add496adfe140e852478083b847accee23b389c19c"
const TERRAIN_RGB_SHA := "6d06c451bfbdde501d357ccf25b3b846415f3fe5a646bac311cf3c8d1c604ad0"
const EQUIPMENT_RGB := {
	"steel_plate": [0.5, 0.0005, "directional"],
	"steel_corroded": [2.0, 0.003, "organic"],
	"aluminum_painted": [0.5, 0.0005, "organic"],
	"carbon_composite": [0.2, 0.00035, "directional"],
	"technical_polymer": [1.0, 0.0008, "organic"],
	"wood_oak": [1.2, 0.0015, "directional"],
	"leather": [0.35, 0.001, "organic"],
	"fabric_technical": [0.1, 0.00055, "directional"],
}
const TERRAIN_RGB := {
	"soil_dry": [4.0, 0.025, "organic"],
	"rock_natural": [2.38, 0.035, "organic"],
	"sand_dry": [1.5, 0.012, "organic"],
	"grass_ground": [2.51, 0.018, "organic"],
}
const REFINED_RGB_SHA := "45550d78ee7d29a1640caf8170c4118fd1a675feb605330cb2ab2de9f79457a0"
const REFINED_PERCEPTUAL_IDS := ["aluminum_painted", "technical_polymer", "carbon_composite", "fabric_technical", "steel_plate", "wood_oak"]
const REFINED_ALGORITHMS := {
	"refine_rgb_perceptual": "d37d5c727d74bdf85fc366be0e28c12fb7074802d37688355938f0eb38c0853b",
	"refine_rgb_environment": "2fcd646680a91d41740cfc7d66fd18b2275bb7aa9bd54fc7ec343beb07ce7436",
}
const REFINED_SEAM_SHA := "1cc30a34f8325f64203b16516266851c3e4ce8235628fcd2586b2879f6255bd1"
const ARTISTIC_PARENTS := {
	"brick_red": ["reliefmicro_d856c3bc6caa","d856c3bc6caad4b04e93c7b35955c99634b150a53c1974d8de65f48822c9981d"],
	"cobble_stone": ["reliefmicro_1440663d9a35","1440663d9a35076d16d70f3b698cd602597ade4db28d7d551eb9c7418dbae96e"],
	"plaster_aged": ["generated_539e0518ac8d","37b2cde3746754621efd3e8125e63a34f9edf94707c324e12419f814b4070b8a"],
	"carbon_composite": ["refinedrgb_9c4421a887be","9c4421a887be16a7d23fd91014300adb2434874092b3e872a4143fecf9d88adb"],
	"fabric_technical": ["refinedrgb_e91dd70d8359","e91dd70d83599e1fb1837638e9c7b160e512c3bb1d7be39d8aca6e395e5537e6"],
}
const ARTISTIC_MASONRY_SHA := "cd58fca467533cb98c1736c31d3fc38229ecb8d684674d8247bb61a773ee9f6e"
const ARTISTIC_DIRECTIONAL_SHA := "c555af22f97de1da0bdd124da48183306571236e3df0363df46d8b1632be3d61"
const ROOT := "res://assets/materials/source/candidates/plaster_aged"
const RECIPE_SHA := "a7dcb6e4e4b7539f4a070f794712b8d50fa45f687d188cfbd4b91a00eb7565f6"
const STRUCTURED := {
	"brick_red": ["f930c580727fd25b8b42b46ad85c20505cc817c0137b11e8c4501b1330298bf4", "3aec6f20ff04d98a7d590d59b25161aa7f5e597335c0d3257c20263315db1027", "aged_brick_v1", 0.012],
	"cobble_stone": ["a257e4009e25df148c1be82c98acaca7a703b269e4bbaf3f9ac57e3bbb32c0d1", "d423c33383a0a0368f68512e5e84eabe9b88170e16ff498ebd57c44830f49f44", "cobble_v2", 0.018],
}
const NATIVE_2K_RECIPE_SHA := "13d4fa9dba609321cffe19191a6d5444d41b609017f4aad8a4ccf502f053ab4a"
const RELIEF_MICRO_BUILDER_SHA := "fd61b2dcf719608ea4805a0fa2cfbaadf8297f31d1e97fa16ba45eecfdc9545f"
const RELIEF_MICRO_SHA := "31628cd09b2269fab165b16f2c9873cc48ee7fffdef596a6c9fac03dc897fb21"
const RELIEF_RGB_SHA := "d88854607d99b6edb58d9af27748a0c66d9245a98e3baf26fc396ffda7ba8cc2"
const RELIEF_BUILDER_SHA := "16cf6e46a3f23ea04990eccc500d7cfe5eccde7a212c064ea3d832eb59dd315d"
const RELIEF_RECIPE_SHA := "5f3282dadca4a7c8229dad8ec711f11b080e17134d485f807f787d61dc9c7282"
const MICRO_RECIPE_SHA := "c93177f5ac70fcb5c61638a629bfecf68d272a7e7621ccd4ef25a90c1a812fe7"
const SOURCE_ROOT := "res://assets/materials/source/candidates"
const MAPS := ["albedo.png", "normal.png", "orm.png", "depth.png", "height16.png"]
const ORIGINALS := ["original.png", "original.jpg", "original.jpeg", "original.webp"]
const MAX_BYTES := 64 * 1024 * 1024
var last_error := ""
var revision := ""
var source_sha := ""
var material: ORMMaterial3D
var depth: ImageTexture
var relief_depth_image: Image
var material_id := &"plaster_aged"
var has_microdetail := false
var is_relief_study := false
var candidate_manifest_sha := ""
var runtime_size := 1024
var _specular_filtered_orm: ImageTexture
const SPECULAR_MIP := preload("res://labs/material_lab/specular_mip_filter.gd")


static func rgb_profile(id: StringName) -> Array:
	var key := str(id)
	if ORGANIC_RGB.has(key):
		var profile: Vector2 = ORGANIC_RGB[key]
		return [profile.x, profile.y, "organic", ORGANIC_RGB_SHA, "organicrgb_", "organic-original-rgb-v1"]
	if TERRAIN_RGB.has(key):
		return TERRAIN_RGB[key] + [TERRAIN_RGB_SHA, "terrainrgb_", "terrain-original-rgb-v1"]
	if EQUIPMENT_RGB.has(key):
		return EQUIPMENT_RGB[key] + [EQUIPMENT_RGB_SHA, "equipmentrgb_", "equipment-original-rgb-v1"]
	return []


static func supports_review(id: StringName) -> bool:
	return id == &"plaster_aged" or STRUCTURED.has(str(id)) or not rgb_profile(id).is_empty()


static func available(root: String = ROOT) -> PackedStringArray:
	var result := PackedStringArray()
	if not OS.has_feature("editor"):
		return result
	var dir := DirAccess.open(root)
	if dir == null:
		return result
	var pattern := RegEx.create_from_string("^(generated|micro|native2k|relief|reliefrgb|reliefmicro|organicrgb|equipmentrgb|terrainrgb|refinedrgb|artisticrgb)_[0-9a-f]{12}$")
	for name: String in dir.get_directories():
		if pattern.search(name) != null and not dir.is_link(name):
			result.append(name)
	result.sort()
	return result


func load_candidate(name: String, root: String = ROOT, id: StringName = &"plaster_aged") -> Error:
	# Fail closed; do not retain a previous material under a failed revision.
	material = null
	_specular_filtered_orm = null
	depth = null
	relief_depth_image = null
	revision = ""
	source_sha = ""
	last_error = ""
	material_id = &"plaster_aged"
	has_microdetail = false
	is_relief_study = false
	candidate_manifest_sha = ""
	runtime_size = 1024
	var structured := STRUCTURED.has(str(id))
	var family_profile := rgb_profile(id)
	var organic_rgb := not family_profile.is_empty()
	var refined := organic_rgb and name.begins_with("refinedrgb_")
	if id != &"plaster_aged" and not structured and not organic_rgb:
		return _reject("Matériau non pris en charge.")
	var contract: Array = STRUCTURED.get(str(id), [])
	var recipe_sha: String = contract[0] if structured else RECIPE_SHA
	var tile_m := 1.6 if structured else 2.0
	var relief: float = contract[3] if structured else 0.004
	var pattern := "structured" if structured else "organic"
	if organic_rgb:
		tile_m = family_profile[0]
		relief = family_profile[1]
		pattern = family_profile[2]
		recipe_sha = REFINED_RGB_SHA if refined else family_profile[3]
	var maps := MAPS.duplicate()
	if structured:
		maps.append("mask.png")
	if name not in available(root):
		return _reject("Candidat absent ou non autorisé.")
	var path := root.path_join(name)
	var dir := DirAccess.open(path)
	if dir == null or dir.is_link("manifest.json"):
		return _reject("Dossier ou manifeste invalide.")
	var file := FileAccess.open(path.path_join("manifest.json"), FileAccess.READ)
	if file == null or file.get_length() > 262144:
		return _reject("Manifeste absent ou trop volumineux.")
	var manifest_bytes := file.get_buffer(file.get_length())
	var data: Variant = JSON.parse_string(manifest_bytes.get_string_from_utf8())
	if not data is Dictionary:
		return _reject("Manifeste JSON invalide.")
	if name.begins_with("artisticrgb_"):
		return _load_artistic(name,root,id,path,dir,data,manifest_bytes)
	if organic_rgb and not refined and not name.begins_with(family_profile[4]):
		return _reject("Révision organique invalide.")
	if name.begins_with("relief_") or name.begins_with("reliefrgb_") or name.begins_with("reliefmicro_"):
		return _load_relief_study(name, id, path, dir, data, manifest_bytes)
	if organic_rgb and (data.get("contract") != ("family-refined-rgb-v1" if refined else family_profile[5]) or data.get("schema_version") != 1):
		return _reject("Contrat RGB organique invalide.")
	var micro: bool = data.get("schema_version") == 2
	var native_2k: bool = data.get("schema_version") == 3
	var expected_size := 2048 if native_2k else 1024
	if native_2k:
		if not structured or data.get("contract") != "native-structured-2k-v1":
			return _reject("Contrat 2K natif non reconnu.")
		recipe_sha = NATIVE_2K_RECIPE_SHA
	if micro:
		var detail: Variant = data.get("microdetail")
		if not structured or not detail is Dictionary or detail.get("recipe_sha256") != MICRO_RECIPE_SHA \
				or not _number_matches(detail.get("amplitude_m"), 0.0003 if id == &"brick_red" else 0.00045):
			return _reject("Contrat microrelief non reconnu.")
		maps.append("micro_height16.png")
	if data.get("schema_version") != (3 if native_2k else (2 if micro else 1)) or data.get("id") != str(id) \
			or data.get("status") != "candidate" or data.get("pattern") != pattern \
			or data.get("recipe_sha256") != recipe_sha or data.get("provisional_seam_gate") != true \
			or not _pair_matches(data.get("runtime_size"), float(expected_size)) or not _pair_matches(data.get("tile_meters"), tile_m) \
			or not _number_matches(data.get("relief_m"), relief):
		return _reject("Contrat de préparation non reconnu.")
	if structured:
		if data.get("base_manifest_sha256") != contract[1] or data.get("base_recipe") != contract[2]:
			return _reject("Géométrie canonique incompatible.")
	var digest: Variant = data.get("source_sha256")
	var sha_pattern := RegEx.create_from_string("^[0-9a-f]{64}$")
	var expected_name := ""
	if digest is String:
		expected_name = ("native2k_" if native_2k else ("micro_" if micro else "generated_")) + digest.substr(0, 12)
	if organic_rgb:
		var manifest_hash := HashingContext.new()
		manifest_hash.start(HashingContext.HASH_SHA256)
		manifest_hash.update(manifest_bytes)
		expected_name = ("refinedrgb_" if refined else family_profile[4]) + manifest_hash.finish().hex_encode().substr(0, 12)
	if not digest is String or sha_pattern.search(digest) == null or name != expected_name:
		return _reject("Identité de révision invalide.")
	if refined:
		var algorithm := "refine_rgb_perceptual" if str(id) in REFINED_PERCEPTUAL_IDS else "refine_rgb_environment"
		var deps: Variant = data.get("dependency_hashes")
		if data.get("algorithm") != algorithm or not deps is Dictionary or deps.size() != 4 \
				or deps.get("prepare_refined_rgb.py") != REFINED_RGB_SHA or deps.get(algorithm + ".py") != REFINED_ALGORITHMS[algorithm] \
				or deps.get("prepare_generated_plaster.py") != RECIPE_SHA or deps.get("prepare_native_4k.py") != REFINED_SEAM_SHA:
			return _reject("Algorithme de raffinement non reconnu.")
		var parent_name: Variant = data.get("parent_revision")
		if not parent_name is String or RegEx.create_from_string("^" + family_profile[4] + "[0-9a-f]{12}$").search(parent_name) == null:
			return _reject("Parent de raffinement invalide.")
		var parent_path := root.path_join(parent_name).path_join("manifest.json")
		if FileAccess.get_sha256(parent_path) != data.get("parent_manifest_sha256"):
			return _reject("Empreinte du parent invalide.")
		var parent := GeneratedPlasterPreview.new()
		if parent.load_candidate(parent_name, root, id) != OK or parent.source_sha != digest:
			return _reject("Parent de raffinement non vérifié.")
		var parent_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(parent_path))
		if not parent_data is Dictionary or FileAccess.get_sha256(parent_path) != data.get("parent_manifest_sha256") \
				or parent_data.get("origin_declared") != data.get("origin_declared") or parent_data.get("rights_declared") != data.get("rights_declared"):
			return _reject("Provenance du parent incohérente.")
	for field: String in ["origin_declared", "rights_declared"]:
		if not data.get(field) is String or data[field].strip_edges().is_empty():
			return _reject("Provenance manquante.")
	var hashes: Variant = data.get("files")
	if not hashes is Dictionary or hashes.size() != maps.size() + 1:
		return _reject("Liste des cartes invalide.")
	var originals := 0
	for key: String in hashes:
		if key in ORIGINALS:
			originals += 1
			if hashes[key] != digest:
				return _reject("Empreinte source incohérente.")
		elif key not in maps:
			return _reject("Fichier inattendu.")
	if originals != 1 or dir.get_files().size() != maps.size() + 2 or not dir.get_directories().is_empty():
		return _reject("Contenu du dossier inattendu.")
	if structured:
		var base_path := "res://assets/materials/source/%s/manifest.json" % id
		if FileAccess.get_sha256(base_path) != contract[1]:
			return _reject("Manifeste canonique modifié.")
		var base: Variant = JSON.parse_string(FileAccess.get_file_as_string(base_path))
		if not base is Dictionary:
			return _reject("Manifeste canonique invalide.")
		for key: String in ([] if native_2k else ["normal.png", "orm.png", "depth.png"]):
			if key == "normal.png" and micro:
				var base_files: Variant = data.get("base_files")
				if not base_files is Dictionary or base_files.get(key) != base["runtime_files"].get(key):
					return _reject("Normale canonique non reconnue.")
				continue
			if hashes.get(key) != base["runtime_files"].get(key):
				return _reject("Carte de relief modifiée : " + key)
		for key: String in ([] if native_2k else ["height16.png", "mask.png"]):
			if hashes.get(key) != base["source_files"].get(key):
				return _reject("Masque ou hauteur modifié : " + key)
	# Read once, hash the exact bytes that will be decoded (no re-open race).
	var textures: Dictionary[String, ImageTexture] = {}
	for key: String in hashes:
		var expected: Variant = hashes[key]
		if not expected is String or sha_pattern.search(expected) == null or dir.is_link(key):
			return _reject("Empreinte ou lien invalide.")
		var input := FileAccess.open(path.path_join(key), FileAccess.READ)
		if input == null or input.get_length() <= 0 or input.get_length() > MAX_BYTES:
			return _reject("Fichier absent ou taille invalide : " + key)
		var bytes := input.get_buffer(input.get_length())
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(bytes)
		if hash.finish().hex_encode() != expected:
			return _reject("Empreinte incorrecte : " + key)
		if key not in MAPS or key == "height16.png":
			continue
		# Validate PNG dimensions before allocating the decoded image.
		if bytes.size() < 33 or bytes.slice(0, 8).hex_encode() != "89504e470d0a1a0a" \
				or bytes.slice(12, 16).get_string_from_ascii() != "IHDR" \
				or bytes.slice(16, 24).hex_encode() != ("0000080000000800" if native_2k else "0000040000000400") \
				or bytes[24] != 8 or bytes[25] not in [0, 2] \
				or (key != "depth.png" and bytes[25] != 2):
			return _reject("En-tête PNG invalide : " + key)
		var image := Image.new()
		if image.load_png_from_buffer(bytes) != OK or image.get_size() != Vector2i(expected_size, expected_size):
			return _reject("Carte illisible : " + key)
		# Match data-map convention; normal mipmaps are renormalized by Godot.
		if image.generate_mipmaps(key == "normal.png") != OK:
			return _reject("Mipmaps impossibles : " + key)
		textures[key] = ImageTexture.create_from_image(image)
	if textures.size() != 4:
		return _reject("Cartes runtime incomplètes.")
	var result := ORMMaterial3D.new()
	result.resource_name = name
	result.albedo_texture = textures["albedo.png"]
	result.normal_texture = textures["normal.png"]
	result.orm_texture = textures["orm.png"]
	result.normal_enabled = true
	result.ao_enabled = true
	result.roughness = 1.0
	result.metallic = 1.0
	result.uv1_scale = Vector3.ONE / tile_m
	result.uv1_triplanar = pattern == "organic"
	result.uv1_world_triplanar = pattern == "organic"
	if id == &"steel_plate":
		# Horizontal brushed grain; native BRDF uses authored anisotropy.
		result.anisotropy_enabled = true
		result.anisotropy = 0.65
	material = result
	depth = textures["depth.png"]
	revision = name
	source_sha = digest
	material_id = id
	has_microdetail = micro
	runtime_size = expected_size
	return OK



## Albedo-only child of a pinned, independently verified candidate.
## Parent geometry, depth and material settings are inherited unchanged.
func _load_artistic(name: String, root: String, id: StringName, path: String, dir: DirAccess, data: Dictionary, manifest_bytes: PackedByteArray) -> Error:
	var key := str(id)
	if not ARTISTIC_PARENTS.has(key):
		return _reject("Variante artistique inconnue.")
	var pinned: Array = ARTISTIC_PARENTS[key]
	var directional := key in ["carbon_composite","fabric_technical"]
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(manifest_bytes)
	var digest := hash.finish().hex_encode()
	if name != "artisticrgb_" + digest.substr(0,12) or data.get("contract") != "artistic-albedo-rgb-v1" \
			or data.get("schema_version") != 1 or data.get("status") != "candidate" or data.get("id") != key \
			or data.get("parent_revision") != pinned[0] or data.get("parent_manifest_sha256") != pinned[1] \
			or data.get("recipe_sha256") != (ARTISTIC_DIRECTIONAL_SHA if directional else ARTISTIC_MASONRY_SHA) \
			or data.get("provisional_seam_gate") != true:
		return _reject("Contrat artistique invalide.")
	var parent := GeneratedPlasterPreview.new()
	var parent_path := root.path_join(pinned[0]).path_join("manifest.json")
	if FileAccess.get_sha256(parent_path) != pinned[1] or parent.load_candidate(pinned[0],root,id) != OK:
		return _reject("Parent artistique invalide.")
	var parent_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(parent_path))
	if not parent_data is Dictionary or FileAccess.get_sha256(parent_path) != pinned[1]:
		return _reject("Manifeste parent modifié.")
	for field: String in ["source_sha256","origin_declared","rights_declared","tile_meters","relief_m"]:
		if data.get(field) != parent_data.get(field):
			return _reject("Filiation artistique incohérente.")
	if data.get("pattern") != ("directional" if directional else ("organic" if key == "plaster_aged" else "structured")) \
			or not _pair_matches(data.get("runtime_size"),float(parent.runtime_size)):
		return _reject("Profil artistique invalide.")
	var hashes: Variant = data.get("files")
	var original_hashes: Dictionary = parent_data["files"]
	if not hashes is Dictionary or hashes.size() != original_hashes.size() or dir.get_files().size() != hashes.size()+1 or not dir.get_directories().is_empty():
		return _reject("Cartes artistiques incomplètes.")
	var albedo: Image
	for map: String in original_hashes:
		var expected: Variant = hashes.get(map)
		if not expected is String or RegEx.create_from_string("^[0-9a-f]{64}$").search(expected) == null or dir.is_link(map) \
				or (map != "albedo.png" and expected != original_hashes[map]):
			return _reject("Carte artistique incohérente.")
		var file := FileAccess.open(path.path_join(map),FileAccess.READ)
		if file == null or file.get_length() <= 0 or file.get_length() > MAX_BYTES:
			return _reject("Carte artistique absente.")
		var bytes := file.get_buffer(file.get_length())
		hash.start(HashingContext.HASH_SHA256)
		hash.update(bytes)
		if hash.finish().hex_encode() != expected:
			return _reject("Empreinte artistique incorrecte.")
		if map == "albedo.png":
			if bytes.size() < 33 or bytes.slice(0,8).hex_encode() != "89504e470d0a1a0a" or bytes.slice(12,16).get_string_from_ascii() != "IHDR" \
					or bytes.slice(16,24).hex_encode() != ("0000080000000800" if parent.runtime_size == 2048 else "0000040000000400") or bytes[24] != 8 or bytes[25] != 2:
				return _reject("En-tête albédo artistique invalide.")
			albedo = Image.new()
			if albedo.load_png_from_buffer(bytes) != OK or albedo.generate_mipmaps() != OK:
				return _reject("Albédo artistique illisible.")
	if albedo == null:
		return _reject("Albédo artistique absent.")
	material = parent.material.duplicate() as ORMMaterial3D
	material.albedo_texture = ImageTexture.create_from_image(albedo)
	material.resource_name = name
	depth = parent.depth
	relief_depth_image = parent.relief_depth_image
	revision = name
	source_sha = parent.source_sha
	material_id = id
	has_microdetail = parent.has_microdetail
	is_relief_study = parent.is_relief_study
	runtime_size = parent.runtime_size
	candidate_manifest_sha = digest
	return OK


func _load_relief_study(name: String, id: StringName, path: String, dir: DirAccess,
		data: Dictionary, manifest_bytes: PackedByteArray) -> Error:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(manifest_bytes)
	var digest := hash.finish().hex_encode()
	var contract: Array = STRUCTURED.get(str(id), [])
	var micro := name.begins_with("reliefmicro_")
	var rgb := micro or name.begins_with("reliefrgb_")
	var prefix := "reliefmicro_" if micro else ("reliefrgb_" if rgb else "relief_")
	var expected_contract := "structured-relief-rgb-micro-v1" if micro else ("structured-relief-rgb-v1" if rgb else "structured-relief-study-v1")
	if contract.is_empty() or name != prefix + digest.substr(0, 12) \
			or data.get("schema_version") != 1 or data.get("contract") != expected_contract \
			or data.get("status") != "offline_candidate" or data.get("id") != str(id) \
			or data.get("provisional_seam_gate") != true or not _pair_matches(data.get("tile_meters"), 1.6) \
			or not _number_matches(data.get("relief_m"), float(contract[3])) \
			or data.get("base_manifest_sha256") != contract[1] \
			or FileAccess.get_sha256("res://assets/materials/source/%s/manifest.json" % id) != contract[1]:
		return _reject("Contrat de relief local invalide.")
	var tools: Variant = data.get("tool_hashes")
	if not tools is Dictionary or tools.get("build_structured_relief.py") != RELIEF_BUILDER_SHA \
			or tools.get("structured_relief.py") != RELIEF_RECIPE_SHA:
		return _reject("Recette de relief non reconnue.")
	var original_sha := ""
	if rgb:
		var declared: Variant = data.get("source_sha256")
		if tools.get("prepare_relief_source.py") != RELIEF_RGB_SHA or not declared is String \
				or RegEx.create_from_string("^[0-9a-f]{64}$").search(declared) == null:
			return _reject("Recette ou empreinte RGB invalide.")
		for field: String in ["origin_declared", "rights_declared"]:
			if not data.get(field) is String or data[field].strip_edges().is_empty():
				return _reject("Provenance RGB manquante.")
		original_sha = declared
	if micro:
		var detail: Variant = data.get("microdetail")
		if tools.get("prepare_relief_micro.py") != RELIEF_MICRO_BUILDER_SHA or tools.get("relief_rgb_micro.py") != RELIEF_MICRO_SHA \
				or not detail is Dictionary or not _number_matches(detail.get("amplitude_m"), 0.0003 if id == &"brick_red" else 0.00045):
			return _reject("Recette microrelief invalide.")
	var size := 2048 if _pair_matches(data.get("size"), 2048.0) else 1024
	if not _pair_matches(data.get("size"), float(size)):
		return _reject("Résolution de relief invalide.")
	var hashes: Variant = data.get("files")
	var expected_names := ["albedo.png", "normal.png", "orm.png", "depth.png", "height16.png", "mask.png"]
	if rgb:
		expected_names.append("original.png")
		if not hashes is Dictionary or hashes.get("original.png") != original_sha:
			return _reject("Empreinte source RGB incohérente.")
	if micro:
		expected_names.append("micro_delta16.png")
	if not hashes is Dictionary or hashes.size() != expected_names.size() \
			or dir.get_files().size() != expected_names.size() + 1 or not dir.get_directories().is_empty():
		return _reject("Contenu de relief inattendu.")
	var textures: Dictionary[String, ImageTexture] = {}
	var cpu_depth: Image
	var sha_pattern := RegEx.create_from_string("^[0-9a-f]{64}$")
	for key: String in expected_names:
		var expected: Variant = hashes.get(key)
		if not expected is String or sha_pattern.search(expected) == null or dir.is_link(key):
			return _reject("Empreinte de relief invalide.")
		var input := FileAccess.open(path.path_join(key), FileAccess.READ)
		if input == null or input.get_length() <= 0 or input.get_length() > MAX_BYTES:
			return _reject("Fichier de relief invalide.")
		var bytes := input.get_buffer(input.get_length())
		hash.start(HashingContext.HASH_SHA256)
		hash.update(bytes)
		if hash.finish().hex_encode() != expected:
			return _reject("Empreinte de relief incorrecte.")
		if key in ["height16.png", "mask.png", "original.png", "micro_delta16.png"]:
			continue
		if bytes.size() < 33 or bytes.slice(0, 8).hex_encode() != "89504e470d0a1a0a" \
				or bytes.slice(12, 16).get_string_from_ascii() != "IHDR" \
				or bytes.slice(16, 24).hex_encode() != ("0000080000000800" if size == 2048 else "0000040000000400") \
				or bytes[24] != 8 or bytes[25] not in [0, 2] or (key != "depth.png" and bytes[25] != 2):
			return _reject("En-tête de relief invalide.")
		var image := Image.new()
		if image.load_png_from_buffer(bytes) != OK or image.get_size() != Vector2i(size, size) \
				or image.generate_mipmaps(key == "normal.png") != OK:
			return _reject("Carte de relief illisible.")
		textures[key] = ImageTexture.create_from_image(image)
		if key == "depth.png":
			cpu_depth = image
	var result := ORMMaterial3D.new()
	result.resource_name = name
	result.albedo_texture = textures["albedo.png"]
	result.normal_texture = textures["normal.png"]
	result.orm_texture = textures["orm.png"]
	result.normal_enabled = true
	result.ao_enabled = true
	result.roughness = 1.0
	result.metallic = 1.0
	result.uv1_scale = Vector3.ONE / 1.6
	material = result
	depth = textures["depth.png"]
	relief_depth_image = cpu_depth
	revision = name
	material_id = id
	runtime_size = size
	is_relief_study = true
	has_microdetail = micro
	candidate_manifest_sha = digest
	source_sha = original_sha
	return OK


static func _number_matches(value: Variant, expected: float) -> bool:
	return (value is float or value is int) and is_equal_approx(float(value), expected)


static func _pair_matches(value: Variant, expected: float) -> bool:
	return value is Array and value.size() == 2 and _number_matches(value[0], expected) \
		and _number_matches(value[1], expected)


func _reject(message: String) -> Error:
	last_error = message
	return ERR_INVALID_DATA


func specular_filtered_orm() -> ImageTexture:
	# Lazily cache one review-only texture; never modify the source resource.
	if material == null:
		return null
	if _specular_filtered_orm == null:
		var filtered := SPECULAR_MIP.build(material.orm_texture.get_image(),material.normal_texture.get_image())
		if filtered != null:
			_specular_filtered_orm = ImageTexture.create_from_image(filtered)
	return _specular_filtered_orm


func variation(candidate: ORMMaterial3D, mode: int, wetness: float, macro_strength: float, stone_strength: float = 0.10) -> ShaderMaterial:
	# Only our exact loaded image textures may use the lab-only path.
	# MaterialVisuals.variation keeps its strict production path checks.
	if material_id == &"steel_plate" or material == null or candidate == null or candidate.uv1_triplanar or mode not in [1, 2] \
			or candidate.albedo_texture != material.albedo_texture \
			or candidate.normal_texture != material.normal_texture \
			or candidate.orm_texture != material.orm_texture or not is_finite(macro_strength) \
			or not is_finite(stone_strength) or (mode == 2 and material_id != &"plaster_aged" and (rgb_profile(material_id).is_empty() or rgb_profile(material_id)[2] != "organic")):
		return null
	if not candidate.uv1_scale.is_finite() or candidate.uv1_scale.x <= 0.0 \
			or not is_equal_approx(candidate.uv1_scale.x, candidate.uv1_scale.y) or not candidate.uv1_offset.is_zero_approx():
		return null
	var result := MaterialVisuals.wet_variant(candidate, wetness)
	if result == null:
		return null
	result.shader = MaterialVisuals.MACRO_SHADER if mode == 1 else MaterialVisuals.STOCHASTIC_SHADER
	result.set_shader_parameter("base_color_map", candidate.albedo_texture)
	result.set_shader_parameter("normal_map", candidate.normal_texture)
	result.set_shader_parameter("orm_map", candidate.orm_texture)
	result.set_shader_parameter("tile_scale", candidate.uv1_scale.x)
	result.set_shader_parameter("normal_strength", candidate.normal_scale)
	result.set_shader_parameter("wetness", clampf(wetness, 0.0, 1.0))
	result.set_shader_parameter("macro_strength", clampf(macro_strength, 0.0, 0.35))
	result.set_shader_parameter("tint", candidate.albedo_color)
	result.set_shader_parameter("ao_enabled", candidate.ao_enabled)
	if mode == 1:
		var paving := material_id == &"cobble_stone"
		var brick := material_id == &"brick_red" and is_relief_study
		result.set_shader_parameter("stone_variation_strength", clampf(stone_strength, 0.0, 0.2) if paving or brick else 0.0)
		if brick:
			result.set_shader_parameter("stone_grid", Vector2(8, 20))
			result.set_shader_parameter("stone_phase_cells", Vector2.ZERO)
		if paving:
			result.set_shader_parameter("stone_grid", Vector2(10, 10))
			result.set_shader_parameter("stone_phase_cells", Vector2(0.25, 0.5))
	return result

func parallax(candidate: ORMMaterial3D, repeat_factor: float, strength: float, layers: int,
		wetness: float, macro_strength: float, stone_strength: float) -> ShaderMaterial:
	if not STRUCTURED.has(str(material_id)) or depth == null or not is_finite(repeat_factor) \
			or repeat_factor < 0.25 or repeat_factor > 4.0 or not is_finite(strength) \
			or strength < 0.0 or strength > 1.5 or layers < 8 or layers > 32:
		return null
	var result := variation(candidate, 1, wetness, macro_strength, stone_strength)
	if result == null:
		return null
	var params := {}
	for key: StringName in [&"base_color_map", &"normal_map", &"orm_map", &"tile_scale",
		&"normal_strength", &"wetness", &"macro_strength", &"tint", &"ao_enabled",
		&"stone_variation_strength"]:
		params[key] = result.get_shader_parameter(key)
	result.shader = MaterialVisuals.PARALLAX_SHADER
	for key: StringName in params:
		result.set_shader_parameter(key, params[key])
	if material_id == &"cobble_stone":
		result.set_shader_parameter("stone_grid", Vector2(10, 10))
		result.set_shader_parameter("stone_phase_cells", Vector2(0.25, 0.5))
	elif material_id == &"brick_red" and is_relief_study:
		result.set_shader_parameter("stone_grid", Vector2(8, 20))
		result.set_shader_parameter("stone_phase_cells", Vector2.ZERO)
	result.set_shader_parameter("depth_map", depth)
	result.set_shader_parameter("relief_uv", minf(float(STRUCTURED[str(material_id)][3]) * strength * repeat_factor / 1.6, 0.125))
	result.set_shader_parameter("max_steps", layers)
	return result
