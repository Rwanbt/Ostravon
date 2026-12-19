extends SceneTree

## Headless V2 construction radial checks.
## Covers subcategory grouping derived from the profile registry, real-asset
## thumbnail cache/fallback, metadata and variant badges, resource-cost
## placeholder, compatibility with P0.1.5/P0.1.6 radials, navigation,
## preview rotation, confirmation and a synthetic 100-piece catalogue with
## timing and memory thresholds. Run with:
## godot --headless --fixed-fps 60 --path prototypes/fps-sandbox \
##   --script res://tests/construction_radial_v2_test.gd

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const Radial = preload("res://ui/construction/construction_radial.gd")
const Metadata = preload("res://ui/construction/construction_radial_metadata.gd")
const Thumbnails = preload("res://ui/construction/construction_radial_thumbnails.gd")

const V1_PROFILES := "res://systems/construction/construction_profiles_axis_v1.json"
const V2_PROFILES := "res://systems/construction/construction_profiles_axis_v2_roof.json"
const ROOF_PIECE_COUNT := 15

const MAX_CONFIGURE_100_MS := 750.0
const MAX_OPEN_100_MS := 50.0
const MAX_NAVIGATION_200_MS := 500.0
const MAX_SNAPSHOT_100_MS := 50.0
const MAX_MEMORY_DELTA_BYTES := 32 * 1024 * 1024
const ROTATION_SAMPLE_FRAMES := 30
const ROTATION_MIN_DEGREES := 3.0
const ROTATION_MAX_DEGREES := 20.0
const EXPECTED_THUMBNAIL_SIZE := 128

var _checks: int = 0
var _failures: int = 0
var _selected_signal: String = ""
var _closed_signals: int = 0
var _temp_dirs: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _frames(count: int) -> void:
	for index in count:
		await process_frame


