extends "res://systems/character/groom/groom_backend.gd"
## Diagnostic consumer of the common GroomBackend contract. Guide lines are
## deliberately not production hair cards, nor a skin coverage overlay.
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Colliders = preload("res://systems/character/groom/anatomy/body_colliders.gd")
const Dynamics = preload("res://systems/character/groom/simulation/guide_dynamics.gd")
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Expansion = preload("res://systems/character/groom/rendering/follicle_expansion.gd")
const SkinSurface = preload("res://systems/character/groom/anatomy/body_skin_surface.gd")
const FiberMesh = preload("res://systems/character/groom/rendering/fiber_preview_mesh.gd")
const HairMaterial = preload("res://systems/character/groom/rendering/hair_fiber_material.gd")
const HairAdvanced = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
const CORE_LEGACY = preload("res://systems/character/groom/rendering/scalp_core.gdshader")
const CORE_COHERENT = preload("res://systems/character/groom/rendering/scalp_core_coherent.gdshader")
const VolumeMesh = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const ScalpPreview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
const MacroMotion = preload("res://systems/character/groom/rendering/scalp_ribbon_macro_motion.gd")
const GuideMotion = preload("res://systems/character/groom/rendering/scalp_ribbon_guide_motion.gd")
const RibbonCache = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_cache.gd")
const LodVolume = preload("res://systems/character/groom/rendering/scalp_lod_volume_preview.gd")
const FiberLod = preload("res://systems/character/groom/rendering/scalp_fiber_lod.gd")
const AttachedExpansion = preload("res://systems/character/groom/rendering/attached_follicle_expansion.gd")
const AccessoryPreview = preload("res://systems/character/groom/rendering/guide_accessory_preview.gd")
var body: MeshInstance3D
var node: MeshInstance3D
var root_set: Roots = Roots.new()
var fitted: Dictionary = {}
var body_colliders: Colliders = Colliders.new()
var dynamics: Dynamics = Dynamics.new()
var colliders: Array[Dictionary] = []
var posed_curves: Dictionary[int, PackedVector3Array] = {}
var expanded_curves: Dictionary[int,PackedVector3Array] = {}
var _expansion: Expansion = Expansion.new()
var _neutral_roots: Dictionary = {}
var _expansion_ids: Array[int] = []
var _dense_preview: bool = false
var _blend_preview: bool = false
var _expansion_suspended: bool = false
var _expansion_dirty: bool = false
var _profiles: Dictionary = {}
var _groups: Dictionary = {}
var _accessories: Dictionary = {}
var _volume_options: Dictionary = {}
var _anatomical_preview: bool = false
var _lod_level: int = FiberLod.REFERENCE
var _flow_strength: float = 0.0
var _drape_transport: float = 0.0
var _lock_transport: float = 0.0
var _lock_spread: float = 0.0
var _part_binding: bool = false
var _part_density: float = 0.0
var _dense_contact_review: bool = false
var _hairline_density_bias: float = 0.0
var _front_volume: float = 0.0
var _front_band_bias: float = 0.0
var _hairline_irregularity: float = 0.0
var _hairline_taper: float = 0.0
var _micro_clump: float = 0.0
var _micro_radius_m: float = 0.006
var _micro_flyaway: float = 0.0
var _scalp_preview: ScalpPreview = ScalpPreview.new()
var _rest_curves: Dictionary[int, PackedVector3Array] = {}
var _parameters: Dictionary = {}
var _morphs: Dictionary = {}
var _frame: PoseFrame
var _needs_refit: bool = true
# Dedicated rigid avatar backend only: no solver or collider diagnostics.
# Studio instances keep their original full pose/contact path.
var rigid_avatar_only: bool = false
var initial_shape_arrays: Array = []
var _simulation: bool = false
var _selection: Array[int] = []
var _group_preview: bool = false
var _material: StandardMaterial3D
var fiber_node: MeshInstance3D
var _studio_tint := preload("res://systems/character/groom/rendering/studio_ribbon_tint.gd").new()
var _ribbon_node: Node3D
var _ribbon_materials: Array[ShaderMaterial] = []
var _ribbon_source_token: int = 0
var _ribbon_metrics: Dictionary = {}
var _ribbon_cache: RibbonCache = RibbonCache.new()
var _guide_motion: GuideMotion
var _macro_motion: MacroMotion
var macro_motion_metrics: Dictionary = {}
var _macro_guide_visible: bool = true
var ribbon_motion_requested: bool = false
var ribbon_motion_metrics: Dictionary = {}
var _ribbon_coverage_enabled: bool = false
var _ribbon_shadows_enabled: bool = false
var _ribbon_coverage: Dictionary = {}
var _ribbon_coverage_token: int = 0
var fiber_material: StandardMaterial3D
var hair_material: ShaderMaterial
var advanced_hair_material: ShaderMaterial
var _advanced_hair: bool = false
var _coherent_core: bool = false
var _occlusion_strength: float = 0.0
var _hdr_tau: bool = false
var _optical_status: Dictionary = {}
var _hair_shader: bool = false
var _skin_surface: ShaderMaterial
var _scalp_strength: float = 0.0
var _scalp_detail_enabled: bool = true
var scalp_coverage_stats: Dictionary = {}
var fiber_stats: Dictionary = {}
var accessory_preview: AccessoryPreview = AccessoryPreview.new()
var _fiber_preview: bool = false
var _fibers_per_root: int = 4
var _fiber_visual_scale: float = 1.0
var _fiber_dirty: bool = true
var error: String = ""

func bind(new_body: MeshInstance3D, _surface: ShaderMaterial) -> bool:
	if new_body == null or FileAccess.get_sha256(Roots.CANONICAL_PATH)!=Set.TABLE_SHA256 or not root_set.load_canonical(new_body.mesh):
		return false
	body = new_body
	_skin_surface = _surface
	var neutral: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_neutral_roots = SkinSurface.evaluate_roots(neutral,root_set.triangles,root_set.weights)
	if _neutral_roots.is_empty():
		return false
	node = MeshInstance3D.new()
	node.name = "GroomGuidePreview"
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	node.material_override = _material
	body.add_child(node)
	fiber_node = MeshInstance3D.new()
	fiber_node.name = "GroomFiberPreview"
	fiber_material = StandardMaterial3D.new()
	fiber_material.albedo_color = Color("#39251b")
	fiber_material.vertex_color_use_as_albedo = true
	fiber_material.roughness = 0.58
	fiber_material.metallic_specular = 0.25
	fiber_material.anisotropy_enabled = true
	fiber_material.anisotropy = 0.65
	hair_material = HairMaterial.create(fiber_material.albedo_color)
	advanced_hair_material = HairAdvanced.create(fiber_material.albedo_color)
	fiber_node.material_override = fiber_material
	fiber_node.hide()
	body.add_child(fiber_node)
	accessory_preview.bind(body)
	_needs_refit = true
	return true

## Immutable neutral canonical positions for deterministic author-guide sampling.
func canonical_neutral_positions() -> PackedVector3Array:
	return _neutral_roots.get("positions",PackedVector3Array()).duplicate()

