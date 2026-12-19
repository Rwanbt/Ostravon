class_name ConstructionRadialThumbnails
extends RefCounted

## Offscreen thumbnail cache for the construction radial V2.
##
## Each real piece visual (GLB from `profile.model` or the procedural wood kit
## built by ConstructionPieceFactory.build_visual) is rendered once in a
## transparent SubViewport with the shared isometric stage. Thumbnails are
## cached in memory and as PNG files under user:// keyed by a stable profile
## hash, so a profile change invalidates only its own thumbnail.

const Stage = preload("res://ui/construction/construction_radial_stage.gd")
const Metadata = preload("res://ui/construction/construction_radial_metadata.gd")

signal thumbnail_ready(profile_id: String)

const DEFAULT_CACHE_DIR := "user://construction_radial_thumbnails_v2/"
const THUMBNAIL_SIZE := 128
const STATE_MISSING := "missing"
const STATE_QUEUED := "queued"
const STATE_READY := "ready"
const STATE_FAILED := "failed"
const PREWARM_BATCH_PER_FRAME := 2
const CONTENT_SAMPLE_STEP := 4
const CONTENT_ALPHA_THRESHOLD := 0.08
const PNG_SIGNATURE_BYTES: Array[int] = [137, 80, 78, 71, 13, 10, 26, 10]

var _catalog: ConstructionCatalog
var _cache_dir: String
var _rendering_enabled: bool
var _textures: Dictionary[String, Texture2D] = {}
var _states: Dictionary[String, String] = {}
var _queue: Array[String] = []
var _prewarm_pending: Array[String] = []
var _busy := false

var memory_hits := 0
var disk_hits := 0
var cache_misses := 0
var rendered := 0
var render_failures := 0
var render_unavailable := 0
var save_failures := 0
var total_generation_usec := 0
var last_generation_ms := 0.0


func _init(catalog: ConstructionCatalog, cache_dir: String = DEFAULT_CACHE_DIR,
		rendering_enabled: bool = true) -> void:
	_catalog = catalog
	_cache_dir = cache_dir
	_rendering_enabled = rendering_enabled


func set_rendering_enabled(enabled: bool) -> void:
	_rendering_enabled = enabled


func cache_key(profile: Dictionary) -> String:
	return Metadata.thumbnail_hash(profile)


func cache_file_name(profile: Dictionary) -> String:
	return Metadata.thumbnail_file_name(profile)


func cache_path(profile: Dictionary) -> String:
	return _cache_dir.path_join(cache_file_name(profile))


## Returns a ready texture immediately or null while the fallback glyph shows.
## A missing entry is probed on disk, then queued once for offscreen rendering.
func request(profile_id: String, profile: Dictionary) -> Texture2D:
	if _textures.has(profile_id):
		memory_hits += 1
		return _textures[profile_id]
	if _states.has(profile_id):
		return null
	var disk_texture := _load_disk_texture(cache_path(profile))
	if disk_texture != null:
		_textures[profile_id] = disk_texture
		_states[profile_id] = STATE_READY
		disk_hits += 1
		thumbnail_ready.emit(profile_id)
		return disk_texture
	cache_misses += 1
	if not _rendering_enabled or not Stage.rendering_available():
		_states[profile_id] = STATE_FAILED
		render_unavailable += 1
		return null
	_states[profile_id] = STATE_QUEUED
	if not _queue.has(profile_id):
		_queue.append(profile_id)
	return null


## Lazily probes remaining catalogue pieces, a couple per pump, so opening the
## radial never blocks on the whole catalogue.
func prewarm_later(profile_ids: Array) -> void:
	for raw: Variant in profile_ids:
		var profile_id := str(raw)
		if _states.has(profile_id) or _textures.has(profile_id) \
				or _prewarm_pending.has(profile_id):
			continue
		_prewarm_pending.append(profile_id)


## Advances one step of the async pipeline. Call once per frame while open.
func pump(host: Node) -> bool:
	if _busy:
		return false
	if _queue.is_empty():
		return _drain_prewarm_batch()
	if not _rendering_enabled or not Stage.rendering_available() or _catalog == null:
		_fail_queued()
		return false
	var profile_id: String = _queue.pop_front()
	_busy = true
	_generate_next.call_deferred(host, profile_id)
	return true


func state(profile_id: String) -> String:
	return str(_states.get(profile_id, STATE_MISSING))


func cached_texture(profile_id: String) -> Texture2D:
	return _textures.get(profile_id, null)


func pending_count() -> int:
	return _queue.size() + _prewarm_pending.size()


func prewarm_pending_count() -> int:
	return _prewarm_pending.size()


func counters() -> Dictionary:
	var total_ms := float(total_generation_usec) / 1000.0
	return {
		"memory_hits": memory_hits,
		"disk_hits": disk_hits,
		"cache_misses": cache_misses,
		"rendered": rendered,
		"render_failures": render_failures,
		"render_unavailable": render_unavailable,
		"save_failures": save_failures,
		"total_generation_ms": total_ms,
		"average_generation_ms": total_ms / float(rendered) if rendered > 0 else 0.0,
		"last_generation_ms": last_generation_ms,
		"cached_memory": _textures.size(),
		"pending": pending_count(),
	}


