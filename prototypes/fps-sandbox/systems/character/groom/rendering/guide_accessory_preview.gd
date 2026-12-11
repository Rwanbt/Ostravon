extends RefCounted
## Authored accessory preview only. All positions are in the body-local space.
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const MAX_MEMBERS: int = 24
const MIN_RADIUS_M: float = 0.0005
const MAX_RADIUS_M: float = 0.05
const FIT_TOLERANCE_M: float = 0.000002
var fit_status: Dictionary = {}
var nodes: Dictionary[int, MeshInstance3D] = {}
var _records: Dictionary = {}
var _parent: Node3D
var _suppressed: bool = false

func bind(parent: Node3D) -> void:
	_parent = parent

func set_records(records: Dictionary) -> void:
	for id: int in nodes.keys():
		if not records.has(id) or records[id]!=_records[id]:
			if is_instance_valid(nodes[id]):
				nodes[id].free()
			nodes.erase(id)
	_records = records.duplicate(true)
	invalidate("pose_pending")

func invalidate(reason: String) -> void:
	fit_status.clear()
	for id: int in _records:
		fit_status[id] = _invalid(reason)
	_sync_visibility()

func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	_sync_visibility()

func refresh(rest_curves: Dictionary, posed_curves: Dictionary, head_basis: Basis) -> void:
	fit_status.clear()
	for id: int in _records:
		var record: Dictionary = _records[id]
		var result: Dictionary = fit(record,rest_curves,posed_curves,head_basis)
		fit_status[id] = result
		if not result.valid:
			continue
		if not is_instance_valid(nodes.get(id)) and is_instance_valid(_parent):
			var instance: MeshInstance3D = make_node(record)
			if instance==null:
				fit_status[id] = _invalid("geometry_invalid")
				continue
			instance.name = "GroomAccessory_%d"%id
			_parent.add_child(instance)
			nodes[id] = instance
		if is_instance_valid(nodes.get(id)):
			nodes[id].transform = result.transform
	_sync_visibility()

func _sync_visibility() -> void:
	for id: int in nodes:
		if is_instance_valid(nodes[id]):
			nodes[id].visible = not _suppressed and fit_status.get(id,{}).get("valid",false)

static func _invalid(reason: String) -> Dictionary:
	return {"valid":false,"reason":reason}

static func _geometry_valid(record: Dictionary) -> bool:
	var radius: Variant = record.get("radius_m")
	var kind: Variant = record.get("kind")
	var color: Variant = record.get("color")
	if not (radius is int or radius is float) or not is_finite(radius) or radius<MIN_RADIUS_M or radius>MAX_RADIUS_M:
		return false
	if not kind is int or kind<0 or kind>2 or not color is Color:
		return false
	for channel: float in [color.r,color.g,color.b,color.a]:
		if not is_finite(channel) or channel<0.0 or channel>1.0:
			return false
	return true

static func _half_thickness(kind: int, radius: float) -> float:
	return maxf(MIN_RADIUS_M,radius*(0.5 if kind==1 else 0.25))

## Both fit and geometry use radius_m as the clear inner opening radius.
static func fit(record: Dictionary, rest_curves: Dictionary, posed_curves: Dictionary, head_basis: Basis) -> Dictionary:
	if not _geometry_valid(record):
		return _invalid("geometry_invalid")
	var members: Variant = record.get("members")
	var fraction: Variant = record.get("fraction")
	var axis: Variant = record.get("axis")
	if not members is Array or members.size()<2 or members.size()>MAX_MEMBERS:
		return _invalid("members_invalid")
	if not (fraction is float or fraction is int) or not is_finite(fraction) or fraction<0.25 or fraction>0.9:
		return _invalid("fraction_invalid")
	if not axis is Vector3 or not axis.is_finite() or absf(axis.length()-1.0)>0.001:
		return _invalid("axis_invalid")
	if not head_basis.is_finite() or absf(head_basis.determinant()-1.0)>0.001 or not head_basis.is_equal_approx(head_basis.orthonormalized()):
		return _invalid("head_pose_invalid")
	var handles: PackedVector3Array = _handles(members,fraction,rest_curves,posed_curves)
	if handles.size()!=members.size():
		return _invalid("missing_or_invalid_guides")
	var basis: Basis = head_basis.orthonormalized()*_axis_basis(axis.normalized())
	return _measure(handles,basis,record.kind,record.radius_m)

