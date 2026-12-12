extends SceneTree
## Disposable synthetic loader fixtures only. Never prepared/staged as genuine RGB sources.
const FIXTURE_ROOT := "user://material_family_rgb_loader_fixture"
const EQUIPMENT := {
	"steel_plate": [0.5, 0.0005, "directional"],
	"steel_corroded": [2.0, 0.003, "organic"],
	"aluminum_painted": [0.5, 0.0005, "organic"],
	"carbon_composite": [0.2, 0.00035, "directional"],
	"technical_polymer": [1.0, 0.0008, "organic"],
	"wood_oak": [1.2, 0.0015, "directional"],
	"leather": [0.35, 0.001, "organic"],
	"fabric_technical": [0.1, 0.00055, "directional"],
}
const TERRAIN := {
	"soil_dry": [4.0, 0.025, "organic"],
	"rock_natural": [2.38, 0.035, "organic"],
	"sand_dry": [1.5, 0.012, "organic"],
	"grass_ground": [2.51, 0.018, "organic"],
}
const PENDING := ["aluminum_painted", "carbon_composite", "leather", "fabric_technical"]
var _checks := 0
var _failed := 0
var _fixtures := {}


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _sha(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()


func _write(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true


func _png(color: Color) -> PackedByteArray:
	var image := Image.create_empty(1024, 1024, false, Image.FORMAT_RGB8)
	image.fill(color)
	return image.save_png_to_buffer()


func _make_fixture(id: String, family: String, profile: Array, index: int, maps: Dictionary) -> bool:
	var prefix := family + "rgb_"
	var files := maps.duplicate()
	# Different source bytes per material, deliberately synthetic 1K swatches.
	files["original.png"] = _png(Color(0.1 + float(index) * 0.05, 0.4, 0.6))
	var hashes := {}
	for key: String in files:
		hashes[key] = _sha(files[key])
	var manifest := {
		"schema_version": 1, "id": id, "status": "candidate",
		"contract": family + "-original-rgb-v1", "pattern": profile[2],
		"recipe_sha256": FileAccess.get_sha256("res://tools/materials/prepare_%s_rgb.py" % family),
		"provisional_seam_gate": true, "runtime_size": [1024, 1024],
		"tile_meters": [profile[0], profile[0]], "relief_m": profile[1],
		"source_sha256": hashes["original.png"],
		"origin_declared": "synthetic loader fixture; NOT generated original or PBR validation",
		"rights_declared": "test only", "files": hashes,
	}
	var bytes := JSON.stringify(manifest).to_utf8_buffer()
	var revision := prefix + _sha(bytes).substr(0, 12)
	var folder := FIXTURE_ROOT.path_join(id).path_join(revision)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		return false
	for key: String in files:
		if not _write(folder.path_join(key), files[key]):
			return false
	if not _write(folder.path_join("manifest.json"), bytes):
		return false
	_fixtures[id] = {"revision": revision, "manifest": manifest, "bytes": bytes, "prefix": prefix}
	return true


func _load(id: String, profile: Array) -> void:
	var review := GeneratedPlasterPreview.new()
	var path := FIXTURE_ROOT.path_join(id)
	var fixture: Dictionary = _fixtures[id]
	var rev: String = fixture["revision"]
	_expect(GeneratedPlasterPreview.supports_review(StringName(id)) and rev in GeneratedPlasterPreview.available(path),
		id + ": discover family revision")
	var result := review.load_candidate(rev, path, StringName(id))
	_expect(result == OK, id + ": load exact contract " + review.last_error)
	if result != OK:
		return
	_expect(review.revision == rev and review.material_id == StringName(id)
		and review.source_sha == fixture["manifest"]["source_sha256"] and review.runtime_size == 1024,
		id + ": identity and resolution")
	var mat := review.material
	_expect(mat.albedo_texture.get_size() == Vector2(1024, 1024) and mat.normal_texture.get_size() == Vector2(1024, 1024)
		and mat.orm_texture.get_size() == Vector2(1024, 1024) and review.depth.get_size() == Vector2(1024, 1024)
		and mat.albedo_texture.get_image().has_mipmaps(), id + ": runtime textures and mipmaps")
	_expect(mat.uv1_scale.is_equal_approx(Vector3.ONE / float(profile[0])), id + ": metric tile scale")
	var organic: bool = profile[2] == "organic"
	_expect(mat.uv1_triplanar == organic and mat.uv1_world_triplanar == organic,
		id + ": correct projection")
	var flat := mat.duplicate() as ORMMaterial3D
	flat.uv1_triplanar = false
	flat.uv1_world_triplanar = false
	var stochastic := review.variation(flat, 2, 0.0, 0.14)
	_expect((stochastic != null and stochastic.shader == MaterialVisuals.STOCHASTIC_SHADER) if organic
		else stochastic == null, id + ": stochastic only for organic flat UVs")
	if id == "steel_plate":
		_expect(mat.anisotropy_enabled and is_equal_approx(mat.anisotropy, 0.65)
			and review.variation(flat, 1, 0.0, 0.14) == null,
			"steel retains native anisotropic material instead of a variation shader")


func _reject_case(id: String, field: String, value: Variant) -> void:
	# Rehash mutated manifest and rename revision: checks the field itself, not just
	# revision mismatch. Restore after every case for later positive assertions.
	var fixture: Dictionary = _fixtures[id]
	var path := FIXTURE_ROOT.path_join(id)
	var old: String = fixture["revision"]
	var changed: Dictionary = fixture["manifest"].duplicate(true)
	changed[field] = value
	var bytes := JSON.stringify(changed).to_utf8_buffer()
	var revision: String = fixture["prefix"] + _sha(bytes).substr(0, 12)
	var dir := DirAccess.open(path)
	if dir.rename(old, revision) != OK:
		_expect(false, id + ": rename fixture for " + field)
		return
	var manifest_path := path.path_join(revision).path_join("manifest.json")
	var written := _write(manifest_path, bytes)
	var review := GeneratedPlasterPreview.new()
	_expect(written and review.load_candidate(revision, path, StringName(id)) != OK and review.material == null,
		id + ": rejects rehashed wrong " + field)
	var restored := _write(manifest_path, fixture["bytes"])
	_expect(dir.rename(revision, old) == OK and restored, id + ": restore " + field + " fixture")


func _tamper(id: String) -> void:
	var fixture: Dictionary = _fixtures[id]
	var path := FIXTURE_ROOT.path_join(id)
	var rev: String = fixture["revision"]
	var folder := path.path_join(rev)
	var review := GeneratedPlasterPreview.new()
	_expect(review.load_candidate(rev, path, StringName(id)) == OK, id + ": valid before tamper")
	var manifest_path := folder.path_join("manifest.json")
	var original_manifest: PackedByteArray = fixture["bytes"]
	var changed := original_manifest.duplicate()
	changed.append(10) # Same parsed JSON, different exact bytes.
	_expect(_write(manifest_path, changed), id + ": modify manifest bytes")
	_expect(review.load_candidate(rev, path, StringName(id)) != OK and review.material == null
		and review.revision.is_empty() and review.source_sha.is_empty() and review.depth == null,
		id + ": strict raw manifest SHA; failed reload clears prior state")
	_expect(_write(manifest_path, original_manifest), id + ": restore exact manifest")
	_expect(review.load_candidate(rev, path, StringName(id)) == OK, id + ": exact restoration accepted")
	var map_path := folder.path_join("albedo.png")
	var original_map := FileAccess.get_file_as_bytes(map_path)
	_expect(_write(map_path, _png(Color.RED)), id + ": replace map with different valid PNG")
	_expect(review.load_candidate(rev, path, StringName(id)) != OK and review.material == null,
		id + ": map SHA tamper rejected")
	_expect(_write(map_path, original_map), id + ": restore map")


func _refined_lineage() -> void:
	var id := "steel_plate"
	var fixture: Dictionary = _fixtures[id]
	var path := FIXTURE_ROOT.path_join(id)
	var parent: String = fixture["revision"]
	var parent_path := path.path_join(parent)
	var m: Dictionary = fixture["manifest"].duplicate(true)
	m["contract"] = "family-refined-rgb-v1"
	m["recipe_sha256"] = GeneratedPlasterPreview.REFINED_RGB_SHA
	m["algorithm"] = "refine_rgb_perceptual"
	m["parent_revision"] = parent
	m["parent_manifest_sha256"] = _sha(fixture["bytes"])
	m["dependency_hashes"] = {
		"prepare_refined_rgb.py": GeneratedPlasterPreview.REFINED_RGB_SHA,
		"refine_rgb_perceptual.py": GeneratedPlasterPreview.REFINED_ALGORITHMS["refine_rgb_perceptual"],
		"prepare_generated_plaster.py": GeneratedPlasterPreview.RECIPE_SHA,
		"prepare_native_4k.py": GeneratedPlasterPreview.REFINED_SEAM_SHA,
	}
	var bytes := JSON.stringify(m).to_utf8_buffer()
	var rev := "refinedrgb_" + _sha(bytes).substr(0, 12)
	var folder := path.path_join(rev)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		_expect(false, "create refined fixture")
		return
	for key: String in m["files"]:
		_expect(_write(folder.path_join(key), FileAccess.get_file_as_bytes(parent_path.path_join(key))), "copy fixture " + key)
	_expect(_write(folder.path_join("manifest.json"), bytes), "write refined manifest")
	var review := GeneratedPlasterPreview.new()
	_expect(review.load_candidate(rev, path, StringName(id)) == OK and review.material != null, "refined fixture loads with verified parent")
	var changed := m.duplicate(true)
	changed["parent_manifest_sha256"] = "0".repeat(64)
	var bad_bytes := JSON.stringify(changed).to_utf8_buffer()
	var bad_rev := "refinedrgb_" + _sha(bad_bytes).substr(0, 12)
	var dir := DirAccess.open(path)
	_expect(_write(folder.path_join("manifest.json"), bad_bytes) and dir.rename(rev,bad_rev) == OK, "rehashed bad parent fixture")
	_expect(review.load_candidate(bad_rev,path,StringName(id)) != OK and review.material == null, "reject wrong parent digest")
	changed = m.duplicate(true)
	changed["dependency_hashes"]["refine_rgb_perceptual.py"] = "0".repeat(64)
	bad_bytes = JSON.stringify(changed).to_utf8_buffer()
	var bad_rev2 := "refinedrgb_" + _sha(bad_bytes).substr(0,12)
	_expect(_write(path.path_join(bad_rev).path_join("manifest.json"),bad_bytes) and dir.rename(bad_rev,bad_rev2)==OK, "rehashed wrong algorithm fixture")
	_expect(review.load_candidate(bad_rev2,path,StringName(id)) != OK and review.material == null, "reject wrong algorithm digest")


func _check_lab(lab: Node) -> void:
	for id: String in PENDING:
		var idx: int = lab._ids.find(StringName(id))
		_expect(idx >= 0, id + ": catalog entry selectable")
		if idx < 0:
			continue
		lab._material_select.select(idx)
		lab._select_material(idx)
		_expect(lab._production_master == null and lab._master == null and lab._reference_master == null,
			id + ": no A master or implicit reference")
		_expect(lab._review_select.visible and lab._review_select.item_count == 2
			and lab._review_select.get_item_text(1) == _fixtures[id]["revision"], id + ": isolated local review option")
		lab._select_review(1)
		_expect(lab._review != null and lab._master != null and lab._candidate._material != null
			and lab._candidate._sample.visible and lab._reference_master == null
			and lab._reference._material == null and not lab._reference._sample.visible
			and lab._reference_toggle.disabled and lab._reference_title.text == "A / AUCUN MAÎTRE",
			id + ": B-only preview with no A master")
		if lab._review == null:
			continue
		lab._shape_select.select(1)
		lab._select_shape(1)
		lab._variation_select.select(2)
		lab._refresh_variant()
		var organic: bool = EQUIPMENT[id][2] == "organic"
		_expect(lab._variation_select.is_item_disabled(2) == not organic, id + ": lab stochastic availability")
		var candidate: Material = lab._candidate._material
		_expect((candidate is ShaderMaterial and candidate.shader == MaterialVisuals.STOCHASTIC_SHADER) if organic
			else (not candidate is ShaderMaterial or candidate.shader != MaterialVisuals.STOCHASTIC_SHADER),
			id + ": lab respects authored directional policy")
		lab._select_review(0)
		_expect(lab._review == null and lab._master == null and lab._candidate._material == null
			and not lab._candidate._sample.visible and not lab._reference_toggle.disabled,
			id + ": return to pending state")


func _run() -> void:
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(FIXTURE_ROOT)):
		push_error("Use isolated XDG data; refusing to overwrite fixture directory")
		quit(1)
		return
	var maps := {
		"albedo.png": _png(Color(0.4, 0.5, 0.6)),
		"normal.png": _png(Color(0.5, 0.5, 1.0)),
		"orm.png": _png(Color(1.0, 0.7, 0.0)),
		"depth.png": _png(Color(0.5, 0.5, 0.5)),
		"height16.png": _png(Color(0.5, 0.5, 0.5)),
	}
	var index := 0
	for family: String in ["equipment", "terrain"]:
		var profiles: Dictionary = EQUIPMENT if family == "equipment" else TERRAIN
		for id: String in profiles:
			index += 1
			if not _make_fixture(id, family, profiles[id], index, maps):
				push_error("Unable to create disposable fixture: " + id)
				quit(1)
				return
			_load(id, profiles[id])
	for id: String in ["steel_plate", "soil_dry"]:
		_tamper(id)
		_reject_case(id, "id", "asphalt_road")
		_reject_case(id, "pattern", "organic" if id == "steel_plate" else "directional")
		_reject_case(id, "contract", "terrain-original-rgb-v1" if id == "steel_plate" else "equipment-original-rgb-v1")
		_reject_case(id, "recipe_sha256", "0".repeat(64))
	_refined_lineage()
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	lab._structured_review_root = FIXTURE_ROOT
	root.add_child(lab)
	await process_frame
	_check_lab(lab)
	lab.queue_free()
	await process_frame
	print("Family RGB loader: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)