func clear_memory_cache() -> void:
	_textures.clear()
	_states.clear()
	_queue.clear()
	_prewarm_pending.clear()


func _drain_prewarm_batch() -> bool:
	if _prewarm_pending.is_empty() or _catalog == null or _busy:
		return false
	var progressed := false
	for step in range(PREWARM_BATCH_PER_FRAME):
		if _prewarm_pending.is_empty():
			break
		var profile_id: String = _prewarm_pending.pop_front()
		if _states.has(profile_id):
			continue
		request(profile_id, _catalog.profile(profile_id))
		progressed = true
	return progressed


func _fail_queued() -> void:
	for profile_id: String in _queue:
		_states[profile_id] = STATE_FAILED
		render_unavailable += 1
	_queue.clear()
	_prewarm_pending.clear()


func _load_disk_texture(path: String) -> Texture2D:
	if not FileAccess.file_exists(path) or not _has_png_signature(path):
		return null
	var image := Image.new()
	if image.load(path) != OK:
		return null
	if image.get_width() != THUMBNAIL_SIZE or image.get_height() != THUMBNAIL_SIZE:
		return null
	image.convert(Image.FORMAT_RGBA8)
	if not _image_has_content(image):
		return null
	return ImageTexture.create_from_image(image)


## Rejects truncated or foreign cache files before the PNG decoder logs errors.
func _has_png_signature(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var header := file.get_buffer(PNG_SIGNATURE_BYTES.size())
	file.close()
	return Array(header) == PNG_SIGNATURE_BYTES


func _image_has_content(image: Image) -> bool:
	for y in range(0, image.get_height(), CONTENT_SAMPLE_STEP):
		for x in range(0, image.get_width(), CONTENT_SAMPLE_STEP):
			if image.get_pixel(x, y).a > CONTENT_ALPHA_THRESHOLD:
				return true
	return false


func _generate_next(host: Node, profile_id: String) -> void:
	var started_usec := Time.get_ticks_usec()
	var viewport := _create_viewport(host)
	var profile := _catalog.profile(profile_id)
	var visual: Node3D = null
	if viewport != null:
		visual = ConstructionPieceFactory.build_visual(profile)
		if not _attach_stage(viewport, visual):
			visual.free()
			visual = null
			_dispose_viewport(host, viewport)
			viewport = null
	if viewport == null:
		_finish_failure(profile_id)
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image: Image = null
	if is_instance_valid(viewport) and viewport.is_inside_tree():
		var texture := viewport.get_texture()
		if texture != null:
			image = texture.get_image()
	_dispose_viewport(host, viewport)
	if image == null or image.is_empty():
		_finish_failure(profile_id)
		return
	image.convert(Image.FORMAT_RGBA8)
	if image.get_width() != THUMBNAIL_SIZE or image.get_height() != THUMBNAIL_SIZE \
			or not _image_has_content(image):
		_finish_failure(profile_id)
		return
	var save_error := _save_thumbnail(image, cache_path(profile))
	if save_error != OK:
		save_failures += 1
	_textures[profile_id] = ImageTexture.create_from_image(image)
	_states[profile_id] = STATE_READY
	rendered += 1
	var elapsed_usec := Time.get_ticks_usec() - started_usec
	total_generation_usec += elapsed_usec
	last_generation_ms = float(elapsed_usec) / 1000.0
	_busy = false
	thumbnail_ready.emit(profile_id)


func _create_viewport(host: Node) -> SubViewport:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var viewport := SubViewport.new()
	viewport.name = "ThumbnailViewport"
	viewport.size = Vector2i(THUMBNAIL_SIZE, THUMBNAIL_SIZE)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(viewport)
	return viewport


func _attach_stage(viewport: SubViewport, visual: Node3D) -> bool:
	var bounds_info := Stage.visual_bounds(visual)
	if not bool(bounds_info["found"]):
		return false
	var camera := Stage.build_camera()
	if not Stage.frame_camera(camera, bounds_info["bounds"], Stage.ISO_ELEVATION_DEGREES,
			Stage.ISO_AZIMUTH_DEGREES, Stage.THUMBNAIL_MARGIN, false):
		camera.free()
		return false
	viewport.add_child(Stage.build_environment())
	for light: DirectionalLight3D in Stage.build_lights():
		viewport.add_child(light)
	viewport.add_child(camera)
	viewport.add_child(visual)
	return true


func _dispose_viewport(host: Node, viewport: SubViewport) -> void:
	if not is_instance_valid(viewport):
		return
	if is_instance_valid(host) and viewport.get_parent() == host:
		host.remove_child(viewport)
	viewport.queue_free()


func _save_thumbnail(image: Image, path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_cache_dir))
	return image.save_png(path)


func _finish_failure(profile_id: String) -> void:
	_states[profile_id] = STATE_FAILED
	render_failures += 1
	_busy = false
