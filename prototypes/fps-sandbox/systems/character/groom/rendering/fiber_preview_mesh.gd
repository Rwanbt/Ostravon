extends RefCounted
## Physical-radius, opaque, triangular tubes for the rest preview. Each
## follicle represents a small bundle, not a fully sampled scalp. Children
## fan out from the same exact root; no claim of separate surface roots.
const Frames = preload("res://systems/character/groom/curves/curve_frames.gd")
const SIDES: int = 3
const MAX_VERTICES: int = 600000
const MAX_FIBERS: int = 8
const BUNDLE_RADIUS_M: float = 0.0025

static func build(curves: Dictionary[int,PackedVector3Array], fibers_per_root: int, radius: float, visual_scale: float = 1.0) -> Dictionary:
	if fibers_per_root<1 or fibers_per_root>MAX_FIBERS or not is_finite(radius) or radius<0.00001 or radius>0.00015 or curves.size()>768 or not is_finite(visual_scale) or visual_scale<1.0 or visual_scale>4.0:
		return {}
	var required: int = 0
	var ids: Array[int] = []
	ids.assign(curves.keys())
	ids.sort()
	for id: int in ids:
		if id<0 or id>=768 or curves[id].size()<4 or curves[id].size()>64:
			return {}
		required += curves[id].size()*SIDES*fibers_per_root
	if required>MAX_VERTICES:
		return {}
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var fibers: int = 0
	var skipped: int = 0
	for id: int in ids:
		var points: PackedVector3Array = curves[id]
		var valid: bool = true
		for i: int in points.size():
			if not points[i].is_finite() or (i>0 and points[i].distance_to(points[i-1])<0.000001):
				valid = false
				break
		if not valid:
			skipped += 1
			continue
		var frames: Array[Basis] = Frames.transport(points,Vector3.RIGHT)
		if frames.size()!=points.size():
			skipped += 1
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = id+918273
		for fiber: int in fibers_per_root:
			var offset := Vector2.ZERO
			if fiber>0:
				var angle: float = rng.randf_range(0.0,TAU)
				offset = Vector2(cos(angle),sin(angle))*BUNDLE_RADIUS_M*sqrt(rng.randf())
			var width: float = radius*visual_scale*rng.randf_range(0.8,1.2)
			var tone: float = rng.randf_range(0.75,1.0)
			var start: int = vertices.size()
			for i: int in points.size():
				var fraction: float = float(i)/float(points.size()-1)
				var envelope: float = smoothstep(0.0,0.12,fraction)*(1.0-0.65*smoothstep(0.4,1.0,fraction))
				var frame: Basis = frames[i]
				var center: Vector3 = points[i]+(frame.x*offset.x+frame.z*offset.y)*envelope
				var ring_radius: float = width*lerpf(1.0,0.12,smoothstep(0.7,1.0,fraction))
				for side: int in SIDES:
					var phase: float = float(side)*TAU/SIDES
					var normal: Vector3 = (frame.x*cos(phase)+frame.z*sin(phase)).normalized()
					vertices.append(center+normal*ring_radius)
					normals.append(normal)
					tangents.append_array(PackedFloat32Array([frame.y.x,frame.y.y,frame.y.z,1.0]))
					uvs.append(Vector2(fraction,float(side)/SIDES))
					colors.append(Color(tone,tone,tone,1.0))
				if i>0:
					_append_ring_indices(indices,start+(i-1)*SIDES)
			fibers += 1
	var mesh := ArrayMesh.new()
	if not vertices.is_empty():
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return {"mesh":mesh,"fibers":fibers,"vertices":vertices.size(),"triangles":indices.size()/3,"skipped_roots":skipped}

static func _append_ring_indices(indices: PackedInt32Array, start: int) -> void:
	for side: int in SIDES:
		var a: int = start+side
		var b: int = start+(side+1)%SIDES
		var c: int = a+SIDES
		var d: int = b+SIDES
		# Godot's front face is clockwise.
		indices.append_array(PackedInt32Array([a,d,c,a,b,d]))