func apply(document: GroomDocument, morphs: Dictionary) -> bool:
	_release_ribbon_motion()
	if not is_instance_valid(body) or document == null or not document.uses_curves():
		return false
	if fitted.is_empty() or morphs!=_morphs:
		var candidate: Dictionary = root_set.evaluate(body,initial_shape_arrays)
		if candidate.is_empty():
			return false
		fitted = candidate
		_morphs = morphs.duplicate()
		_needs_refit = true
	_rest_curves.clear()
	for id: int in document.curves.ids():
		_rest_curves[id] = document.curves.points(id)
	var ids: Array[int] = document.curves.ids()
	var profiles: Dictionary = {}
	var groups: Dictionary = {}
	for id: int in ids:
		profiles[id] = document.curves.profile_for(id)
		groups[id] = document.curves.group_of(id)
	var accessories: Dictionary = document.curves.accessories()
	var changed: bool = ids!=_expansion_ids or (_blend_preview and (profiles!=_profiles or groups!=_groups or (not _volume_options.is_empty() and accessories!=_accessories)))
	_accessories = accessories
	_expansion_ids = ids
	_profiles = profiles
	_groups = groups
	_expansion_dirty = _expansion_dirty or changed
	if not _expansion_suspended and _expansion_dirty and not _configure_expansion():
		return false
	_parameters = document.curves.parameters()
	accessory_preview.set_records(_accessories)
	_simulation = false
	error = ""
	return true

func enable_simulation(document: GroomDocument, selected: Array[int], surface: PickSurface = null, attachment: Dictionary = {}) -> bool:
	if rigid_avatar_only:
		return false
	if _frame == null or colliders.is_empty() or document == null or not document.uses_curves() or not dynamics.configure(document.curves,fitted,selected):
		return false
	if surface!=null and not dynamics.enable_static_surface(surface):
		return false
	if not attachment.is_empty() and not dynamics.enable_attachment(attachment):
		return false
	if not dynamics.reset(_frame):
		dynamics.disable_static_surface()
		dynamics.disable_attachment()
		return false
	if ribbon_motion_requested and surface==null and attachment.is_empty():
		_prepare_ribbon_motion(selected)
	_simulation = true
	_update_simulated_curves()
	if ribbon_motion_active():
		_sync_hair_occlusion()
		_sync_scalp_coverage()
	_rebuild()
	return true

## Use an independent BVH: brush picking remains attached to the rest mesh.
func enable_posed_simulation(document: GroomDocument, selected: Array[int], attachment: Dictionary = {}) -> bool:
	if rigid_avatar_only:
		return false
	if _frame==null or document==null or not document.uses_curves():
		return false
	var surface := PickSurface.new()
	if not surface.fit(body) or not surface.prepare_skin(body,_frame):
		return false
	if not dynamics.configure(document.curves,fitted,selected):
		return false
	if not attachment.is_empty() and not dynamics.enable_attachment(attachment):
		return false
	if not dynamics.enable_posed_surface(surface,root_set.triangles,root_set.weights):
		return false
	if not dynamics.reset(_frame):
		dynamics.disable_posed_surface()
		dynamics.disable_attachment()
		return false
	_simulation = true
	_update_simulated_curves()
	_rebuild()
	return true

func stop_simulation() -> void:
	_release_ribbon_motion()
	_simulation = false
	dynamics.disable_static_surface()
	dynamics.disable_posed_surface()
	dynamics.disable_attachment()
	if _frame != null:
		_update_rest_curves(_frame)
		_rebuild()

func simulating() -> bool:
	return _simulation

func _configure_expansion() -> bool:
	if _expansion_ids.is_empty():
		_expansion_dirty = false
		return true
	var ok: bool
	if _blend_preview:
		ok = _expansion.configure_blend(_neutral_roots.positions,_neutral_roots.normals,_expansion_ids,_profiles,_blend_labels())
	else:
		ok = _expansion.configure(_neutral_roots.positions,_neutral_roots.normals,_expansion_ids)
	_expansion_dirty = not ok
	return ok

## Accessory membership is an independent partition of the authored groups.
func _blend_labels() -> Dictionary:
	if _volume_options.is_empty() or _accessories.is_empty():
		return _groups
	var memberships: Dictionary = {}
	for id: int in _accessories:
		for member: int in _accessories[id].members:
			memberships[member] = id
	var partitions: Dictionary = {}
	var labels: Dictionary = {}
	for id: int in _expansion_ids:
		var key := Vector2i(_groups.get(id,-1),memberships.get(id,-1))
		if not partitions.has(key):
			partitions[key] = partitions.size()
		labels[id] = partitions[key]
	return labels


## Dense interpolation is an authoring preview, not a per-pointer-event job.
## Defer its rebuild until the edit transaction closes.
func suspend_blend_preview(suspended: bool) -> bool:
	if macro_motion_active():
		stop_simulation()
	if (not _blend_preview and not _fiber_preview) or _expansion_suspended==suspended:
		return true
	_expansion_suspended = suspended
	if not suspended and _expansion_dirty and not _configure_expansion():
		return false
	_update_expansion()
	_rebuild()
	return true

func set_blend_preview(enabled: bool) -> bool:
	var previous: bool = _blend_preview
	_blend_preview = enabled
	_expansion_suspended = false
	if not _configure_expansion():
		_blend_preview = previous
		return false
	_update_expansion()
	_rebuild()
	return true

