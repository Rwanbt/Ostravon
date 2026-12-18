extends SceneTree

## Real-render verification for the V2 construction radial (run WITHOUT
## --headless, Godot 4.7.2). Generates real transparent RGBA thumbnails from
## the Godot assets, verifies them, measures cold/warm openings and memory,
## then captures the live P0.1.6 scene with the radial open. Usage:
## godot --path <project> --script res://tests/construction_radial_v2_render_test.gd -- --outdir=<abs dir>

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const Radial = preload("res://ui/construction/construction_radial.gd")
const Metadata = preload("res://ui/construction/construction_radial_metadata.gd")
const Preview = preload("res://ui/construction/construction_radial_preview.gd")

const V2_PROFILES := "res://systems/construction/construction_profiles_axis_v2_roof.json"
const P016_SCENE := "res://labs/construction_lab/construction_recette_p016.tscn"
const WINDOW_SIZE := Vector2i(1280, 720)
const FRESH_CACHE_DIR := "user://construction_radial_thumbnails_v2_render_fresh/"
const DEFAULT_CACHE_DIR := "user://construction_radial_thumbnails_v2/"
const THUMBNAIL_SIZE := 128
const CORNER_ALPHA_MAX := 0.02
const MIN_OPAQUE_PIXELS := 300
const MIN_DIFFERENT_PIXELS := 100
const THUMBNAIL_TIMEOUT_FRAMES := 2400
const ROTATION_SAMPLE_SECONDS := 0.5
const MAX_OPEN_WARM_MS := 50.0
const MAX_MEMORY_DELTA_BYTES := 64 * 1024 * 1024

