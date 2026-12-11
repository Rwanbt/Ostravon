extends RefCounted
## Owns the association between versioned controls and the imported mesh.

const DNA = preload("res://systems/character/human_dna.gd")
const Catalog = preload("res://systems/character/anatomy/human_catalog.gd")
const FaceMaterials = preload("res://systems/character/surface/human_face_materials.gd")
const SkinMaterial = preload("res://systems/character/surface/human_skin_material.gd")
const GroomBackend = preload("res://systems/character/groom/groom_backend.gd")
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const AdaptiveRig = preload("res://systems/character/animation/human_adaptive_rig.gd")
const PART_NAMES: Array[String] = ["HumanEyes", "HumanBrows", "HumanLashes", "HumanTeeth"]

var _body: MeshInstance3D
var _indices: Dictionary[String, Vector2i] = {}
var _skin: RefCounted = SkinMaterial.new()
var _parts: Dictionary[String, MeshInstance3D] = {}
var _part_indices: Dictionary[String, Dictionary] = {}
var _face_materials: RefCounted = FaceMaterials.new()
var _hair: GroomBackend
var adaptive_rig: RefCounted = AdaptiveRig.new()
var _rig_bound: bool = false


func _init(groom_backend: GroomBackend = null) -> void:
	_hair = groom_backend


func groom_backend() -> GroomBackend:
	return _hair


func body_mesh() -> MeshInstance3D:
	return _body


func bind_model(model: Node3D) -> bool:
	_parts.clear()
	_part_indices.clear()
	var body: MeshInstance3D
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.name == "HumanBody":
			body = mesh
		elif PART_NAMES.has(mesh.name):
			_parts[mesh.name] = mesh
	if _parts.size() != PART_NAMES.size() or not bind(body):
		return false
	for part_name: String in _parts:
		var part: MeshInstance3D = _parts[part_name]
		if part.skin == null or part.mesh.get_blend_shape_count() == 0:
			return false
		var indices: Dictionary[String, Vector2i] = {}
		for parameter: String in DNA.PARAMETERS:
			var low: int = part.find_blend_shape_by_name(parameter + "_min")
			var high: int = part.find_blend_shape_by_name(parameter + "_max")
			if low >= 0 or high >= 0:
				indices[parameter] = Vector2i(low, high)
		_part_indices[part_name] = indices
	_rig_bound = adaptive_rig.bind(model)
	return _rig_bound and _face_materials.bind(_parts)


func bind(body: MeshInstance3D) -> bool:
	_body = null
	_indices.clear()
	if body == null or body.mesh == null or body.mesh.get_surface_count() != 1:
		return false
	for parameter: String in DNA.PARAMETERS:
		var low: int = body.find_blend_shape_by_name(parameter + "_min")
		var high: int = body.find_blend_shape_by_name(parameter + "_max")
		if high < 0 or (low < 0 and not Catalog.META[parameter]["one_sided"]):
			return false
		_indices[parameter] = Vector2i(low, high)
	var source: Material = body.get_active_material(0)
	if not source is StandardMaterial3D:
		return false
	if not _skin.bind(body, source as StandardMaterial3D):
		return false
	_body = body
	return _hair == null or _hair.bind(body,_skin.material)


func apply(dna: RefCounted) -> bool:
	return apply_anatomy(dna) and apply_skin(dna) and (_parts.is_empty() or apply_face_style(dna.face)) and apply_hair(dna)


func apply_anatomy(dna: RefCounted) -> bool:
	if not is_instance_valid(_body) or dna == null:
		return false
	for parameter: String in DNA.PARAMETERS:
		var value: float = dna.morphs[parameter]
		if not DNA.is_valid_morph(parameter, value):
			return false
	for parameter: String in DNA.PARAMETERS:
		apply_morph(parameter, dna.morphs[parameter])
	return fit_rig(dna)

func apply_morph(parameter: String, value: float) -> bool:
	if not is_instance_valid(_body) or not DNA.is_valid_morph(parameter, value):
		return false
	var pair: Vector2i = _indices[parameter]
	if pair.x >= 0:
		_body.set_blend_shape_value(pair.x, maxf(-value, 0.0))
	_body.set_blend_shape_value(pair.y, maxf(value, 0.0))
	for part_name: String in _part_indices:
		var indices: Dictionary = _part_indices[part_name]
		if not indices.has(parameter):
			continue
		var part: MeshInstance3D = _parts[part_name]
		var part_pair: Vector2i = indices[parameter]
		if part_pair.x >= 0:
			part.set_blend_shape_value(part_pair.x, maxf(-value, 0.0))
		if part_pair.y >= 0:
			part.set_blend_shape_value(part_pair.y, maxf(value, 0.0))
	return true


func apply_face_style(style: RefCounted) -> bool:
	return _face_materials.apply(style)


func apply_skin(dna: RefCounted) -> bool:
	return is_instance_valid(_body) and dna != null and _skin.apply(dna.skin, dna.surface)


func apply_hair(dna: RefCounted) -> bool:
	if not is_instance_valid(_body) or dna == null:
		return false
	if _hair == null:
		return true
	if not _hair.apply(dna.groom, dna.morphs):
		return false
	publish_pose()
	return true


func fit_rig(dna: RefCounted) -> bool:
	return not _rig_bound or adaptive_rig.fit(dna.morphs)


func pose_frame(delta_seconds: float = 0.0) -> PoseFrame:
	if not _rig_bound or not is_instance_valid(_body):
		return null
	var frame := PoseFrame.new()
	frame.capture(adaptive_rig.skeleton,_body,delta_seconds)
	return frame


func publish_pose(delta_seconds: float = 0.0) -> void:
	if _hair != null:
		var frame := pose_frame(delta_seconds)
		if frame != null:
			_hair.publish_pose(frame)