func set_fiber_preview(enabled: bool, fibers_per_root: int = 4, visual_scale: float = 1.0, volume_options: Dictionary = {}, anatomical: bool = false, flow_strength: float = 0.0, density_bias: float = 0.0, regional_taper: float = 0.0, clump_strength: float = 0.0, clump_radius_m: float = 0.006, flyaway: float = 0.0, lod_level: int = FiberLod.REFERENCE, front_volume: float = 0.0, front_band_bias: float = 0.0, hairline_irregularity: float = 0.0, drape_transport: float = 0.0, lock_transport: float = 0.0, dense_contact_review: bool = false,lock_spread: float = 0.0,part_binding: bool = false,part_density: float = 0.0) -> bool:
	if not is_finite(lock_spread) or lock_spread<0.0 or lock_spread>1.0 or (lock_spread>0.0 and lock_transport<=0.0):
		return false
	if not is_finite(part_density) or part_density<0.0 or part_density>1.0 or (part_density>0.0 and not part_binding):
		return false
	if part_binding and (not anatomical or lock_transport!=1.0 or lock_spread<=0.0 or flow_strength>0.0 or clump_strength>0.0 or flyaway>0.0 or lod_level not in [FiberLod.REFERENCE,FiberLod.GPU_RIBBON]):
		return false
	var offline_contact: bool = dense_contact_review and lod_level==FiberLod.GPU_RIBBON and lock_transport==1.0 and lock_spread>0.0
	var contact_cap: int = ScalpPreview.MAX_OFFLINE_CONTACT_ROOTS if offline_contact else ScalpPreview.MAX_CONTACT_REVIEW_ROOTS
	if dense_contact_review and (not anatomical or lock_transport<=0.0 or fibers_per_root*Roots.CANONICAL_COUNT>contact_cap or clump_strength>0.0 or flyaway>0.0 or (lod_level!=FiberLod.REFERENCE and not offline_contact)):
		return false
	if not is_finite(lock_transport) or lock_transport<0.0 or lock_transport>1.0 or (lock_transport>0.0 and (not anatomical or drape_transport>0.0 or flow_strength>0.0 or lod_level in [FiberLod.GPU_RIBBON_COILS,FiberLod.GPU_RIBBON_COMPACT_COILS])):
		return false
	if not is_finite(drape_transport) or drape_transport<0.0 or drape_transport>1.0 or (drape_transport>0.0 and (not anatomical or flow_strength>0.0 or lod_level in [FiberLod.GPU_RIBBON_COILS,FiberLod.GPU_RIBBON_COMPACT_COILS])):
		return false
	if (not FiberLod.valid_level(lod_level) and not FiberLod.is_gpu(lod_level)) or (lod_level != FiberLod.REFERENCE and not anatomical):
		return false
	if not is_finite(front_volume) or front_volume<0.0 or front_volume>1.0 or not is_finite(front_band_bias) or front_band_bias<0.0 or front_band_bias>1.0 or not is_finite(hairline_irregularity) or hairline_irregularity<0.0 or hairline_irregularity>1.0 or (not anatomical and (front_volume>0.0 or front_band_bias>0.0 or hairline_irregularity>0.0)):
		return false
	if not is_finite(clump_strength) or clump_strength<0.0 or clump_strength>1.0 or not is_finite(clump_radius_m) or clump_radius_m<0.003 or clump_radius_m>0.012 or not is_finite(flyaway) or flyaway<0.0 or flyaway>1.0 or (not anatomical and (clump_strength>0.0 or flyaway>0.0)):
		return false
	if not is_finite(density_bias) or density_bias<0.0 or density_bias>1.0 or not is_finite(regional_taper) or regional_taper<0.0 or regional_taper>1.0 or (not anatomical and (density_bias>0.0 or regional_taper>0.0)):
		return false
	if not is_finite(flow_strength) or flow_strength<0.0 or flow_strength>1.0 or (flow_strength>0.0 and not anatomical):
		return false
	if anatomical and volume_options.is_empty():
		return false
	var maximum: int = FiberMesh.MAX_FIBERS if volume_options.is_empty() else VolumeMesh.MAX_FIBERS
	if anatomical:
		maximum = VolumeMesh.MAX_INDEPENDENT_ROOTS/Roots.CANONICAL_COUNT
	if fibers_per_root<1 or fibers_per_root>maximum or not is_finite(visual_scale) or visual_scale<1.0 or visual_scale>4.0:
		return false
	if macro_motion_active():
		stop_simulation()
	_release_ribbon_motion()
	var previous: Dictionary = _volume_options
	_volume_options = volume_options.duplicate(true) if enabled else {}
	if _blend_preview and previous.is_empty()!=_volume_options.is_empty():
		if not _configure_expansion():
			_volume_options = previous
			return false
		_update_expansion()
	if enabled and not anatomical:
		_scalp_preview.invalidate_cache()
	_fiber_preview = enabled
	_anatomical_preview = enabled and anatomical
	_lod_level = lod_level if _anatomical_preview else FiberLod.REFERENCE
	_flow_strength = flow_strength if _anatomical_preview else 0.0
	_drape_transport = drape_transport if _anatomical_preview else 0.0
	_lock_transport = lock_transport if _anatomical_preview else 0.0
	_lock_spread = lock_spread if _anatomical_preview else 0.0
	_part_binding = part_binding and _anatomical_preview
	_part_density = part_density if _anatomical_preview else 0.0
	_dense_contact_review = dense_contact_review and _anatomical_preview
	_hairline_density_bias = density_bias if _anatomical_preview else 0.0
	_front_volume = front_volume if _anatomical_preview else 0.0
	_front_band_bias = front_band_bias if _anatomical_preview else 0.0
	_hairline_irregularity = hairline_irregularity if _anatomical_preview else 0.0
	_hairline_taper = regional_taper if _anatomical_preview else 0.0
	_micro_clump = clump_strength if _anatomical_preview else 0.0
	_micro_radius_m = clump_radius_m
	_micro_flyaway = flyaway if _anatomical_preview else 0.0
	if not enabled and is_instance_valid(fiber_node):
		fiber_node.mesh = null
		_clear_ribbon()
		fiber_stats.clear()
	_fibers_per_root = fibers_per_root
	_fiber_visual_scale = visual_scale
	_fiber_dirty = true
	_rebuild()
	return not enabled or _simulation or not fiber_stats.is_empty()

func set_fiber_color(color: Color) -> void:
	if fiber_material==null or hair_material==null:
		return
	set_hair_settings({"color":color})


## Material-only operations: no mesh rebuild, document change or pose update.
func set_hair_shader(enabled: bool) -> bool:
	if not is_instance_valid(fiber_node) or hair_material==null:
		return false
	_hair_shader = enabled
	_sync_fiber_material()
	_sync_hair_occlusion()
	return true


func set_advanced_hair(enabled: bool) -> bool:
	if not is_instance_valid(fiber_node) or advanced_hair_material==null or hair_material==null:
		return false
	_advanced_hair = enabled
	return set_hair_shader(_hair_shader)


## Bounded secondary motion, independent of the diagnostic XPBD solver.
## A rigid rotation around each source first edge preserves every segment.
func macro_motion_active() -> bool:
	return _macro_motion!=null and is_instance_valid(_ribbon_node)

func enable_macro_motion() -> bool:
	if _simulation or _frame==null or _fiber_dirty or _expansion_suspended or not _fiber_preview or not is_instance_valid(_ribbon_node) or not FiberLod.is_gpu(_lod_level) or not _accessories.is_empty() or RenderingServer.get_current_rendering_method()!="forward_plus":
		return false
	for group: Variant in _groups.values():
		if int(group)>=0:
			return false
	var source: Dictionary = _scalp_preview.source_data(_ribbon_source_token)
	if source.is_empty() or not source.pin_fractions.is_empty():
		return false
	var motion := MacroMotion.new()
	if not motion.configure(_frame.skin_transform(&"head").orthonormalized()):
		return false
	_macro_motion = motion
	_simulation = true
	for material: ShaderMaterial in _ribbon_materials:
		material.set_shader_parameter("macro_motion_enabled",true)
		material.set_shader_parameter("macro_motion_angle",0.0)
	for child: Node in _ribbon_node.get_children():
		if child is MultiMeshInstance3D:
			# Source lengths <=1 m and angle <=0.12 rad.
			child.multimesh.custom_aabb = _ribbon_metrics.bounds.grow(0.121)
			child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_instance_valid(_ribbon_coverage.get("node")):
		_ribbon_coverage.node.hide()
	_sync_hair_occlusion()
	# Root coverage is a skin-UV bake. Roots remain rigidly anchored;
	# unlike the 3D rest density, that texture is still valid.
	_macro_guide_visible = node.visible
	node.hide()
	macro_motion_metrics = motion.metrics()
	return true

func _advance_macro_motion(frame: PoseFrame) -> bool:
	if not macro_motion_active() or _fiber_dirty or _expansion_suspended or not _fiber_preview or _scalp_preview.source_data(_ribbon_source_token).is_empty():
		return false
	if not _macro_motion.update(frame.skin_transform(&"head").orthonormalized(),frame.delta_seconds):
		return false
	_ribbon_node.transform = _macro_motion.rigid_transform()
	for material: ShaderMaterial in _ribbon_materials:
		material.set_shader_parameter("macro_motion_angle",_macro_motion.angle())
	macro_motion_metrics = _macro_motion.metrics()
	return true

func _release_macro_motion() -> void:
	if _macro_motion==null:
		return
	if is_instance_valid(_ribbon_node):
		_ribbon_node.transform = Transform3D.IDENTITY
		for child: Node in _ribbon_node.get_children():
			if child is MultiMeshInstance3D:
				child.multimesh.custom_aabb = _ribbon_metrics.bounds
	for material: ShaderMaterial in _ribbon_materials:
		material.set_shader_parameter("macro_motion_enabled",false)
		material.set_shader_parameter("macro_motion_angle",0.0)
	_macro_motion = null
	_simulation = false
	macro_motion_metrics = {}
	node.visible = _macro_guide_visible
	_sync_ribbon_shadows()