var _checks: int = 0
var _failures: int = 0
var _out_dir: String = ""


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
	create_timer(240.0).timeout.connect(func(): quit(1))
	_out_dir = ProjectSettings.globalize_path("res://").path_join(
		"../../docs/construction-radial-v2-captures").simplify_path()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			_out_dir = arg.trim_prefix("--outdir=")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	root.size = WINDOW_SIZE
	await _frames(3)
	var catalog := Catalog.new()
	_expect(catalog.load_file(V2_PROFILES) == OK and catalog.size() >= 28,
		"V2/P0.1.6 profile catalogue loads for real rendering")

	await _check_cold_thumbnails(catalog)
	_remove_dir_recursive(ProjectSettings.globalize_path(DEFAULT_CACHE_DIR))
	await _capture_p016_scene()
	await _check_warm_cache(catalog)
	print("Construction radial V2 render: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_cold_thumbnails(catalog: Catalog) -> void:
	_remove_dir_recursive(ProjectSettings.globalize_path(FRESH_CACHE_DIR))
	var radial := Radial.new()
	root.add_child(radial)
	var memory_before := OS.get_static_memory_usage()
	var open_start := Time.get_ticks_usec()
	var error := radial.configure(catalog, {"cache_dir": FRESH_CACHE_DIR, "preview_rotation": true})
	var configure_ms := _elapsed_ms(open_start)
	await _frames(1)
	open_start = Time.get_ticks_usec()
	radial.open_menu("roof_slope_2m_26")
	var open_ms := _elapsed_ms(open_start)
	var frames_waited := 0
	while radial.pending_thumbnails() > 0 and frames_waited < THUMBNAIL_TIMEOUT_FRAMES:
		await process_frame
		frames_waited += 1
	var generation_wall_ms := _elapsed_ms(open_start)
	await _frames(2)
	var counters := radial.thumbnail_counters()
	var memory_after = OS.get_static_memory_usage()
	var memory_delta := int(memory_after) - int(memory_before)
	_expect(error == OK and radial.is_open() and radial.preview_is_rendering(),
		"Standalone radial opens with a live centre preview in windowed mode")
	_expect(frames_waited < THUMBNAIL_TIMEOUT_FRAMES and int(counters["pending"]) == 0
		and int(counters["rendered"]) == catalog.size()
		and int(counters["render_failures"]) == 0,
		"All %d piece thumbnails really render offscreen (%d frames)" % [catalog.size(), frames_waited])
	var angle_before := radial.preview_rotation_degrees()
	var sample_start := Time.get_ticks_usec()
	await create_timer(ROTATION_SAMPLE_SECONDS).timeout
	var sample_elapsed := float(Time.get_ticks_usec() - sample_start) / 1000000.0
	var angle_after := radial.preview_rotation_degrees()
	var expected_delta := Preview.ROTATION_DEGREES_PER_SECOND * sample_elapsed
	var measured_delta := angle_after - angle_before
	_expect(measured_delta >= expected_delta * 0.6 and measured_delta <= expected_delta * 1.4,
		"Live centre preview rotates slowly: +%.2f deg in %.2f s (attendu ~%.2f deg)" % [
			measured_delta, sample_elapsed, expected_delta])
	radial.set_preview_rotation_enabled(false)
	await _frames(2)
	var frozen := radial.preview_rotation_degrees()
	await _frames(8)
	_expect(is_equal_approx(radial.preview_rotation_degrees(), frozen),
		"Rotation can be disabled at runtime for tests or performance")
	radial.set_preview_rotation_enabled(true)
	print("MEASURE radial_v2_render_cold: pieces=%d configure=%.2f ms open_menu=%.2f ms generation_wall=%.1f ms total_gen=%.1f ms avg=%.1f ms last=%.1f ms memory_delta=%d octets frames=%d" % [
		catalog.size(), configure_ms, open_ms, generation_wall_ms,
		float(counters["total_generation_ms"]), float(counters["average_generation_ms"]),
		float(counters["last_generation_ms"]), memory_delta, frames_waited])
	_expect(memory_delta <= MAX_MEMORY_DELTA_BYTES, "Real thumbnail cache memory <= 64 MB")

	var images: Dictionary = {}
	var all_valid := true
	for raw: Variant in catalog.ids():
		var profile_id := str(raw)
		var profile := catalog.profile(profile_id)
		var path := radial.thumbnail_cache_path(profile_id)
		var image := _load_png(path)
		var verdict := _verify_thumbnail(image, profile_id, profile, path)
		all_valid = all_valid and verdict["ok"]
		if image != null:
			images[profile_id] = image
	_expect(all_valid, "Every generated thumbnail is a 128x128 RGBA PNG with transparent corners and real content")
	_expect(images.has("roof_slope_2m_26") and images.has("roof_slope_2m_45")
		and _different_pixels(images["roof_slope_2m_26"], images["roof_slope_2m_45"]) >= MIN_DIFFERENT_PIXELS,
		"26 and 45 degree slope thumbnails differ, proving assets are really rendered")
	_expect(ConstructionPieceFactory.uses_model(catalog.profile("workbench"))
		and images.has("workbench")
		and _verify_thumbnail(images["workbench"], "workbench", catalog.profile("workbench"),
			FRESH_CACHE_DIR.path_join(Metadata.thumbnail_file_name(catalog.profile("workbench"))))["ok"],
		"Workbench GLB thumbnail renders from the real model path")
	if images.has("roof_slope_2m_26"):
		var sample := _thumbnail_stats(images["roof_slope_2m_26"])
		print("MEASURE radial_v2_thumbnail_sample: roof_slope_2m_26 size=%dx%d corner_alpha=%.3f opaque_pixels=%d coverage=%.1f%% colors=%d" % [
			THUMBNAIL_SIZE, THUMBNAIL_SIZE, float(sample["corner_alpha"]),
			int(sample["opaque_pixels"]), float(sample["coverage"]) * 100.0,
			int(sample["distinct_colors"])])
	radial.cancel_menu()
	radial.queue_free()
	await _frames(2)
	_remove_dir_recursive(ProjectSettings.globalize_path(FRESH_CACHE_DIR))


func _verify_thumbnail(image: Image, profile_id: String, profile: Dictionary,
		path: String) -> Dictionary:
	if image == null:
		_expect(false, "Thumbnail file missing or unreadable: %s" % profile_id)
		return {"ok": false}
	var stats := _thumbnail_stats(image)
	var expected_name := Metadata.thumbnail_file_name(profile)
	var ok := image.get_width() == THUMBNAIL_SIZE and image.get_height() == THUMBNAIL_SIZE \
		and image.detect_alpha() and float(stats["corner_alpha"]) <= CORNER_ALPHA_MAX \
		and int(stats["opaque_pixels"]) >= MIN_OPAQUE_PIXELS \
		and int(stats["distinct_colors"]) >= 3 \
		and path.get_file() == expected_name
	if not ok:
		print("THUMBNAIL_REJECT %s size=%dx%d alpha=%s corner=%.3f opaque=%d colors=%d file=%s" % [
			profile_id, image.get_width(), image.get_height(), str(image.detect_alpha()),
			float(stats["corner_alpha"]), int(stats["opaque_pixels"]),
			int(stats["distinct_colors"]), path.get_file()])
	return {"ok": bool(ok), "stats": stats}


func _thumbnail_stats(image: Image) -> Dictionary:
	var corner_alpha := 0.0
	var opaque_pixels := 0
	var colors: Dictionary = {}
	var width := image.get_width()
	var height := image.get_height()
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(width - 1, 0), Vector2i(0, height - 1),
			Vector2i(width - 1, height - 1)]:
		corner_alpha = maxf(corner_alpha, image.get_pixelv(corner).a)
	for y in range(0, height, 2):
		for x in range(0, width, 2):
			var color := image.get_pixel(x, y)
			if color.a > 0.5:
				opaque_pixels += 4
				var key := Color(snappedf(color.r, 0.08), snappedf(color.g, 0.08), snappedf(color.b, 0.08))
				colors[key] = true
	var total := float(width * height)
	return {
		"ok": true,
		"corner_alpha": corner_alpha,
		"opaque_pixels": opaque_pixels,
		"coverage": float(opaque_pixels) / maxf(1.0, total),
		"distinct_colors": colors.size(),
	}