static func _handles(members: Array, fraction: float, rest_curves: Dictionary, posed_curves: Dictionary) -> PackedVector3Array:
	var handles := PackedVector3Array()
	var seen: Dictionary = {}
	for id: Variant in members:
		if not id is int or seen.has(id) or not rest_curves.has(id) or not posed_curves.has(id):
			return PackedVector3Array()
		if not rest_curves[id] is PackedVector3Array or not posed_curves[id] is PackedVector3Array:
			return PackedVector3Array()
		seen[id] = true
		var rest: PackedVector3Array = rest_curves[id]
		var posed: PackedVector3Array = posed_curves[id]
		var index: int = Gather.handle_index(rest,fraction)
		if index<0 or posed.size()!=rest.size() or not posed[index].is_finite():
			return PackedVector3Array()
		handles.append(posed[index])
	return handles

static func _axis_basis(axis: Vector3) -> Basis:
	var reference: Vector3 = Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT))<0.9 else Vector3.FORWARD
	var x_axis: Vector3 = (reference-axis*reference.dot(axis)).normalized()
	return Basis(x_axis,axis,x_axis.cross(axis))

static func _measure(handles: PackedVector3Array, basis: Basis, kind: int, radius: float) -> Dictionary:
	var center: Vector3 = Vector3.ZERO
	for handle: Vector3 in handles:
		center += handle
	center /= float(handles.size())
	var radial: float = 0.0
	var plane: float = 0.0
	for handle: Vector3 in handles:
		var offset: Vector3 = handle-center
		var axial: float = offset.dot(basis.y)
		plane = maxf(plane,absf(axial))
		radial = maxf(radial,(offset-basis.y*axial).length())
	var reason: String = "ok"
	if not center.is_finite() or not is_finite(radial) or not is_finite(plane):
		return _invalid("nonfinite_fit")
	if radial>radius+FIT_TOLERANCE_M:
		reason = "radial_outside_opening"
	elif plane>_half_thickness(kind,radius)+FIT_TOLERANCE_M:
		reason = "plane_outside_band"
	return {"valid":reason=="ok","reason":reason,"center":center,"axis":basis.y,
		"max_radial_m":radial,"max_plane_m":plane,"transform":Transform3D(basis,center)}

## Local +Y is the opening axis. The mesh contains no collision or solver state.
static func make_node(record: Dictionary) -> MeshInstance3D:
	if not _geometry_valid(record):
		return null
	var radius: float = record.radius_m
	var kind: int = record.kind
	var thickness: float = _half_thickness(kind,radius)
	var instance := MeshInstance3D.new()
	if kind==2:
		instance.mesh = _clip_mesh(radius,thickness)
	else:
		var ring := TorusMesh.new()
		ring.outer_radius = radius+2.0*thickness
		ring.inner_radius = radius
		ring.rings = 32
		ring.ring_segments = 12
		instance.mesh = ring
	var material := StandardMaterial3D.new()
	material.albedo_color = record.color
	material.roughness = 0.85 if kind==1 else 0.45
	if material.albedo_color.a<1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	instance.material_override = material
	return instance

static func _clip_mesh(radius: float, thickness: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arm := BoxMesh.new()
	arm.size = Vector3(2.0*thickness,2.0*thickness,2.0*(radius+thickness))
	for side: float in [-1.0,1.0]:
		surface.append_from(arm,0,Transform3D(Basis.IDENTITY,Vector3(side*(radius+thickness),0.0,0.0)))
	var bridge := BoxMesh.new()
	bridge.size = Vector3(2.0*radius,2.0*thickness,2.0*thickness)
	surface.append_from(bridge,0,Transform3D(Basis.IDENTITY,Vector3(0.0,0.0,radius+thickness)))
	return surface.commit()