## Experimental capsule-mode motion only. All source knots and GPU buffers
## remain resident; a sparse guide residual texture changes each pose.
func ribbon_motion_active() -> bool:
	return _guide_motion!=null and is_instance_valid(_ribbon_node)

func _prepare_ribbon_motion(selected: Array[int]) -> bool:
	_release_ribbon_motion()
	if _fiber_dirty or _expansion_suspended or not _fiber_preview or not is_instance_valid(_ribbon_node) or not FiberLod.is_gpu(_lod_level) or not _accessories.is_empty() or RenderingServer.get_current_rendering_method()!="forward_plus":
		return false
	for group: Variant in _groups.values():
		if int(group)>=0:
			return false
	var source: Dictionary = _scalp_preview.source_data(_ribbon_source_token)
	if source.is_empty():
		return false
	var rest: Dictionary = {}
	for id: int in selected:
		rest[id] = dynamics.points(id)
	var motion := GuideMotion.new()
	if not motion.prepare(source.curves,rest,_frame.skin_transform(&"head").orthonormalized(),source.pin_fractions):
		return false
	_guide_motion = motion
	var uniforms: Dictionary = motion.uniforms()
	for material: ShaderMaterial in _ribbon_materials:
		for key: String in uniforms:
			material.set_shader_parameter(key,uniforms[key])
	for child: Node in _ribbon_node.get_children():
		if child is MultiMeshInstance3D:
			child.multimesh.custom_aabb = _ribbon_metrics.bounds.grow(0.35)
			child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_instance_valid(_ribbon_coverage.get("node")):
		_ribbon_coverage.node.hide()
	_sync_hair_occlusion_disabled_for_motion()
	ribbon_motion_metrics = motion.metrics()
	return true

func _sync_hair_occlusion_disabled_for_motion() -> void:
	# Static optical density is not spatially valid for moving fibres.
	for material: ShaderMaterial in _ribbon_materials:
		material.set_shader_parameter("density_valid",false)

func _advance_ribbon_motion() -> bool:
	if not ribbon_motion_active() or _fiber_dirty or _scalp_preview.source_data(_ribbon_source_token).is_empty():
		return false
	var current: Dictionary = {}
	for id: int in dynamics.ids():
		current[id] = dynamics.points(id)
	if not _guide_motion.update(current,_frame.skin_transform(&"head").orthonormalized()):
		return false
	_ribbon_node.transform = _guide_motion.rigid_transform()
	var uniforms: Dictionary = _guide_motion.uniforms()
	for material: ShaderMaterial in _ribbon_materials:
		for key: String in uniforms:
			material.set_shader_parameter(key,uniforms[key])
		material.set_shader_parameter("density_valid",false)
	ribbon_motion_metrics = _guide_motion.metrics()
	return true

func _release_ribbon_motion() -> void:
	_release_macro_motion()
	if _guide_motion==null:
		return
	if is_instance_valid(_ribbon_node):
		_ribbon_node.transform = Transform3D.IDENTITY
		for child: Node in _ribbon_node.get_children():
			if child is MultiMeshInstance3D:
				child.multimesh.custom_aabb = _ribbon_metrics.bounds
		for material: ShaderMaterial in _ribbon_materials:
			material.set_shader_parameter("guide_motion_enabled",false)
			material.set_shader_parameter("guide_motion_map",null)
			material.set_shader_parameter("guide_motion_delta",null)
	_guide_motion = null
	ribbon_motion_metrics = {}
	_sync_ribbon_shadows()

func _clear_ribbon() -> void:
	_release_ribbon_motion()
	_clear_ribbon_coverage()
	_ribbon_cache.clear()
	_ribbon_node = null
	_ribbon_materials.clear()
	_ribbon_source_token = 0
	_ribbon_metrics.clear()

## Explicit authoring-time prebuild. No synchronous runtime auto-LOD.
func prewarm_ribbon_lods() -> Dictionary:
	if not _fiber_preview or _simulation or _expansion_suspended or _fiber_dirty or _lod_level not in [FiberLod.GPU_RIBBON,FiberLod.GPU_RIBBON_MID,FiberLod.GPU_RIBBON_FAR] or not is_instance_valid(_ribbon_node):
		return {}
	var source: Dictionary = _scalp_preview.source_data(_ribbon_source_token)
	if source.is_empty():
		return {}
	var built: Dictionary = _ribbon_cache.prewarm(fiber_node,_ribbon_source_token,source,float(_volume_options.get("variation",0.5)),advanced_hair_material,FiberLod.gpu_density_level(_lod_level))
	if built.is_empty():
		return {}
	_publish_ribbon(built,_ribbon_source_token)
	_sync_ribbon_material()
	fiber_stats.ribbon_cache_bytes = built.cache_bytes
	fiber_stats.ribbon_cached_levels = built.cached_levels
	return {"cache_bytes":built.cache_bytes,"cached_levels":built.cached_levels,"prewarm_ms":built.get("prewarm_ms",0.0)}

func preview_guide_tint(ids: Array[int], pigment: Color, strength: float, erase: bool) -> int:
	if not is_instance_valid(_ribbon_node) or ids.is_empty():
		return 0
	_studio_tint.paint(ids,pigment,strength,erase)
	return _bind_studio_tint()

func clear_guide_tints() -> void:
	_studio_tint.clear()
	_bind_studio_tint()

func _bind_studio_tint() -> int:
	return _studio_tint.bind(_ribbon_materials,_scalp_preview.source_data(_ribbon_source_token),_expansion)

var portrait_enabled := false

func set_portrait(enabled: bool) -> void:
	portrait_enabled = enabled
	var shader := preload("res://systems/character/groom/rendering/hair_portrait.gdshader") if enabled else preload("res://systems/character/groom/rendering/hair_gpu_ribbon.gdshader")
	for material in _ribbon_materials:
		if material.shader != shader:
			material.shader = shader

func _publish_ribbon(built: Dictionary, token: int) -> void:
	_ribbon_node = built.node
	_ribbon_materials.assign(built.materials)
	set_portrait(portrait_enabled)
	_ribbon_source_token = token
	_bind_studio_tint()
	_ribbon_metrics = built.duplicate()
	_ribbon_metrics.erase("node")
	_ribbon_metrics.erase("materials")
	_sync_ribbon_shadows()

## Fast path for a previously prepared source, without preparation, selection,
## optical rebake or guide mesh rebuild. A miss returns false (never builds).
func switch_prebuilt_ribbon_lod(level: int) -> bool:
	if level<0 or level>2 or _fiber_dirty or _simulation or _expansion_suspended or not _fiber_preview or not is_instance_valid(_ribbon_node) or _lod_level not in [FiberLod.GPU_RIBBON,FiberLod.GPU_RIBBON_MID,FiberLod.GPU_RIBBON_FAR]:
		return false
	var source: Dictionary = _scalp_preview.source_data(_ribbon_source_token)
	if source.is_empty() or (_ribbon_coverage_enabled and level>0 and (_ribbon_coverage_token!=_ribbon_source_token or not is_instance_valid(_ribbon_coverage.get("node")))):
		return false
	var started: int = Time.get_ticks_usec()
	var built: Dictionary = _ribbon_cache.activate_cached(fiber_node,_ribbon_source_token,source,float(_volume_options.get("variation",0.5)),advanced_hair_material,level)
	if built.is_empty():
		return false
	_publish_ribbon(built,_ribbon_source_token)
	_lod_level = FiberLod.GPU_RIBBON+level
	_write_ribbon_metrics(fiber_stats,true)
	fiber_stats.surface_cache_hit = true
	fiber_stats.surface_build_ms = 0.0
	fiber_stats.surface_expand_ms = 0.0
	fiber_stats.surface_mesh_ms = 0.0
	fiber_stats.ribbon_fast_switch = true
	_sync_ribbon_material()
	if not _sync_ribbon_lod_coverage():
		_ribbon_coverage_enabled = false
		_clear_ribbon_coverage()
	fiber_stats.build_ms = (Time.get_ticks_usec()-started)/1000.0
	return true

