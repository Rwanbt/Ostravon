extends RefCounted
## Owns one mouse stroke and its selection. The lab owns camera navigation,
## data I/O and the rendered preview, not editing algorithms.
const Backend = preload("res://systems/character/groom/rendering/guide_preview_backend.gd")
const Preview = preload("res://labs/shared/human_preview_stage.gd")
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const ScreenBrush = preload("res://systems/character/groom/editing/guide_screen_brush.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Growth = preload("res://systems/character/groom/editing/guide_growth.gd")
const ShapeTools = preload("res://systems/character/groom/editing/guide_shape_tools.gd")
const TextureTools = preload("res://systems/character/groom/editing/guide_texture_tools.gd")
enum Tool { COMB, GRAB, CUT, GROW, SMOOTH, VOLUME_UP, VOLUME_DOWN, TEXTURE, SELECT }
var preview: Preview
var backend: Backend
var editor: Edit
var pick_surface: PickSurface
var active: bool = false
var tool: int = Tool.COMB
var selected: Array[int] = []
var subtract_selection: bool = false
var free_only: bool = true
var _stroke_origin: Vector2 = Vector2.ZERO
var _selection_before: Array[int] = []
var _mask: Dictionary[int,bool] = {}
var _grab_hits: Dictionary = {}
var _grab_sources: Dictionary = {}
var _touched: Dictionary[int,bool] = {}
var _growth_sources: Dictionary[int,PackedVector3Array] = {}
var _growth_lengths: Dictionary[int,float] = {}
var _growth_targets: Dictionary[int,float] = {}
var growth_max_m: float = 0.0
var growth_blocked: int = 0
var texture_profile: int = 4
var texture_blocked: int = 0

func bind(stage: Preview, groom: Backend, session: Edit, surface: PickSurface) -> void:
	preview = stage
	backend = groom
	editor = session
	pick_surface = surface

func hits(position: Vector2, screen_radius: float) -> Dictionary:
	var radius: float = screen_radius*float(preview.viewport.size.y)/maxf(1.0,preview.container.size.y)
	return ScreenBrush.pick(preview.camera,backend.body,pick_surface,backend.posed_curves,position,radius)

func _stroke_hits(position: Vector2, radius: float) -> Dictionary:
	var contacts := hits(position,radius)
	if not _mask.is_empty():
		for id: int in contacts.keys():
			if not _mask.has(id):
				contacts.erase(id)
	return contacts

func begin(position: Vector2, screen_radius: float, chosen_tool: int, selection_only: bool = false) -> bool:
	if selection_only and chosen_tool!=Tool.SELECT and selected.is_empty():
		return false
	if active or not editor.begin():
		return false
	active = true
	tool = chosen_tool
	_stroke_origin = position
	_touched.clear()
	_growth_sources.clear()
	_growth_lengths.clear()
	_growth_targets.clear()
	growth_max_m = 0.0
	growth_blocked = 0
	texture_blocked = 0
	if selection_only and tool!=Tool.SELECT:
		for id: int in selected:
			_mask[id] = true
	_grab_hits = _stroke_hits(position,screen_radius)
	_grab_sources.clear()
	_selection_before = selected.duplicate()
	if tool==Tool.SELECT:
		_add_selection(_grab_hits)
	elif _mask.is_empty():
		selected.assign(_grab_hits.keys())
	if tool==Tool.GRAB:
		for id: int in _grab_hits:
			_grab_sources[id] = editor.document.points(id)
	return true

func update(position: Vector2, relative: Vector2, screen_radius: float, brush_strength: float) -> bool:
	if not active or tool==Tool.GROW:
		return false
	var contacts: Dictionary = _grab_hits if tool==Tool.GRAB else _stroke_hits(position,screen_radius)
	if tool==Tool.SELECT:
		_add_selection(contacts)
		return false
	var changes: Dictionary = {}
	if _mask.is_empty():
		selected.assign(contacts.keys())
	var profiles: Dictionary = {}
	for id: int in contacts:
		var profile: int = editor.document.profile_for(id)
		var result: PackedVector3Array
		if tool==Tool.TEXTURE:
			result = _texture(id,brush_strength*contacts[id].falloff,profile)
			if not result.is_empty():
				profiles[id] = texture_profile
		else:
			result = _edit_curve(id,contacts[id],position,relative,brush_strength,profile)
		if not result.is_empty() and result!=editor.document.points(id):
			changes[id] = result
	return (not changes.is_empty() or not profiles.is_empty()) and editor.update(changes,profiles)

func selection_contacts(contacts: Dictionary) -> Dictionary:
	if (not free_only and not subtract_selection) or editor.document==null:
		return contacts
	var eligible: Dictionary = {}
	for id: int in contacts:
		if selected.has(id) or (not subtract_selection and editor.document.group_of(id)<0):
			eligible[id] = contacts[id]
	return eligible


func _add_selection(contacts: Dictionary) -> void:
	for id: int in selection_contacts(contacts):
		if subtract_selection:
			selected.erase(id)
		elif not selected.has(id):
			selected.append(id)

func _edit_curve(id: int, hit: Dictionary, position: Vector2, relative: Vector2, brush_strength: float, profile: int) -> PackedVector3Array:
	var source: PackedVector3Array = editor.document.points(id)
	var strength: float = brush_strength*hit.falloff
	match tool:
		Tool.COMB:
			if relative.length_squared()<0.01:
				return PackedVector3Array()
			var world_direction: Vector3 = preview.camera.global_basis.x*relative.x-preview.camera.global_basis.y*relative.y
			var body_direction: Vector3 = backend.body.global_basis.inverse()*world_direction
			var local_direction: Vector3 = backend.follicle_frame(id).basis.inverse()*body_direction
			var influence: float = clampf(relative.length()/18.0,0.0,1.0)*strength
			var fraction: float = maxf(0.0,float(hit.segment-1)/float(source.size()-1)-0.25)
			return Edit.sweep(source,local_direction,influence,fraction) if profile>=2 else Edit.comb(source,local_direction,influence,fraction)
		Tool.GRAB:
			var base: PackedVector3Array = _grab_sources[id]
			var delta: Vector3 = preview.camera.project_position(position,hit.depth)-preview.camera.project_position(_stroke_origin,hit.depth)
			var local: Vector3 = backend.follicle_frame(id).basis.inverse()*(backend.body.global_basis.inverse()*delta)
			return Edit.grab(base,hit.handle,base[hit.handle]+local,strength)
		Tool.CUT:
			return _resize(id,source,hit,strength)
		Tool.SMOOTH, Tool.VOLUME_UP, Tool.VOLUME_DOWN:
			return _shape(id,source,hit,strength)
	return PackedVector3Array()

func _texture(id: int, strength: float, source_profile: int) -> PackedVector3Array:
	if _touched.has(id) or strength<=0.000001:
		return PackedVector3Array()
	var result: PackedVector3Array = TextureTools.retexture(editor.document.points(id),texture_profile,strength,id+31891,source_profile)
	_touched[id] = true
	if result.is_empty():
		texture_blocked += 1
	return result

func _shape(id: int, source: PackedVector3Array, hit: Dictionary, strength: float) -> PackedVector3Array:
	if _touched.has(id):
		return PackedVector3Array()
	var result: PackedVector3Array
	if tool==Tool.SMOOTH:
		var guide := Guide.new()
		if not guide.initialize(source):
			return PackedVector3Array()
		var arc: float = 0.0
		for i: int in range(hit.segment-1):
			arc += guide.lengths[i]
		arc += guide.lengths[hit.segment-1]*hit.t
		result = ShapeTools.smooth(source,strength,arc/guide.arc_length())
	else:
		result = ShapeTools.volume(source,strength,tool==Tool.VOLUME_UP)
	if not result.is_empty():
		_touched[id] = true
	return result

func _resize(id: int, source: PackedVector3Array, hit: Dictionary, strength: float) -> PackedVector3Array:
	if _touched.has(id):
		return PackedVector3Array()
	var guide := Guide.new()
	if not guide.initialize(source):
		return PackedVector3Array()
	var target: float = 0.0
	for i: int in range(hit.segment-1):
		target += guide.lengths[i]
	target += guide.lengths[hit.segment-1]*hit.t
	target = lerpf(guide.arc_length(),maxf(Set.MIN_LENGTH,target),strength)
	var result: PackedVector3Array = Edit.resize_length(source,target)
	if not result.is_empty():
		_touched[id] = true
	return result

## Fixed-duration brush ticks also run while the cursor is stationary.
## Rebuild from each guide's first contact in this stroke so subdividing a
## hold into more ticks does not consume extra samples or alter its texture.
func grow(position: Vector2, screen_radius: float, strength: float, rate_m_s: float, dt: float) -> bool:
	if not active or tool!=Tool.GROW or not is_finite(rate_m_s) or rate_m_s<=0.0 or not is_finite(dt) or dt<=0.0 or not is_finite(strength) or strength<0.0 or strength>1.0:
		return false
	var contacts: Dictionary = _stroke_hits(position,screen_radius)
	if _mask.is_empty():
		selected.assign(contacts.keys())
	var changes: Dictionary = {}
	growth_blocked = 0
	for id: int in contacts:
		var profile: int = editor.document.profile_for(id)
		if not _growth_sources.has(id):
			var source: PackedVector3Array = editor.document.points(id)
			var guide := Guide.new()
			if not guide.initialize(source):
				continue
			_growth_sources[id] = source
			_growth_lengths[id] = guide.arc_length()
			_growth_targets[id] = guide.arc_length()
		var target: float = minf(Set.MAX_LENGTH,_growth_targets[id]+rate_m_s*dt*strength*contacts[id].falloff)
		var result: PackedVector3Array = Growth.extend(_growth_sources[id],target,profile,id+31891)
		var measured := Guide.new()
		if not measured.initialize(result):
			growth_blocked += 1
			continue
		_growth_targets[id] = measured.arc_length()
		growth_max_m = maxf(growth_max_m,measured.arc_length()-_growth_lengths[id])
		if measured.arc_length()<target-0.000002 or measured.arc_length()>=Set.MAX_LENGTH-0.000002:
			growth_blocked += 1
		if result!=editor.document.points(id):
			changes[id] = result
	return not changes.is_empty() and editor.update(changes)

func finish(commit: bool) -> bool:
	if not active:
		return false
	active = false
	if tool==Tool.SELECT and not commit:
		selected = _selection_before.duplicate()
	_selection_before.clear()
	var ok: bool = editor.commit() if commit else editor.cancel()
	_mask.clear()
	_grab_hits.clear()
	_grab_sources.clear()
	_touched.clear()
	_growth_sources.clear()
	_growth_lengths.clear()
	_growth_targets.clear()
	return ok
