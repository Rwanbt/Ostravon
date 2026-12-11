extends "res://systems/character/groom/groom_backend.gd"
## Per-character geometry; root and texture data are shared resources.

const Roots = preload("res://systems/character/groom/legacy/hair_roots.gd")
const Builder = preload("res://systems/character/groom/legacy/human_hair_mesh.gd")
const HairShader = preload("res://systems/character/groom/legacy/procedural_hair.gdshader")
const Card = preload("res://assets/characters/human/hair/strand_card.png")
const SCALP = preload("res://assets/characters/human/hair/scalp_coverage.png")
const FACIAL = preload("res://assets/characters/human/hair/facial_coverage.png")
var _surface: ShaderMaterial
const ZONES: Array[String] = ["hair", "beard", "moustache"]
const MATERIAL_KEYS: Array[String] = ["hair_grey", "beard_grey", "moustache_grey", "hair_roughness"]

var _nodes: Array[MeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []
var _roots: RefCounted
var _deformed: Dictionary = {}
var _last_morphs: Dictionary = {}
var _last_geometry: Array[Dictionary] = [{}, {}, {}]
var stats: Array[Dictionary] = [{"roots":0,"triangles":0}, {"roots":0,"triangles":0}, {"roots":0,"triangles":0}]
var last_build_usec: int = 0
var handles: Array = []
var pick_data: Array[Dictionary] = [{},{},{}]


func bind(body: MeshInstance3D, surface: ShaderMaterial) -> bool:
	if not is_instance_valid(body) or surface == null:
		return false
	_surface = surface
	_surface.set_shader_parameter("scalp_coverage", SCALP)
	_surface.set_shader_parameter("facial_coverage", FACIAL)
	for node: MeshInstance3D in _nodes:
		if is_instance_valid(node):
			node.queue_free()
	_nodes.clear()
	_materials.clear()
	_last_geometry = [{}, {}, {}]
	handles.clear()
	pick_data = [{},{},{}]
	_last_morphs.clear()
	_deformed.clear()
	for zone: String in ZONES:
		var node := MeshInstance3D.new()
		node.name = "Procedural_" + zone
		var material := ShaderMaterial.new()
		material.shader = HairShader
		material.set_shader_parameter("strand_card", Card)
		node.material_override = material
		body.add_child(node)
		_nodes.append(node)
		_materials.append(material)
	return true


func apply(document: GroomDocument, morphs: Dictionary) -> bool:
	if _nodes.size() != 3 or document == null or document.uses_curves():
		return false
	var started: int = Time.get_ticks_usec()
	var style: RefCounted = document.legacy_style
	apply_materials(style)
	var active: bool = false
	for zone: String in ZONES:
		active = active or style.values[zone + "_density"] > 0.0
	if active and _roots == null:
		_roots = Roots.shared()
		if _roots == null:
			return false
	var changed: bool = active and (_deformed.is_empty() or _last_morphs != morphs)
	if changed:
		_deformed = _roots.deform(morphs)
		if _deformed.is_empty():
			return false
		_last_morphs = morphs.duplicate()
	var builder: RefCounted = Builder.new()
	for i: int in ZONES.size():
		var zone: String = ZONES[i]
		var geometry: Dictionary = {}
		for key: String in style.values:
			if (key.begins_with(zone + "_") or (i == 0 and key in ["hairline", "temple_recession", "side_length"])) and not key in MATERIAL_KEYS:
				geometry[key] = style.values[key]
		var edits: Array = []
		for stroke: Array in style.strokes:
			var anchor: int = int(stroke[0])
			var stroke_zone: int = 0 if anchor<2200 else 1 if anchor<3200 else 2
			if stroke_zone==i:
				edits.append(stroke.duplicate())
		geometry["strokes"] = edits
		if not changed and _last_geometry[i] == geometry:
			continue
		if style.values[zone + "_density"] <= 0.0:
			_nodes[i].mesh = null
			stats[i] = {"roots":0,"triangles":0}
			pick_data[i] = {}
			if i==0:
				handles.clear()
		else:
			var result: Dictionary = builder.build(i, _roots, _deformed, style)
			if not result.has("mesh"):
				return false
			_nodes[i].mesh = result["mesh"]
			stats[i] = {"roots":result["roots"],"triangles":result["triangles"],"segments":result.get("segments",0)}
			pick_data[i] = {"ids":result.get("pick_ids",PackedInt32Array()),"points":result.get("pick_points",PackedVector3Array())}
			if i==0:
				handles = result.get("handles",[])
		_last_geometry[i] = geometry
	last_build_usec = Time.get_ticks_usec() - started
	return _apply_scalp(style)


func apply_materials(style: RefCounted) -> void:
	for i: int in _materials.size():
		var zone: String = ZONES[i]
		var material: ShaderMaterial = _materials[i]
		material.set_shader_parameter("root_color", style.colors[zone + "_color"])
		material.set_shader_parameter("tip_color", style.colors["hair_tip_color"] if i == 0 else style.colors[zone + "_color"])
		material.set_shader_parameter("grey_amount", style.values[zone + "_grey"])
		material.set_shader_parameter("roughness", style.values["hair_roughness"])


func set_head_transform(value: Transform3D) -> void:
	for node: MeshInstance3D in _nodes:
		if is_instance_valid(node):
			node.transform = value

func _apply_scalp(style: RefCounted) -> bool:
	if _surface == null or style == null:
		return false
	_surface.set_shader_parameter("scalp_color", style.colors["hair_color"])
	_surface.set_shader_parameter("scalp_density", style.values["hair_density"])
	_surface.set_shader_parameter("scalp_hairline", style.values["hairline"])
	_surface.set_shader_parameter("scalp_temple_recession", style.values["temple_recession"])
	_surface.set_shader_parameter("scalp_strip", style.values["hair_strip"])
	_surface.set_shader_parameter("scalp_strip_width", style.values["hair_strip_width"])
	_surface.set_shader_parameter("scalp_length",style.values["hair_length"])
	_surface.set_shader_parameter("scalp_texture_type",style.values["hair_type"])
	_surface.set_shader_parameter("beard_shadow_color",style.colors["beard_color"])
	_surface.set_shader_parameter("moustache_shadow_color",style.colors["moustache_color"])
	for key: String in ["beard_density","beard_length","beard_cheek","beard_chin","beard_sideburn",
			"beard_cheek_line","beard_neck_line","beard_width","beard_goatee","beard_soul_patch",
			"moustache_density","moustache_length","moustache_width","moustache_center_gap"]:
		_surface.set_shader_parameter(key,style.values[key])
	return true



func publish_pose(frame: PoseFrame) -> void:
	set_head_transform(frame.skin_transform(&"head"))