func _write_ribbon_metrics(result: Dictionary, reused: bool) -> void:
	result.fibers = _ribbon_metrics.source_count
	result.ribbon_lod_level = _ribbon_metrics.density_level
	result.ribbon_full_source_fibers = _ribbon_metrics.full_source_fibers
	result.ribbon_full_source_points = _ribbon_metrics.full_source_points
	for metric: String in ["select_ms","mandatory","max_error_m","max_relative_length_error","coarsened_fibers","unsafe_fibers"]:
		result["ribbon_lod_"+metric] = 0 if reused and metric=="select_ms" else _ribbon_metrics[metric]
	result.vertices = _ribbon_metrics.vertices
	result.triangles = _ribbon_metrics.triangles
	result.ribbon_source_points = _ribbon_metrics.source_points
	result.ribbon_texture_bytes = _ribbon_metrics.texture_bytes
	result.ribbon_instance_bytes = _ribbon_metrics.instance_bytes
	result.ribbon_build_ms = 0.0 if reused else _ribbon_metrics.build_ms
	result.ribbon_pool_shared = _ribbon_metrics.get("pool_shared",false)
	result.ribbon_pool_hit = _ribbon_metrics.get("pool_hit",false)
	result.ribbon_pool_fallback = _ribbon_metrics.get("pool_fallback",false)
	result.ribbon_cache_hit = reused
	result.ribbon_cache_bytes = _ribbon_metrics.cache_bytes
	result.ribbon_cached_levels = _ribbon_metrics.cached_levels
	result.ribbon_group_count = _ribbon_metrics.group_count
	result.ribbon_shadows_enabled = _ribbon_shadows_enabled

## Experimental opaque light-facing ribbon shadow pass. Does not enable
## light shadow maps itself, change optical density or rebuild geometry.
func set_ribbon_shadows(enabled: bool) -> bool:
	if enabled and RenderingServer.get_current_rendering_method()!="forward_plus":
		return false
	_ribbon_shadows_enabled = enabled
	_sync_ribbon_shadows()
	if fiber_stats.has("ribbon_source_points"):
		fiber_stats.ribbon_shadows_enabled = enabled
	return true

func _sync_ribbon_shadows() -> void:
	if ribbon_motion_active() or macro_motion_active():
		return
	if not is_instance_valid(_ribbon_node):
		return
	for child: Node in _ribbon_node.get_children():
		if child is MultiMeshInstance3D:
			child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _ribbon_shadows_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _clear_ribbon_coverage() -> void:
	if is_instance_valid(_ribbon_coverage.get("node")):
		_ribbon_coverage.node.free()
	_ribbon_coverage = {}
	_ribbon_coverage_token = 0

func set_ribbon_lod_coverage(enabled: bool) -> bool:
	if enabled and RenderingServer.get_current_rendering_method()!="forward_plus":
		return false
	_ribbon_coverage_enabled = enabled
	if _sync_ribbon_lod_coverage():
		return true
	_ribbon_coverage_enabled = false
	_clear_ribbon_coverage()
	return false

## The volume approximates missing projected area from the full density field.
## Independent of the occlusion strength, and never modifies fibre radii.
func _sync_ribbon_lod_coverage() -> bool:
	if not _ribbon_coverage_enabled or _simulation or _expansion_suspended or not _fiber_preview or not is_instance_valid(_ribbon_node) or _ribbon_metrics.get("density_level",0)==0:
		if is_instance_valid(_ribbon_coverage.get("node")):
			_ribbon_coverage.node.hide()
		return true
	var fraction: float = 1.0-float(_ribbon_metrics.source_count)/float(_ribbon_metrics.full_source_fibers)
	if fraction<=0.0:
		if is_instance_valid(_ribbon_coverage.get("node")):
			_ribbon_coverage.node.hide()
		return true
	if _ribbon_coverage_token!=_ribbon_source_token or not is_instance_valid(_ribbon_coverage.get("node")):
		_clear_ribbon_coverage()
		var volume: Dictionary = _scalp_preview.optical_volume_for_source(_ribbon_source_token,_hdr_tau)
		var built: Dictionary = LodVolume.build(volume,advanced_hair_material.get_shader_parameter("color"),fraction)
		if built.is_empty():
			return false
		_ribbon_coverage = built
		_ribbon_coverage_token = _ribbon_source_token
		fiber_node.add_child(built.node)
	return LodVolume.set_fraction(_ribbon_coverage,fraction)

func _sync_ribbon_material() -> void:
	if is_instance_valid(_ribbon_coverage.get("node")):
		_ribbon_coverage.material.set_shader_parameter("pigment",advanced_hair_material.get_shader_parameter("color"))
	for material: ShaderMaterial in _ribbon_materials:
		for key: String in HairAdvanced.DEFAULTS:
			material.set_shader_parameter(key,advanced_hair_material.get_shader_parameter(key))
		for key: String in ["density_valid","density_volume","density_min","density_size","density_cell_m","density_decode","occlusion_strength"]:
			material.set_shader_parameter(key,advanced_hair_material.get_shader_parameter(key))

func _sync_fiber_material() -> void:
	_sync_ribbon_material()
	if _anatomical_preview and FiberLod.is_layered(_lod_level) and fiber_node.mesh!=null:
		var core_surface: int = fiber_stats.get("layered_core_surface",-1)
		fiber_node.material_override = null
		for surface: int in fiber_node.mesh.get_surface_count():
			if surface==core_surface:
				_sync_coherent_core()
				fiber_node.set_surface_override_material(surface,null)
			else:
				fiber_node.set_surface_override_material(surface,(advanced_hair_material if _advanced_hair else hair_material) if _hair_shader else fiber_material)
	elif _anatomical_preview and (_lod_level==FiberLod.CARDS or _lod_level==FiberLod.HYBRID) and fiber_node.mesh!=null and fiber_node.mesh.get_surface_count()>0:
		var material: ShaderMaterial = fiber_node.mesh.surface_get_material(0) as ShaderMaterial
		if material!=null:
			material.set_shader_parameter("color",fiber_material.albedo_color)
			for key: String in ["melanin","redness"]:
				material.set_shader_parameter(key,hair_material.get_shader_parameter(key))
			material.set_shader_parameter("roughness",hair_material.get_shader_parameter("primary_roughness"))
		fiber_node.material_override = null
		if _lod_level==FiberLod.HYBRID:
			for surface: int in range(1,fiber_node.mesh.get_surface_count()):
				fiber_node.set_surface_override_material(surface,(advanced_hair_material if _advanced_hair else hair_material) if _hair_shader else fiber_material)
	else:
		fiber_node.material_override = (advanced_hair_material if _advanced_hair else hair_material) if _hair_shader else fiber_material
	_sync_scalp_color()


## Preview-only material toggle. No geometry, atlas or authored changes.
func set_coherent_core(enabled: bool) -> bool:
	_coherent_core = enabled
	_sync_coherent_core()
	return true