func _run() -> void:
	create_timer(180.0).timeout.connect(func(): quit(1))
	_check_subcategories_and_registry()
	_check_metadata_variants_and_costs()
	await _check_future_b3_profile()
	await _check_thumbnail_cache_and_fallback()
	await _check_navigation_rotation_confirm()
	await _check_large_catalog()
	_cleanup_temp_dirs()
	print("Construction radial V2: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _load_catalog(path: String) -> Catalog:
	var catalog := Catalog.new()
	if catalog.load_file(path) != OK:
		push_error(catalog.last_error)
	return catalog


func _new_radial(catalog: Catalog, options: Dictionary = {}) -> Radial:
	var radial := Radial.new()
	root.add_child(radial)
	var merged := {"cache_dir": _temp_cache_dir("radial")}
	merged.merge(options, true)
	var error := radial.configure(catalog, merged)
	_expect(error == OK, "Radial V2 configures (%s)" % str(options))
	return radial


func _temp_cache_dir(prefix: String) -> String:
	var path := "user://%s_%d_%d/" % [prefix, Time.get_ticks_usec(), randi() % 100000]
	_temp_dirs.append(path)
	return path


func _cleanup_temp_dirs() -> void:
	for path: String in _temp_dirs:
		_remove_dir_recursive(ProjectSettings.globalize_path(path))


func _remove_dir_recursive(absolute_path: String) -> void:
	var directory := DirAccess.open(absolute_path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry := directory.get_next()
	while not entry.is_empty():
		var full := absolute_path.path_join(entry)
		if directory.current_is_dir():
			_remove_dir_recursive(full)
		else:
			DirAccess.remove_absolute(full)
		entry = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(absolute_path)


func _flatten_snapshot(snapshot: Array[Dictionary]) -> Array[String]:
	var result: Array[String] = []
	for category: Dictionary in snapshot:
		for raw: Variant in category["entries"]:
			result.append(str(raw))
	return result


func _check_subcategories_and_registry() -> void:
	var v1 := _load_catalog(V1_PROFILES)
	var radial_v1 := _new_radial(v1)
	var snap_v1 := radial_v1.snapshot()
	_expect(snap_v1.size() == 7 and _flatten_snapshot(snap_v1).size() == 13,
		"P0.1.5 compatibility: V1 keeps 7 categories and 13 pieces")
	var v1_complete := true
	for category: Dictionary in snap_v1:
		var grouped := _grouped_ids(category)
		var listed: Array = category["entries"]
		v1_complete = v1_complete and grouped.size() == listed.size() \
			and _same_id_set(grouped, listed) \
			and not (category["subcategories"] as Array).is_empty()
	_expect(v1_complete, "Every V1 category exposes subcategories covering all entries once")
	var wall_groups := radial_v1.subcategories_for_category("walls")
	_expect(wall_groups.size() == 2 and _group_ids(wall_groups) == ["wall", "half_wall"],
		"Without explicit subcategory, wall pieces group by profile role")
	radial_v1.queue_free()

	var v2 := _load_catalog(V2_PROFILES)
	var radial_v2 := _new_radial(v2)
	var snap_v2 := radial_v2.snapshot()
	var total_v2 := _flatten_snapshot(snap_v2)
	_expect(snap_v2.size() == 8 and total_v2.size() == v2.size()
		and str(snap_v2[7]["id"]) == "roofs" and str(snap_v2[7]["label"]) == "Toits",
		"P0.1.6 compatibility: V2 keeps 8 categories including Toits and all catalogue pieces")
	var roofs: Dictionary = snap_v2[7]
	var roof_entries: Array = roofs["entries"]
	var roof_subcategories: Array = roofs["subcategories"]
	_expect(roof_entries.size() == ROOF_PIECE_COUNT and roof_subcategories.size() >= 2
		and _same_id_set(_grouped_ids(roofs), roof_entries),
		"Roof category exposes role-derived subcategories covering its 15 pieces")
	var labels_unique := true
	for subcategory: Dictionary in roof_subcategories:
		labels_unique = labels_unique and not str(subcategory["label"]).is_empty() \
			and not (subcategory["entries"] as Array).is_empty()
	_expect(labels_unique, "Every roof subcategory has a non-empty label and entries")
	_expect(str(radial_v2.selected_profile_id()).is_empty() or v2.contains(radial_v2.selected_profile_id()),
		"Snapshot selected profile always belongs to the registry")
	radial_v2.queue_free()

	var explicit_profile := v2.profile("wall")
	explicit_profile["subcategory"] = "murs_porteurs"
	_expect(Metadata.subcategory_id(explicit_profile) == "murs_porteurs"
		and Metadata.subcategory_label(explicit_profile) == "Murs porteurs",
		"Explicit profile subcategory metadata drives grouping without a second catalogue")
	var derived_profile := v2.profile("roof_gable_4m_26")
	derived_profile.erase("subcategory")
	_expect(Metadata.subcategory_id(derived_profile) == "roof_gable"
		and Metadata.subcategory_label(derived_profile) == "Pignons",
		"Missing subcategory metadata falls back to the profile role")
	await _frames(1)


func _check_metadata_variants_and_costs() -> void:
	var v2 := _load_catalog(V2_PROFILES)
	var foundation := Metadata.build_info(v2.profile("foundation"))
	_expect(str(foundation["dimensions"]) == "2,00 × 0,30 × 2,00 m"
		and str(foundation["pitch"]).is_empty() and str(foundation["badge"]).is_empty(),
		"Short dimensions use French decimals and non-roof pieces show no pitch or badge")
	_expect(not bool(foundation["costs_placeholder"]) and foundation["costs_text"] == "Coûts : Bois ×4",
		"Existing foundation requirements become visible")
	_expect(Metadata.costs_text({}) == Metadata.COSTS_PLACEHOLDER, "Missing costs remain explicit")
	var v3 := _load_catalog("res://systems/construction/construction_profiles_axis_v3_roof.json")
	for id in v3.ids():
		var entry: Dictionary = v3.profile(id)
		var row: Dictionary = entry["requirements"][0]
		var label := "Établi rudimentaire" if id == "workbench" else "Bois"
		_expect(Metadata.costs_text(entry) == "Coûts : %s ×%d" % [label, int(row["quantity"])],
			"V3 requirements visible for " + id)

	var slope26 := Metadata.build_info(v2.profile("roof_slope_2m_26"))
	var slope45 := Metadata.build_info(v2.profile("roof_slope_2m_45"))
	var half := Metadata.build_info(v2.profile("roof_half_2m_26"))
	var short_run := Metadata.build_info(v2.profile("roof_slope_1m_45"))
	var overhang := Metadata.build_info(v2.profile("roof_overhang_2m_26"))
	var ridge := Metadata.build_info(v2.profile("roof_ridge_2m_45"))
	var gable := Metadata.build_info(v2.profile("roof_gable_4m_26"))
	var rafter := Metadata.build_info(v2.profile("roof_rafter_2m_26"))
	var ridge_beam := Metadata.build_info(v2.profile("roof_ridge_beam_2m"))
	_expect(str(slope26["pitch"]) == "26°" and str(slope45["pitch"]) == "45°"
		and str(slope26["dimensions"]).ends_with(" m"),
		"Roof pitch is read from roof.pitch_degrees and dimensions stay short")
	_expect(str(gable["dimensions"]).begins_with("4,00 ×")
		and str(slope26["badge"]).contains("26°") and not str(slope26["badge"]).contains("demi-"),
		"Full slope badge shows pitch only while gable exposes 4 m dimensions")
	_expect(str(half["badge"]).contains("26°") and str(half["badge"]).contains("demi-largeur"),
		"Half-width roof variant is badged demi-largeur")
	_expect(str(short_run["badge"]).contains("45°") and str(short_run["badge"]).contains("demi-portée"),
		"Half-run roof variant is badged demi-portée")
	_expect(str(overhang["badge"]).contains("débord") and str(ridge["badge"]).contains("faîtière")
		and str(ridge["badge"]).contains("45°"),
		"Overhang and ridge cap variants expose their kind badge")
	_expect(str(gable["badge"]).contains("pignon") and str(rafter["badge"]).contains("chevron"),
		"Gable and rafter variants expose their kind badge")
	_expect(str(ridge_beam["pitch"]).is_empty() and not str(ridge_beam["badge"]).contains("°"),
		"Ridge beam without pitch metadata shows no useless pitch line")

	for variant: String in ["A", "B", "C"]:
		var wall_profile := v2.profile("wall")
		wall_profile["variant"] = variant
		var wall_info := Metadata.build_info(wall_profile)
		_expect(str(wall_info["badge"]) == "Variante %s" % variant,
			"Wall variant %s is surfaced as a discreet badge" % variant)

	var priced := v2.profile("wall")
	priced["resource_costs"] = [
		{"item_id": "oak_plank", "quantity": 2},
		{"item_id": "stone", "quantity": 3},
	]
	var priced_info := Metadata.build_info(priced)
	_expect(not bool(priced_info["costs_placeholder"])
		and str(priced_info["costs_text"]).contains("oak_plank ×2")
		and str(priced_info["costs_text"]).contains("stone ×3"),
		"Future resource_costs field is rendered when a profile declares it")
	var empty_costs := v2.profile("wall")
	empty_costs["resource_costs"] = []
	_expect(str(Metadata.build_info(empty_costs)["costs_text"]) == Metadata.COSTS_PLACEHOLDER,
		"Empty resource_costs keeps the placeholder instead of inventing costs")

	var base := v2.profile("workbench")
	var similar := base.duplicate(true)
	similar["id"] = "workbench_copy"
	var resized := base.duplicate(true)
	resized["base_size"] = [1.8, 0.85, 0.7]
	var remodeled := base.duplicate(true)
	remodeled["model"] = "res://assets/other.glb"
	_expect(Metadata.thumbnail_hash(base) == Metadata.thumbnail_hash(base.duplicate(true))
		and Metadata.thumbnail_hash(base) != Metadata.thumbnail_hash(similar)
		and Metadata.thumbnail_hash(base) != Metadata.thumbnail_hash(resized)
		and Metadata.thumbnail_hash(base) != Metadata.thumbnail_hash(remodeled),
		"Thumbnail hash is stable per profile and changes with id, size or model path")


func _find_raw_profile(profiles: Array, profile_id: String) -> Dictionary:
	for raw: Variant in profiles:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == profile_id:
			return raw
	return {}


func _check_future_b3_profile() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(V2_PROFILES))
	if not parsed is Dictionary:
		_expect(false, "V2 profile document is readable for the future-asset check")
		return
	var document: Dictionary = parsed
	var future := _find_raw_profile(document["profiles"], "workbench").duplicate(true)
	future["id"] = "b3_workbench_clad"
	future["display_name"] = "Établi B.3"
	future["subcategory"] = "mobilier_b3"
	future["variant"] = "B"
	future["resource_costs"] = [{"item_id": "oak_plank", "quantity": 4}]
	(document["profiles"] as Array).append(future)
	var catalog := Catalog.new()
	var error := catalog.load_json(JSON.stringify(document))
	_expect(error == OK and catalog.size() == 29,
		"Future B.3 GLB profile loads through the untouched strict contract")
	var radial := _new_radial(catalog)
	var listed := _flatten_snapshot(radial.snapshot())
	var future_profile := catalog.profile("b3_workbench_clad")
	var info := Metadata.build_info(future_profile)
	_expect(listed.has("b3_workbench_clad") and str(info["subcategory_id"]) == "mobilier_b3"
		and str(info["subcategory_label"]) == "Mobilier b3"
		and str(info["badge"]) == "Variante B" and not bool(info["costs_placeholder"])
		and str(info["costs_text"]).contains("oak_plank ×4")
		and Metadata.thumbnail_hash(future_profile) != Metadata.thumbnail_hash(catalog.profile("workbench")),
		"Future GLB profile appears automatically with metadata, badge, costs and its own thumbnail key")
	var procedural := future_profile.duplicate(true)
	procedural.erase("model")
	_expect(Metadata.thumbnail_hash(procedural) != Metadata.thumbnail_hash(future_profile),
		"Procedural fallback and GLB model get distinct thumbnail cache keys")
	radial.queue_free()
	await _frames(1)


func _check_thumbnail_cache_and_fallback() -> void:
	var v2 := _load_catalog(V2_PROFILES)
	var cache_dir := _temp_cache_dir("radial_cache")
	var radial := _new_radial(v2, {"cache_dir": cache_dir, "preview_rotation": false})
	radial.open_menu("wall")
	var info_before := radial.selected_entry_info()
	_expect(not bool(info_before["has_thumbnail"])
		and str(info_before["thumbnail_state"]) in [Thumbnails.STATE_QUEUED, Thumbnails.STATE_FAILED],
		"Headless radial shows the glyph fallback until a thumbnail is ready")
	await _frames(2)
	var counters := radial.thumbnail_counters()
	_expect(int(counters["rendered"]) == 0 and int(counters["cache_misses"]) > 0
		and int(counters["render_unavailable"]) > 0
		and radial.selected_entry_info()["thumbnail_state"] == Thumbnails.STATE_FAILED,
		"Headless rendering is unavailable: misses are counted and fallback stays active")
	_expect(radial.has_method("_draw_piece_glyph"),
		"Glyph fallback drawing remains available for pending or failed thumbnails")
	radial.cancel_menu()
	radial.queue_free()
	await _frames(1)

	var key_id := "roof_slope_2m_26"
	var key_profile := v2.profile(key_id)
	var cache_path := cache_dir.path_join(Metadata.thumbnail_file_name(key_profile))
	_save_fake_thumbnail(cache_path)
	var radial_disk := _new_radial(v2, {"cache_dir": cache_dir})
	radial_disk.open_menu(key_id)
	var disk_info := radial_disk.selected_entry_info()
	var disk_counters := radial_disk.thumbnail_counters()
	_expect(bool(disk_info["has_thumbnail"]) and str(disk_info["thumbnail_state"]) == Thumbnails.STATE_READY
		and int(disk_counters["disk_hits"]) >= 1 and int(disk_counters["cached_memory"]) >= 1,
		"Disk cache hit loads the PNG texture and reports the ready state")
	radial_disk.cycle_entry(1)
	radial_disk.cycle_entry(-1)
	var after_cycle := radial_disk.thumbnail_counters()
	_expect(int(after_cycle["memory_hits"]) >= 1
		and int(after_cycle["memory_hits"]) > int(disk_counters["memory_hits"]),
		"Memory cache serves thumbnails without touching disk again")
	_expect(radial_disk.pending_thumbnails() > 0,
		"Opening the radial lazily queues the remaining catalogue")
	radial_disk.cancel_menu()
	radial_disk.queue_free()
	await _frames(1)

	var radial_second := _new_radial(v2, {"cache_dir": cache_dir})
	radial_second.open_menu(key_id)
	_expect(int(radial_second.thumbnail_counters()["disk_hits"]) >= 1,
		"Disk cache survives a new radial instance")
	radial_second.cancel_menu()
	radial_second.queue_free()
	await _frames(1)

	var corrupt_id := "post"
	var corrupt_path := cache_dir.path_join(Metadata.thumbnail_file_name(v2.profile(corrupt_id)))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cache_dir))
	var handle := FileAccess.open(corrupt_path, FileAccess.WRITE)
	if handle != null:
		handle.store_string("not a png")
		handle.close()
	var radial_corrupt := _new_radial(v2, {"cache_dir": cache_dir, "render_enabled": false})
	radial_corrupt.open_menu(corrupt_id)
	var corrupt_info := radial_corrupt.selected_entry_info()
	_expect(not bool(corrupt_info["has_thumbnail"])
		and str(corrupt_info["thumbnail_state"]) == Thumbnails.STATE_FAILED
		and int(radial_corrupt.thumbnail_counters()["cache_misses"]) > 0,
		"Corrupt cache file is treated as a miss and falls back to the glyph")
	radial_corrupt.cancel_menu()
	radial_corrupt.queue_free()
	await _frames(1)

	var radial_disabled := _new_radial(v2, {"cache_dir": cache_dir, "thumbnails": false})
	radial_disabled.open_menu("wall")
	radial_disabled.cycle_entry(1)
	await _frames(2)
	_expect(str(radial_disabled.selected_entry_info()["thumbnail_state"]) == Thumbnails.STATE_MISSING
		and not bool(radial_disabled.selected_entry_info()["has_thumbnail"])
		and int(radial_disabled.thumbnail_counters()["cache_misses"]) == 0,
		"Thumbnails option disables probing and keeps glyph fallback")
	radial_disabled.cancel_menu()
	radial_disabled.queue_free()
	await _frames(1)