func _load_png(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	if image.load(path) != OK:
		return null
	return image


func _different_pixels(first: Image, second: Image) -> int:
	if first == null or second == null or first.get_size() != second.get_size():
		return 0
	var count := 0
	for y in range(0, first.get_height(), 2):
		for x in range(0, first.get_width(), 2):
			var a := first.get_pixel(x, y)
			var b := second.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a) > 0.2:
				count += 2
	return count


func _capture_p016_scene() -> void:
	var packed := load(P016_SCENE) as PackedScene
	_expect(packed != null, "P0.1.6 review scene loads for real radial captures")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(10)
	scene.call("_apply_control_mode", "FREE_CAMERA")
	scene.set_process(false)
	for node_name: String in ["_preview", "_snap_marker", "_grid_mesh"]:
		var node: Variant = scene.get(node_name)
		if node is Node3D:
			(node as Node3D).visible = false
	var rig := scene.get("_rig") as Node3D
	if rig != null:
		var camera_position := Vector3(0.0, 17.0, -19.0)
		var target := Vector3(0.0, 1.5, -3.0)
		rig.global_position = camera_position
		var direction := target - camera_position
		scene.set("_yaw", atan2(-direction.x, -direction.z))
		scene.set("_pitch", asin(direction.normalized().y))
		scene.call("_apply_look")
	var radial := scene.get("_radial") as ConstructionRadial
	_expect(radial != null, "P0.1.6 scene embeds the V2 radial")
	if radial == null:
		scene.queue_free()
		await _frames(2)
		return
	var roof_entries := _roof_entries(radial)
	var default_piece := "roof_slope_2m_26" if roof_entries.has("roof_slope_2m_26") else str(roof_entries[0])
	var open_start := Time.get_ticks_usec()
	radial.open_menu(default_piece)
	var open_ms := _elapsed_ms(open_start)
	_expect(radial.is_open() and radial.preview_is_rendering(),
		"P016 radial opens with live 3D centre preview over the review scene")
	await _frames(1)
	await RenderingServer.frame_post_draw
	var fallback_image := root.get_texture().get_image()
	_save_capture(fallback_image, "v2_radial_fallback.png")
	_expect(_non_blank(fallback_image), "Fallback capture (glyph thumbnails before generation) renders")
	var frames_waited := 0
	while radial.pending_thumbnails() > 0 and frames_waited < THUMBNAIL_TIMEOUT_FRAMES:
		await process_frame
		frames_waited += 1
	await _frames(4)
	var counters := radial.thumbnail_counters()
	var ready_ms := _elapsed_ms(open_start)
	_expect(frames_waited < THUMBNAIL_TIMEOUT_FRAMES and int(counters["pending"]) == 0
		and int(counters["rendered"]) >= 1,
		"P016 radial really generated its thumbnails (%d rendered in %d frames)" % [
			int(counters["rendered"]), frames_waited])
	var snapshot_start := Time.get_ticks_usec()
	var snapshot := radial.snapshot()
	var snapshot_ms := _elapsed_ms(snapshot_start)
	var overview_image := await _capture_frame()
	_save_capture(overview_image, "v2_radial_overview.png")
	_expect(_non_blank(overview_image), "Radial overview capture renders")
	_expect(snapshot.size() >= 8, "P016 radial snapshot exposes the 8 categories")

	var variant_id := _find_roof_matching(radial, roof_entries, func(info: Dictionary) -> bool:
		return str(info["badge"]).contains("demi-largeur"))
	var variant_image := await _capture_frame()
	_save_capture(variant_image, "v2_radial_roof_variant.png")
	var variant_info := radial.selected_entry_info()
	_expect(_non_blank(variant_image) and str(variant_info["badge"]).contains("demi-largeur"),
		"Roof variant capture shows badge '%s'" % str(variant_info["badge"]))

	var subcategory_id := _find_roof_matching(radial, roof_entries, func(info: Dictionary) -> bool:
		return str(info["subcategory_id"]) != "roof_slope")
	var subcategory_image := await _capture_frame()
	_save_capture(subcategory_image, "v2_radial_roof_subcategory.png")
	var subcategory_info := radial.selected_entry_info()
	_expect(_non_blank(subcategory_image)
		and str(subcategory_info["subcategory_id"]) != "roof_slope",
		"Roof subcategory capture shows '%s' (%s)" % [
			str(subcategory_info["subcategory_label"]), str(subcategory_id)])

	var workbench_selected := radial.select_profile("workbench")
	var glb_image := await _capture_frame()
	_save_capture(glb_image, "v2_radial_glb_workbench.png")
	var glb_info := radial.selected_entry_info()
	_expect(_non_blank(glb_image) and workbench_selected
		and bool(glb_info["has_thumbnail"]) and str(glb_info["costs_text"]) == Metadata.COSTS_PLACEHOLDER,
		"GLB workbench capture shows real thumbnail, centre preview and costs placeholder")
	print("MEASURE radial_v2_render_p016: open_menu=%.3f ms ready=%.1f ms frames=%d rendered=%d disk_hits=%d memory_hits=%d misses=%d total_gen=%.1f ms avg=%.1f ms snapshot=%.3f ms" % [
		open_ms, ready_ms, frames_waited, int(counters["rendered"]), int(counters["disk_hits"]),
		int(counters["memory_hits"]), int(counters["cache_misses"]),
		float(counters["total_generation_ms"]), float(counters["average_generation_ms"]),
		snapshot_ms])
	for capture: String in ["v2_radial_fallback.png", "v2_radial_overview.png",
			"v2_radial_roof_variant.png", "v2_radial_roof_subcategory.png",
			"v2_radial_glb_workbench.png"]:
		_expect(FileAccess.file_exists(_out_dir.path_join(capture)), "Capture written: %s" % capture)
	radial.cancel_menu()
	scene.queue_free()
	await _frames(4)