func _sync_coherent_core() -> void:
	if not is_instance_valid(fiber_node) or fiber_node.mesh==null or not FiberLod.is_layered(_lod_level):
		return
	var surface: int = fiber_stats.get("layered_core_surface",-1)
	if surface<0 or surface>=fiber_node.mesh.get_surface_count():
		return
	var material: ShaderMaterial = fiber_node.mesh.surface_get_material(surface) as ShaderMaterial
	if material==null or hair_material==null or advanced_hair_material==null:
		return
	var active: bool = _coherent_core and _lod_level in [FiberLod.LAYERED_COVERAGE,FiberLod.LAYERED_UPPER,FiberLod.LAYERED_DRAPE,FiberLod.LAYERED_FRONTAL_LENGTH] and _hair_shader and _advanced_hair
	var shader: Shader = CORE_COHERENT if active else CORE_LEGACY
	if material.shader!=shader:
		var atlas: Texture2D = material.get_shader_parameter("strand_atlas")
		var debug: bool = material.get_shader_parameter("debug_coverage")
		material.shader = shader
		material.set_shader_parameter("strand_atlas",atlas)
		material.set_shader_parameter("debug_coverage",debug)
	if active:
		for key: String in HairAdvanced.DEFAULTS:
			material.set_shader_parameter(key,advanced_hair_material.get_shader_parameter(key))
		for key: String in ["density_valid","density_volume","density_min","density_size","density_cell_m","density_decode","occlusion_strength"]:
			material.set_shader_parameter(key,advanced_hair_material.get_shader_parameter(key))
	else:
		material.set_shader_parameter("color",fiber_material.albedo_color)
		for key: String in ["melanin","redness"]:
			material.set_shader_parameter(key,hair_material.get_shader_parameter(key))
		material.set_shader_parameter("roughness",hair_material.get_shader_parameter("primary_roughness"))


func _sync_scalp_color() -> void:
	if _skin_surface==null or fiber_material==null or hair_material==null:
		return
	_skin_surface.set_shader_parameter("studio_scalp_color",fiber_material.albedo_color)
	_skin_surface.set_shader_parameter("studio_scalp_melanin",hair_material.get_shader_parameter("melanin"))
	_skin_surface.set_shader_parameter("studio_scalp_redness",hair_material.get_shader_parameter("redness"))


func set_scalp_coverage(strength: float) -> bool:
	if not is_finite(strength) or strength<0.0 or strength>1.0 or _skin_surface==null:
		return false
	_scalp_strength = strength
	return _sync_scalp_coverage()


## Toggle the directional material detail without changing geometry or bake.
func set_scalp_detail(enabled: bool) -> bool:
	if _skin_surface==null:
		return false
	_scalp_detail_enabled = enabled
	_skin_surface.set_shader_parameter("studio_scalp_detail_strength",1.0 if enabled and not scalp_coverage_stats.is_empty() else 0.0)
	return true


func _sync_scalp_coverage() -> bool:
	scalp_coverage_stats = {}
	if _skin_surface==null:
		return false
	_skin_surface.set_shader_parameter("studio_scalp_strength",0.0)
	_skin_surface.set_shader_parameter("studio_scalp_coverage",null)
	_skin_surface.set_shader_parameter("studio_scalp_detail",null)
	_skin_surface.set_shader_parameter("studio_scalp_detail_strength",0.0)
	if _scalp_strength==0.0 or not _fiber_preview or not _anatomical_preview or _lod_level==FiberLod.CARDS or _lod_level==FiberLod.HYBRID or (_simulation and not macro_motion_active()) or _expansion_suspended:
		return true
	var baked: Dictionary = _scalp_preview.coverage_map_for_source(_ribbon_source_token) if is_instance_valid(_ribbon_node) else _scalp_preview.coverage_map(fiber_node.mesh)
	if baked.is_empty():
		return false
	_sync_scalp_color()
	_skin_surface.set_shader_parameter("studio_scalp_coverage",baked.texture)
	_skin_surface.set_shader_parameter("studio_scalp_detail",baked.detail_texture)
	_skin_surface.set_shader_parameter("studio_scalp_strength",_scalp_strength)
	scalp_coverage_stats = baked.metrics.duplicate()
	scalp_coverage_stats.cache_hit = baked.cache_hit
	set_scalp_detail(_scalp_detail_enabled)
	return true


## Material-only strength update. First use lazily bakes a small volume from
## the exact current independent strand mesh, never reconstructs that mesh.
func set_hair_occlusion(strength: float) -> bool:
	if not is_finite(strength) or strength<0.0 or strength>1.0 or advanced_hair_material==null:
		return false
	_occlusion_strength = strength
	return _sync_hair_occlusion()


func set_optical_hdr(enabled: bool) -> bool:
	if _hdr_tau==enabled:
		return true
	_hdr_tau = enabled
	return _sync_hair_occlusion()


func _sync_hair_occlusion() -> bool:
	if advanced_hair_material==null:
		return false
	advanced_hair_material.set_shader_parameter("density_valid",false)
	advanced_hair_material.set_shader_parameter("occlusion_strength",_occlusion_strength)
	advanced_hair_material.set_shader_parameter("density_volume",null)
	_optical_status = {}
	_sync_coherent_core()
	_sync_ribbon_material()
	if _occlusion_strength==0.0 or not _fiber_preview or not _anatomical_preview or _lod_level==FiberLod.CARDS or _lod_level==FiberLod.HYBRID or (not is_instance_valid(_ribbon_node) and (not _hair_shader or not _advanced_hair)) or _simulation or _expansion_suspended:
		return true
	var volume: Dictionary = _scalp_preview.optical_volume_for_source(_ribbon_source_token,_hdr_tau) if is_instance_valid(_ribbon_node) else _scalp_preview.optical_volume(fiber_node.mesh,_hdr_tau)
	if volume.is_empty() or volume.get("texture")==null:
		return false
	advanced_hair_material.set_shader_parameter("density_volume",volume.texture)
	advanced_hair_material.set_shader_parameter("density_min",volume.bounds_min)
	advanced_hair_material.set_shader_parameter("density_size",volume.bounds_size)
	advanced_hair_material.set_shader_parameter("density_cell_m",volume.cell_size_m)
	advanced_hair_material.set_shader_parameter("density_decode",volume.density_scale)
	advanced_hair_material.set_shader_parameter("density_valid",true)
	_optical_status = volume.duplicate()
	_optical_status.erase("texture")
	_sync_coherent_core()
	_sync_ribbon_material()
	return true


func set_advanced_hair_settings(settings: Dictionary) -> bool:
	# Separate model-only controls cannot accidentally change the reference.
	for key: Variant in settings:
		if key not in ["root_darkening","tip_lightening","ambient_fill"]:
			return false
	if not HairAdvanced.configure(advanced_hair_material,settings):
		return false
	_sync_coherent_core()
	_sync_ribbon_material()
	return true


func set_hair_settings(settings: Dictionary) -> bool:
	# Both models intentionally use the exact same common setting contract.
	# Validate against a detached copy first, then apply to both materials.
	if hair_material==null or advanced_hair_material==null:
		return false
	if not HairMaterial.configure(hair_material.duplicate(),settings):
		return false
	if not HairAdvanced.configure(advanced_hair_material,settings):
		return false
	if not HairMaterial.configure(hair_material,settings):
		return false
	if settings.has("color"):
		var color: Color = settings.color
		fiber_material.albedo_color = Color(color.r,color.g,color.b,1.0)
	_sync_fiber_material()
	return true


