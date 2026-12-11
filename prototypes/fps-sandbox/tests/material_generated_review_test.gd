extends SceneTree

var _checks := 0
var _failed := 0
const FIXTURE_ROOT := "user://material_review_fixture"

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])

func _run() -> void:
	# Always work on a disposable copy. The optional argument supplies an actual
	# Python-staged fixture, never a path that this test can modify.
	var args := OS.get_cmdline_user_args()
	var path := FIXTURE_ROOT
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		push_error("Use isolated user data for the review fixture")
		quit(1)
		return
	if args.size() > 1 or not _make_fixture(path, args[0] if args.size() == 1 else ""):
		push_error("Cannot create isolated review fixture")
		quit(1)
		return
	var names := GeneratedPlasterPreview.available(path)
	_expect(names.size() == 1, "Staged revision discovered in editor")
	if names.size() != 1:
		quit(1)
		return
	var review := GeneratedPlasterPreview.new()
	var result := review.load_candidate(names[0], path)
	_expect(result == OK, "Hash-checked candidate loads: " + review.last_error)
	if result != OK:
		quit(1)
		return
	_expect(review.material.albedo_texture.get_size() == Vector2(1024, 1024), "Actual 1K runtime maps")
	_expect(review.material.albedo_texture.get_image().has_mipmaps(), "Preview texture mipmaps")
	_expect(review.load_candidate("../bad", path) != OK and review.material == null,
		"Traversal rejected and previous load cleared")
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	lab._review_root = path
	root.add_child(lab)
	await process_frame
	var plaster: int = lab._ids.find(&"plaster_aged")
	lab._material_select.select(plaster)
	lab._select_material(plaster)
	_expect(lab._review_select.visible and lab._review_select.item_count == 2, "Review option available")
	var master: BaseMaterial3D = lab._master
	lab._review_select.select(1)
	lab._select_review(1)
	_expect(lab._review != null and lab._master != master, "Review material distinct from master")
	if lab._review == null:
		quit(1)
		return
	_expect(lab._reference_master == master and lab._reference_toggle.disabled, "A retains actual master")
	_expect(lab._master.albedo_texture.resource_path.is_empty(), "Review map is memory-only")
	lab._shape_select.select(1)
	lab._select_shape(1)
	lab._variation_select.select(2)
	lab._refresh_variant()
	_expect(lab._candidate._material is ShaderMaterial
		and lab._candidate._material.shader == MaterialVisuals.STOCHASTIC_SHADER, "Candidate stochastic preview")
	var direct := MaterialVisuals.variant(lab._master, 2.0, 1.0) as ORMMaterial3D
	direct.uv1_triplanar = false
	_expect(MaterialVisuals.variation(lab.catalog, &"plaster_aged", direct, 2, 0.0) == null,
		"Production adapter still refuses review-only maps")
	lab._map_select.select(6)
	lab._refresh_map()
	_expect(lab._map_preview.texture == lab._review.depth, "Candidate depth preview")
	lab._export_variant()
	var export_path := "user://material_lab/plaster_aged-%s-variant.json" % names[0]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(export_path))
	_expect(data is Dictionary and data.get("review_only") == true
		and data.get("source_sha256") == lab._review.source_sha, "Separate hash-identified review export")
	lab._refresh_review_choices()
	_expect(lab._review != null and lab._review.revision == names[0], "Reload keeps selected valid revision")
	lab._select_review(0)
	_expect(lab._review_select.selected == 0, "Review selector reset")
	_expect(lab._master == master and lab._review == null and not lab._reference_toggle.disabled,
		"Return to original without mutation")
	lab._review_select.select(1)
	lab._select_review(1)
	var brick: int = lab._ids.find(&"brick_red")
	lab._material_select.select(brick)
	lab._select_material(brick)
	_expect(lab._review == null and lab._review_select.visible and lab._review_select.selected == 0, "Switching to supported brick clears plaster review")
	# Tamper only the disposable fixture, never the source library.
	var file := FileAccess.open(path.path_join(names[0]).path_join("albedo.png"), FileAccess.WRITE)
	file.store_string("altered")
	file.close()
	_expect(review.load_candidate(names[0], path) != OK and review.material == null,
		"Hash mismatch fails closed")
	lab._material_select.select(plaster)
	lab._select_material(plaster)
	lab._review_select.select(1)
	lab._select_review(1)
	_expect(lab._review == null and lab._master == master and lab._status.text.begins_with("Candidat refusé"),
		"Invalid candidate visibly refused, master retained")
	lab.queue_free()
	await process_frame
	print("Generated review: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)


func _make_fixture(path: String, external: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path)) != OK:
		return false
	if not external.is_empty():
		var names := GeneratedPlasterPreview.available(external)
		if names.size() != 1:
			return false
		var src := external.path_join(names[0])
		var dst := path.path_join(names[0])
		if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst)) != OK:
			return false
		for file: String in DirAccess.get_files_at(src):
			if DirAccess.copy_absolute(ProjectSettings.globalize_path(src.path_join(file)),
					ProjectSettings.globalize_path(dst.path_join(file))) != OK:
				return false
		return true
	# Deterministic loader-only fixture. This is not a Python-validated PBR master.
	var original := Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	original.fill(Color(0.65, 0.6, 0.55))
	var bytes := original.save_png_to_buffer()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	var digest := hash.finish().hex_encode()
	var folder := path.path_join("generated_" + digest.substr(0, 12))
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		return false
	var source := FileAccess.open(folder.path_join("original.png"), FileAccess.WRITE)
	if source == null:
		return false
	source.store_buffer(bytes)
	source.close()
	var colors := {"albedo.png": Color(0.64, 0.6, 0.57), "normal.png": Color(0.5, 0.5, 1.0),
		"orm.png": Color(1.0, 0.8, 0.0), "depth.png": Color(0.5, 0.5, 0.5),
		"height16.png": Color(0.5, 0.5, 0.5)}
	var files := {"original.png": digest}
	for key: String in colors:
		var image := Image.create_empty(1024, 1024, false, Image.FORMAT_RGB8)
		image.fill(colors[key])
		if image.save_png(folder.path_join(key)) != OK:
			return false
		files[key] = FileAccess.get_sha256(folder.path_join(key))
	var manifest := {"schema_version": 1, "id": "plaster_aged", "status": "candidate",
		"pattern": "organic", "recipe_sha256": GeneratedPlasterPreview.RECIPE_SHA,
		"provisional_seam_gate": true, "runtime_size": [1024, 1024], "tile_meters": [2.0, 2.0],
		"relief_m": 0.004, "source_sha256": digest, "origin_declared": "synthetic loader fixture",
		"rights_declared": "test only", "files": files}
	var file := FileAccess.open(folder.path_join("manifest.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(manifest))
	file.close()
	return true