func _save_fake_thumbnail(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var image := Image.create(EXPECTED_THUMBNAIL_SIZE, EXPECTED_THUMBNAIL_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y in range(32, 96):
		for x in range(32, 96):
			image.set_pixel(x, y, Color(0.78, 0.55, 0.35, 1.0))
	image.save_png(path)


func _check_navigation_rotation_confirm() -> void:
	var v2 := _load_catalog(V2_PROFILES)
	_selected_signal = ""
	_closed_signals = 0
	var radial := _new_radial(v2, {"preview_rotation": true})
	radial.piece_selected.connect(func(profile_id: String) -> void: _selected_signal = profile_id)
	radial.menu_closed.connect(func() -> void: _closed_signals += 1)
	radial.open_menu("roof_slope_2m_26")
	_expect(radial.is_open() and radial.visible and radial.selected_category_id() == "roofs"
		and radial.selected_profile_id() == "roof_slope_2m_26"
		and str(radial.selected_entry_info()["subcategory_label"]) == "Pentes",
		"Opening selects the roof piece and its derived subcategory")
	_expect(radial.is_preview_rotation_enabled() and not radial.preview_is_rendering(),
		"Rotation option is enabled while headless preview reports no live rendering")
	var angle_start := radial.preview_rotation_degrees()
	await _frames(ROTATION_SAMPLE_FRAMES)
	var angle_after := radial.preview_rotation_degrees()
	_expect(angle_start == 0.0 and angle_after >= ROTATION_MIN_DEGREES
		and angle_after <= ROTATION_MAX_DEGREES,
		"Centre preview rotates slowly (~15 deg/s): %.2f deg after %d frames" % [
			angle_after, ROTATION_SAMPLE_FRAMES])
	radial.set_preview_rotation_enabled(false)
	var frozen_angle := radial.preview_rotation_degrees()
	await _frames(12)
	_expect(is_equal_approx(radial.preview_rotation_degrees(), frozen_angle),
		"Rotation option freezes the preview for tests or performance")
	radial.set_preview_rotation_enabled(true)

	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	_expect(radial.handle_input(wheel) and radial.selected_profile_id() != "roof_slope_2m_26",
		"Mouse wheel cycles the piece inside the aimed category")
	radial.select_profile("roof_half_2m_45")
	var half_info := radial.selected_entry_info()
	_expect(radial.selected_profile_id() == "roof_half_2m_45"
		and str(half_info["badge"]).contains("demi-largeur") and str(half_info["pitch"]) == "45°",
		"Variant badge and metadata follow the selected roof profile")
	radial.select_profile("roof_gable_4m_26")
	_expect(str(radial.selected_entry_info()["subcategory_id"]) == "roof_gable",
		"Selecting a gable updates the visible subcategory")
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(220, 0)
	var category_before := radial.selected_category_id()
	_expect(radial.handle_input(motion) and radial.selected_category_id() != category_before
		and v2.contains(radial.selected_profile_id()),
		"Open radial still consumes aimed mouse motion toward another sector")

	var confirm_key := InputEventKey.new()
	confirm_key.physical_keycode = KEY_ENTER
	confirm_key.pressed = true
	radial.select_profile(half_info["id"] as String)
	var expected_confirm := radial.selected_profile_id()
	_expect(expected_confirm == "roof_half_2m_45", "Profile selection before confirm is preserved")
	_expect(radial.handle_input(confirm_key) and not radial.is_open()
		and _selected_signal == expected_confirm and _closed_signals == 1,
		"Keyboard confirm closes the radial and emits the chosen piece")

	var left_click := InputEventMouseButton.new()
	left_click.button_index = MOUSE_BUTTON_LEFT
	left_click.pressed = true
	radial.open_menu("wall")
	radial.select_profile("half_wall")
	_expect(radial.handle_input(left_click) and not radial.is_open() and _selected_signal == "half_wall",
		"Left click still confirms the selected piece")
	var right_click := InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	radial.open_menu("wall")
	var closed_before := _closed_signals
	_expect(radial.handle_input(right_click) and not radial.is_open()
		and _closed_signals == closed_before + 1,
		"Right click still cancels without emitting a piece")
	var escape_key := InputEventKey.new()
	escape_key.physical_keycode = KEY_ESCAPE
	escape_key.pressed = true
	radial.open_menu("wall")
	_expect(radial.handle_input(escape_key) and not radial.is_open(), "Escape still closes the radial")
	var b_key := InputEventKey.new()
	b_key.physical_keycode = KEY_B
	b_key.pressed = true
	radial.open_menu("wall")
	_expect(radial.handle_input(b_key) and not radial.is_open(), "B still closes the radial")
	radial.queue_free()
	await _frames(1)

	var static_radial := _new_radial(v2, {"preview_rotation": false})
	_expect(not static_radial.is_preview_rotation_enabled(),
		"Configure option disables preview rotation")
	static_radial.open_menu("wall")
	await _frames(10)
	_expect(static_radial.preview_rotation_degrees() == 0.0,
		"Disabled preview rotation keeps a fixed angle")
	static_radial.cancel_menu()
	static_radial.queue_free()
	await _frames(1)


func _build_bulk_json(source: Catalog, count: int) -> String:
	var roles: Array[String] = ["foundation", "post", "wall", "door_frame", "floor",
		"stair", "workbench", "roof_slope"]
	var categories: Array[String] = ["foundations", "structure", "walls", "openings",
		"floors", "access", "furniture", "roofs"]
	var templates: Dictionary = {}
	for role: String in roles:
		for raw: Variant in source.ids():
			var candidate := source.profile(str(raw))
			if str(candidate.get("role", "")) == role:
				templates[role] = candidate
				break
	var profiles: Array = []
	for index in count:
		var slot := index % roles.size()
		var role := roles[slot]
		var entry: Dictionary = (templates[role] as Dictionary).duplicate(true)
		entry["id"] = "bulk_piece_%03d" % index
		entry["display_name"] = "Pièce catalogue %03d" % index
		entry["category"] = categories[slot]
		entry["primitive"] = "box"
		entry.erase("convex_colliders")
		entry.erase("opening")
		entry["ground_allowed"] = slot != 7
		entry["anchors"] = [{
			"id": "base",
			"position": [0.0, 0.0, 0.0],
			"normal": [0.0, -1.0, 0.0],
			"tangent": [1.0, 0.0, 0.0],
			"accepts": ["foundation"],
		}]
		if index % 5 == 0:
			entry["subcategory"] = "serie_%d" % (index % 3)
		if index % 7 == 0:
			entry["variant"] = ["A", "B", "C"][index % 3]
		if role == "roof_slope":
			var pitch := 26.0 if index % 2 == 0 else 45.0
			entry["base_size"] = [1.0 if index % 3 == 0 else 2.0, 1.1, 1.0 if index % 4 == 0 else 2.0]
			entry["roof"] = {
				"kind": "slope", "pitch_degrees": pitch, "width_m": entry["base_size"][0],
				"run_m": entry["base_size"][2], "rise_m": 0.9, "thickness_m": 0.12,
			}
		else:
			entry.erase("roof")
		entry.erase("model")
		profiles.append(entry)
	return JSON.stringify({
		"schema_version": 1,
		"settings": source.settings(),
		"profiles": profiles,
	})


func _check_large_catalog() -> void:
	var v2 := _load_catalog(V2_PROFILES)
	var bulk := Catalog.new()
	var load_error := bulk.load_json(_build_bulk_json(v2, 100))
	_expect(load_error == OK and bulk.size() == 100,
		"Synthetic 100-piece catalogue loads through the untouched strict contract")
	var cache_dir := _temp_cache_dir("radial_bulk")
	var radial := Radial.new()
	root.add_child(radial)
	var memory_before := OS.get_static_memory_usage()
	var configure_start := Time.get_ticks_usec()
	var configure_error := radial.configure(bulk, {"cache_dir": cache_dir})
	var configure_ms := _elapsed_ms(configure_start)
	await _frames(1)
	var memory_after = OS.get_static_memory_usage()
	var memory_delta := int(memory_after) - int(memory_before)
	_expect(configure_error == OK, "100-piece radial configures")

	var snapshot_start := Time.get_ticks_usec()
	var snapshot := radial.snapshot()
	var snapshot_ms := _elapsed_ms(snapshot_start)
	var flattened := _flatten_snapshot(snapshot)
	var subcategory_complete := true
	for category: Dictionary in snapshot:
		var grouped := _grouped_ids(category)
		subcategory_complete = subcategory_complete and _same_id_set(grouped, category["entries"])
		for subcategory: Dictionary in category["subcategories"]:
			subcategory_complete = subcategory_complete and not str(subcategory["label"]).is_empty()
	_expect(snapshot.size() == 8 and flattened.size() == 100
		and flattened.duplicate().size() == 100 and subcategory_complete,
		"100-piece snapshot lists every registry profile once across 8 categories and subcategories")
	var metadata_ok := true
	for raw: Variant in bulk.ids():
		var profile_id := str(raw)
		var info := Metadata.build_info(bulk.profile(profile_id))
		metadata_ok = metadata_ok and str(info["id"]) == profile_id \
			and not str(info["dimensions"]).is_empty() and not str(info["subcategory_label"]).is_empty() \
			and not str(info["costs_text"]).is_empty() and not str(info["thumbnail_key"]).is_empty()
	_expect(metadata_ok, "Metadata and thumbnail keys derive for all 100 profiles without a manual list")

	var open_start := Time.get_ticks_usec()
	radial.open_menu("bulk_piece_020")
	var open_ms := _elapsed_ms(open_start)
	var nav_start := Time.get_ticks_usec()
	for step in 200:
		radial.cycle_entry(1)
		var current_id := radial.selected_profile_id()
		if current_id.is_empty():
			_expect(false, "Navigation returned an empty profile")
	var navigation_ms := _elapsed_ms(nav_start)
	await _frames(2)
	var memory_open = OS.get_static_memory_usage()
	_expect(radial.is_open() and not radial.selected_entry_info().is_empty(),
		"100-piece radial opens and navigates with metadata")
	print("MEASURE radial_v2_bulk100: configure=%.2f ms (seuil %.0f), open_menu=%.3f ms (seuil %.0f), snapshot=%.3f ms (seuil %.0f), navigation_200=%.2f ms (seuil %.0f), memory_delta=%d octets (seuil %d), pending=%d" % [
		configure_ms, MAX_CONFIGURE_100_MS, open_ms, MAX_OPEN_100_MS, snapshot_ms,
		MAX_SNAPSHOT_100_MS, navigation_ms, MAX_NAVIGATION_200_MS, memory_delta,
		MAX_MEMORY_DELTA_BYTES, radial.pending_thumbnails()])
	_expect(configure_ms <= MAX_CONFIGURE_100_MS, "100-piece configure <= %.0f ms" % MAX_CONFIGURE_100_MS)
	_expect(open_ms <= MAX_OPEN_100_MS, "100-piece open_menu <= %.0f ms" % MAX_OPEN_100_MS)
	_expect(snapshot_ms <= MAX_SNAPSHOT_100_MS, "100-piece snapshot <= %.0f ms" % MAX_SNAPSHOT_100_MS)
	_expect(navigation_ms <= MAX_NAVIGATION_200_MS,
		"100-piece 200 wheel cycles <= %.0f ms" % MAX_NAVIGATION_200_MS)
	_expect(memory_delta <= MAX_MEMORY_DELTA_BYTES, "100-piece configure memory <= 32 MB")
	var memory_open_delta := int(memory_open) - int(memory_after)
	_expect(memory_open_delta <= MAX_MEMORY_DELTA_BYTES, "100-piece open menu memory <= 32 MB")
	radial.cancel_menu()
	radial.queue_free()
	await _frames(1)


func _elapsed_ms(start_usec: int) -> float:
	return float(Time.get_ticks_usec() - start_usec) / 1000.0


func _grouped_ids(category: Dictionary) -> Array:
	var result: Array = []
	for subcategory: Dictionary in category["subcategories"]:
		for raw: Variant in subcategory["entries"]:
			result.append(str(raw))
	return result


func _group_ids(subcategories: Array) -> Array:
	var result: Array = []
	for subcategory: Dictionary in subcategories:
		result.append(str(subcategory["id"]))
	return result


func _same_id_set(grouped: Array, listed: Array) -> bool:
	if grouped.size() != listed.size():
		return false
	var counts: Dictionary = {}
	for raw: Variant in grouped:
		counts[str(raw)] = int(counts.get(str(raw), 0)) + 1
	for raw: Variant in listed:
		var key := str(raw)
		if int(counts.get(key, 0)) != 1:
			return false
		counts[key] = 0
	return true