func _update_fiber_mesh() -> void:
	if not is_instance_valid(fiber_node):
		return
	if _simulation and (ribbon_motion_active() or macro_motion_active()) and _fiber_preview and not _expansion_suspended and not _fiber_dirty:
		fiber_node.show()
		return
	if not _fiber_preview or _simulation or _expansion_suspended:
		fiber_node.hide()
		_sync_hair_occlusion()
		_sync_scalp_coverage()
		return
	if _fiber_dirty:
		var curves: Dictionary[int,PackedVector3Array] = posed_curves.duplicate()
		curves.merge(expanded_curves)
		var started: int = Time.get_ticks_usec()
		var result: Dictionary
		var attachment_stats: Dictionary = {}
		if _volume_options.is_empty():
			result = FiberMesh.build(curves,_fibers_per_root,_parameters.get("fiber_radius_m",0.00004),_fiber_visual_scale)
		else:
			var prepared: Dictionary = _prepare_volume_curves()
			if prepared.is_empty():
				result = {}
			else:
				var options: Dictionary = _volume_options.duplicate(true)
				options.pin_fractions = prepared.pin_fractions
				if _anatomical_preview:
					var coil_parents: Dictionary = _coil_eligible_parents(prepared.curves) if _lod_level in [FiberLod.GPU_RIBBON_COILS,FiberLod.GPU_RIBBON_COMPACT_COILS] else {}
					if _lod_level in [FiberLod.GPU_RIBBON_COILS,FiberLod.GPU_RIBBON_COMPACT_COILS] and coil_parents.is_empty():
						result = {}
					else:
						result = _scalp_preview.build(body,_neutral_roots,fitted,_frame.skin_transform(&"head").orthonormalized(),prepared,
						_fibers_per_root*Roots.CANONICAL_COUNT,_parameters.get("fiber_radius_m",0.00004),_fiber_visual_scale,_volume_options,_flow_strength,_flow_labels(prepared.curves) if (_flow_strength>0.0 or _micro_clump>0.0 or _micro_flyaway>0.0 or _lod_level==FiberLod.HYBRID or FiberLod.is_layered(_lod_level)) else {},_hairline_density_bias,_hairline_taper,_micro_clump,_micro_radius_m,_micro_flyaway,FiberLod.REFERENCE if FiberLod.is_gpu(_lod_level) else _lod_level,_front_volume,FiberLod.is_gpu(_lod_level),coil_parents,_lod_level==FiberLod.GPU_RIBBON_COMPACT_COILS,_front_band_bias,_hairline_irregularity,_drape_transport,_lock_transport,_dense_contact_review,_lock_spread,_part_binding,_part_density)
				else:
					result = VolumeMesh.build(prepared.curves,_fibers_per_root,_parameters.get("fiber_radius_m",0.00004),_fiber_visual_scale,options)
				attachment_stats = {"attached_corrected":prepared.corrected,"attached_omitted":prepared.omitted,
					"attachment_max_error_m":prepared.max_handle_error_m}

		# The GPU path is prepared from the published source token, never a tube mesh.
		# Keep a single visible child below the legacy container so tool hide/show
		# semantics (direction, braid, simulation) continue to work unchanged.
		if not result.is_empty() and FiberLod.is_gpu(_lod_level):
			var token: int = result.get("source_token",0)
			var source: Dictionary = _scalp_preview.source_data(token)
			var density_level: int = FiberLod.gpu_density_level(_lod_level)
			var built: Dictionary = {}
			# A replaced publication is no longer authorized; release stale nodes
			# before staging a new generation (including the old raw budget).
			if token!=_ribbon_source_token:
				_clear_ribbon()
			if not source.is_empty() and result.get("surface_omitted",-1)==0:
				built = _ribbon_cache.activate(fiber_node,token,source,float(_volume_options.get("variation",0.5)),advanced_hair_material,density_level)
			var reused: bool = built.get("cache_hit",false)
			if built.is_empty():
				_clear_ribbon()
			else:
				if _ribbon_coverage_token!=token:
					_clear_ribbon_coverage()
				_publish_ribbon(built,token)
			if is_instance_valid(_ribbon_node):
				_write_ribbon_metrics(result,reused)
			else:
				result = {}
		else:
			_clear_ribbon()
		fiber_stats = {}
		if fiber_node.mesh!=null:
			for surface: int in fiber_node.mesh.get_surface_count():
				fiber_node.set_surface_override_material(surface,null)
		if result.is_empty():
			fiber_node.mesh = null
			fiber_node.hide()
			_fiber_dirty = false
			_sync_hair_occlusion()
			_sync_scalp_coverage()
			return
		fiber_node.mesh = result.mesh if result.fibers>0 else null
		fiber_stats = {"fibers":result.fibers,"vertices":result.vertices,"triangles":result.triangles,"skipped_roots":result.skipped_roots,"build_ms":(Time.get_ticks_usec()-started)/1000.0}
		if not _volume_options.is_empty():
			for key: String in ["effective_samples_min","effective_samples_max","effective_fibers_per_root","sample_cap","requested_samples_max","resampled_roots","frame_recovered_roots","max_offset_m","max_pin_offset_m","max_pin_radius_m","max_vertices","pin_samples","surface_samples","surface_density_bias","surface_regional_taper","surface_anterior_samples","surface_omitted","surface_attached","surface_pin_error_m","surface_build_ms","surface_cache_hit","surface_sample_cache_hit","surface_flow_cache_hit","surface_evaluate_cache_hit","surface_expand_cache_hit","surface_clump_cache_hit","surface_key_ms","surface_sample_ms","surface_evaluate_ms","surface_expand_ms","surface_mesh_ms","surface_spacing_m","surface_hairline_shortened","surface_omitted_reasons","flow_blended","flow_rejected","flow_skipped_pins","flow_reasons","flow_weights_ms","flow_ms","flow_strength"]:
				if result.has(key):
					fiber_stats[key] = result[key]
			if result.has("undercoat_count"):
				fiber_stats.undercoat_count = result.undercoat_count
			if result.has("surface_drape_transport"):
				fiber_stats.surface_drape_transport = result.surface_drape_transport
			if result.has("surface_lock_transport"):
				fiber_stats.surface_lock_transport = result.surface_lock_transport
			if result.has("surface_lock_spread"):
				fiber_stats.surface_lock_spread = result.surface_lock_spread
			for metric: Variant in result:
				if str(metric).begins_with("frontal_length_") or str(metric).begins_with("drape_") or str(metric).begins_with("clump_") or str(metric).begins_with("lod_") or str(metric).begins_with("card_") or str(metric).begins_with("hybrid_") or str(metric).begins_with("master_") or str(metric).begins_with("layered_") or str(metric).begins_with("surface_shared_") or str(metric).begins_with("surface_async_") or str(metric).begins_with("surface_disk_cache_") or str(metric).begins_with("surface_part_") or str(metric).begins_with("surface_contact_") or str(metric).begins_with("surface_front_") or str(metric).begins_with("surface_hairline_") or str(metric).begins_with("ribbon_") or str(metric).begins_with("coil_"):
					fiber_stats[metric] = result[metric]
			fiber_stats.merge(attachment_stats)
		_fiber_dirty = false
		_sync_fiber_material()
		_sync_hair_occlusion()
		_sync_scalp_coverage()
		if not _sync_ribbon_lod_coverage():
			_ribbon_coverage_enabled = false
			_clear_ribbon_coverage()
	fiber_node.visible = fiber_node.mesh!=null or is_instance_valid(_ribbon_node)