func _roof_entries(radial: ConstructionRadial) -> Array:
	for category: Dictionary in radial.snapshot():
		if str(category["id"]) == "roofs":
			return category["entries"]
	return []


func _find_roof_matching(radial: ConstructionRadial, roof_entries: Array,
		predicate: Callable) -> String:
	var fallback := str(roof_entries[0]) if not roof_entries.is_empty() else ""
	for raw: Variant in roof_entries:
		var profile_id := str(raw)
		if not radial.select_profile(profile_id):
			continue
		if bool(predicate.call(radial.selected_entry_info())):
			return profile_id
	if not fallback.is_empty():
		radial.select_profile(fallback)
	return fallback


func _capture_frame() -> Image:
	await _frames(6)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _save_capture(image: Image, file_name: String) -> void:
	if image != null:
		image.save_png(_out_dir.path_join(file_name))


func _check_warm_cache(catalog: Catalog) -> void:
	var radial := Radial.new()
	root.add_child(radial)
	var memory_before := OS.get_static_memory_usage()
	radial.configure(catalog, {"cache_dir": DEFAULT_CACHE_DIR, "preview_rotation": false})
	await _frames(1)
	var open_start := Time.get_ticks_usec()
	radial.open_menu("roof_slope_2m_45")
	var open_ms := _elapsed_ms(open_start)
	await _frames(3)
	var counters := radial.thumbnail_counters()
	var memory_after = OS.get_static_memory_usage()
	_expect(int(counters["disk_hits"]) >= 8 and int(counters["rendered"]) == 0,
		"Warm opening reads cached PNG thumbnails from disk without re-rendering (%d disk hits)" % int(counters["disk_hits"]))
	print("MEASURE radial_v2_render_warm: open_menu=%.3f ms disk_hits=%d memory_hits=%d misses=%d memory_delta=%d octets" % [
		open_ms, int(counters["disk_hits"]), int(counters["memory_hits"]),
		int(counters["cache_misses"]), int(memory_after) - int(memory_before)])
	_expect(open_ms <= MAX_OPEN_WARM_MS, "Warm open_menu <= %.0f ms" % MAX_OPEN_WARM_MS)
	radial.cancel_menu()
	radial.queue_free()
	await _frames(2)


func _elapsed_ms(start_usec: int) -> float:
	return float(Time.get_ticks_usec() - start_usec) / 1000.0


func _non_blank(image: Image) -> bool:
	if image == null or image.get_width() < 800 or image.get_height() < 600:
		return false
	var colors: Dictionary = {}
	var luminance_sum := 0.0
	var width := image.get_width()
	var height := image.get_height()
	for y in range(0, height, 24):
		for x in range(0, width, 24):
			var color := image.get_pixel(x, y)
			var key := Color(snappedf(color.r, 0.05), snappedf(color.g, 0.05), snappedf(color.b, 0.05))
			colors[key] = true
			luminance_sum += color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722
	var samples := float(int(ceil(width / 24.0)) * int(ceil(height / 24.0)))
	return colors.size() >= 8 and luminance_sum / maxf(1.0, samples) > 0.08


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