func _prepare_volume_curves() -> Dictionary:
	var parents: Dictionary = {}
	var sources: Dictionary = {}
	for id: int in expanded_curves:
		parents[id] = _expansion.parent_of(id)
		sources[id] = _expansion.blend_sources(id)
	var prepared: Dictionary = AttachedExpansion.correct(expanded_curves,posed_curves,parents,_accessories,accessory_preview.fit_status,sources)
	if prepared.is_empty():
		return {}
	var curves: Dictionary[int,PackedVector3Array] = posed_curves.duplicate()
	curves.merge(prepared.curves)
	prepared.curves = curves
	return prepared


## Groups are deliberately protected in this first flow pass: a sculpted
## braid has no persistent procedural recipe from which to infer safe blends.
func _coil_eligible_parents(curves: Dictionary) -> Dictionary:
	var eligible: Dictionary = {}
	var labels: Dictionary = _flow_labels(curves)
	for id: int in curves:
		var authored: int = id if posed_curves.has(id) else _expansion.parent_of(id)
		if labels.get(id,768)<768 and _profiles.get(authored,-1)==9:
			eligible[id] = true
	return eligible

func _flow_labels(curves: Dictionary) -> Dictionary:
	var memberships: Dictionary = {}
	for record: Dictionary in _accessories.values():
		for member: int in record.members:
			memberships[member] = true
	var labels: Dictionary = {}
	var partitions: Dictionary = {}
	for id: int in Roots.CANONICAL_COUNT:
		var parent: int = id if posed_curves.has(id) else _expansion.parent_of(id)
		if not curves.has(id) or parent<0 or _groups.get(parent,-1)>=0 or memberships.has(parent):
			labels[id] = id+Roots.CANONICAL_COUNT
			continue
		var profile: int = _profiles.get(parent,-1)
		if not partitions.has(profile):
			partitions[profile] = partitions.size()
		labels[id] = partitions[profile]
	return labels


func set_dense_preview(enabled: bool) -> void:
	_dense_preview = enabled
	_update_expansion()
	_rebuild()

func _update_expansion() -> void:
	_fiber_dirty = true
	expanded_curves.clear()
	# Children are a rest-authoring preview only. A partial solver sample
	# cannot legitimately be expanded into a fully simulated coiffure.
	if not _dense_preview or _expansion_suspended or _simulation or _frame==null or fitted.is_empty() or _expansion_ids.is_empty():
		return
	var head: Transform3D = _frame.skin_transform(&"head").orthonormalized()
	var positions: PackedVector3Array = head*fitted.positions
	var normals := PackedVector3Array()
	for normal: Vector3 in fitted.normals:
		normals.append((head.basis*normal).normalized())
	expanded_curves = _expansion.expand(positions,normals,posed_curves)

func set_group_preview(enabled: bool) -> void:
	if _group_preview==enabled:
		return
	_group_preview = enabled
	_rebuild()

static func group_color(group: int) -> Color:
	return Color.from_hsv(fposmod(0.58+group*0.381966,1.0),0.60,1.0)

func guide_color(id: int) -> Color:
	if _selection.has(id):
		return Color("#58f1ce")
	var group: int = _groups.get(id,-1)
	if _group_preview and group>=0:
		# Distinguish saved membership from the temporary mint selection.
		return group_color(group)
	return Color("#e0ab72")

func set_selection(selection: Array[int]) -> void:
	if _selection==selection:
		return
	_selection = selection.duplicate()
	_rebuild()

func publish_pose(frame: PoseFrame) -> void:
	if frame == null or not frame.rest.has(&"head") or not frame.pose.has(&"head"):
		error = "Head pose unavailable"
		accessory_preview.invalidate("head_pose_unavailable")
		return
	_frame = frame
	if rigid_avatar_only:
		_update_rest_curves(frame)
		_rebuild()
		return
	# Do not fit/update collision geometry or run the XPBD solver every frame
	# in the rigid secondary-motion preview. No contact claim is made.
	if macro_motion_active():
		if not _advance_macro_motion(frame):
			error = "Mouvement secondaire GPU interrompu."
			stop_simulation()
		return
	if _needs_refit:
		if not body_colliders.fit(body,frame):
			error = "Anatomical collision fit failed"
			accessory_preview.invalidate("anatomical_fit_failed")
			return
		_needs_refit = false
	colliders = body_colliders.posed(frame)
	if colliders.is_empty():
		error = "Stale anatomical collision fit"
		accessory_preview.invalidate("anatomical_fit_stale")
		return
	if _simulation:
		var active_colliders: Array[Dictionary] = []
		if not dynamics.static_surface_enabled() and not dynamics.posed_surface_enabled():
			active_colliders = colliders
		if not dynamics.advance(frame,active_colliders):
			var attachment: Dictionary = dynamics.attachment_metrics()
			error = "CPU diagnostic step rejected" if attachment.is_empty() else "Attache non convergée · "+str(attachment.get("last_attempt",{}))
			stop_simulation()
			return
		_update_simulated_curves()
		if ribbon_motion_active() and not _advance_ribbon_motion():
			_release_ribbon_motion()
			error = "Déformation GPU refusée; aperçu des guides CPU conservé."
	else:
		_update_rest_curves(frame)
	_rebuild()

func follicle_frame(id: int) -> Transform3D:
	if _frame == null or fitted.is_empty() or id<0 or id>=fitted.positions.size():
		return Transform3D.IDENTITY
	return (_frame.skin_transform(&"head")*Transform3D(fitted.frames[id],fitted.positions[id])).orthonormalized()

func accessory_rest_axis(posed_axis: Vector3) -> Vector3:
	if _frame==null or not posed_axis.is_finite() or posed_axis.is_zero_approx():
		return Vector3.ZERO
	var head_basis: Basis = _frame.skin_transform(&"head").basis
	if not head_basis.is_finite() or absf(head_basis.determinant()-1.0)>0.001:
		return Vector3.ZERO
	return (head_basis.orthonormalized().inverse()*posed_axis).normalized()

func set_accessories_suppressed(suppressed: bool) -> void:
	accessory_preview.set_suppressed(suppressed)

func _update_rest_curves(frame: PoseFrame) -> void:
	posed_curves.clear()
	var head: Transform3D = frame.skin_transform(&"head")
	for id: int in _rest_curves:
		var anchor: Transform3D = (head*Transform3D(fitted.frames[id],fitted.positions[id])).orthonormalized()
		posed_curves[id] = anchor*_rest_curves[id]
	accessory_preview.refresh(_rest_curves,posed_curves,head.basis)
	_update_expansion()

func _update_simulated_curves() -> void:
	accessory_preview.invalidate("simulation_not_qualified")
	expanded_curves.clear()
	posed_curves.clear()
	for id: int in dynamics.ids():
		posed_curves[id] = dynamics.points(id)

func _rebuild() -> void:
	if not is_instance_valid(node):
		return
	_update_fiber_mesh()
	var mesh := ImmediateMesh.new()
	var show_guides: bool = not fiber_node.visible or _group_preview
	if fiber_node.visible:
		for id: int in _selection:
			if posed_curves.has(id):
				show_guides = true
				break
	if not posed_curves.is_empty() and show_guides:
		mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		if not fiber_node.visible:
			for id: int in expanded_curves:
				_append_lines(mesh,expanded_curves[id],Color("#806d59"))
		for id: int in posed_curves:
			if fiber_node.visible and not _group_preview and not _selection.has(id):
				continue
			var points: PackedVector3Array = posed_curves[id]
			var color: Color = guide_color(id)
			_append_lines(mesh,points,color)
		mesh.surface_end()
	node.mesh = mesh

func _append_lines(mesh: ImmediateMesh, points: PackedVector3Array, color: Color) -> void:
	for i: int in range(1,points.size()):
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(points[i-1])
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(points[i])
