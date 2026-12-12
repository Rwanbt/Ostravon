extends RefCounted
## Experimental rest renderer: one compact RGBA32F texel per source knot
## (xyz in body-local metres, w normalized arc). Shared indexed strips are
## instanced by knot count; vertices are expanded in the GPU vertex shader.
## No persistent CPU tube vertex/index duplication, transported frame, or
## source simplification. Static comparison only: no attachment/simulation API.
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const SHADER = preload("res://systems/character/groom/rendering/hair_gpu_ribbon.gdshader")
const Appearance = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
const TEX_WIDTH: int = 2048
const MAX_POINTS: int = 64
const MIN_EDGE: float = 0.000001
const MAX_COORD: float = 10.0
const MAX_LENGTH: float = 1.000002
const INSTANCE_FLOATS: int = 16
const MAX_SOURCE_POINTS: int = Limits.MAX_ROOTS*MAX_POINTS

## Pure data packing; reject invalid input atomically, deterministic ID order.
## Pins are not implemented in the experimental renderer. Even though a static
## centerline can contain an attachment, its constraint semantics must not be lost.
static func pack(curves: Dictionary, widths: Dictionary, radius: float, visual_scale: float = 1.0, variation: float = 0.5, pins: Dictionary = {}) -> Dictionary:
	var start: int = Time.get_ticks_usec()
	if curves.is_empty() or curves.size()>Limits.MAX_ROOTS or widths.size()>curves.size() or pins.size()>curves.size() or not _range(radius,0.00001,0.00015) or not _range(visual_scale,1.0,4.0) or not _range(variation,0.0,1.0):
		return {}
	for id: Variant in pins:
		if not curves.has(id) or not pins[id] is Array or not pins[id].is_empty():
			return {}
	for id: Variant in widths:
		if not curves.has(id) or not _range(widths[id],0.25,1.0):
			return {}
	var ids: Array[int] = []
	var total: int = 0
	var groups: Dictionary = {}
	for id: Variant in curves:
		if not id is int or id<0 or id>=Limits.MAX_ROOTS or not curves[id] is PackedVector3Array:
			return {}
		var n: int = curves[id].size()
		if n<2 or n>MAX_POINTS:
			return {}
		ids.append(id)
		total += n
		if not groups.has(n):
			groups[n] = []
	if total>MAX_SOURCE_POINTS:
		return {}
	ids.sort()
	for id: int in ids:
		groups[curves[id].size()].append(id)
	var height: int = ceili(float(total)/TEX_WIDTH)
	var data := PackedFloat32Array()
	if data.resize(TEX_WIDTH*height*4)!=OK:
		return {}
	var minimum := Vector3(INF,INF,INF)
	var maximum := Vector3(-INF,-INF,-INF)
	var cursor: int = 0
	var length_sum: float = 0.0
	var group_rows: Array[Dictionary] = []
	var counts: Array = groups.keys()
	counts.sort()
	for count: int in counts:
		var group_ids: Array = groups[count]
		var buffer := PackedFloat32Array()
		if buffer.resize(group_ids.size()*INSTANCE_FLOATS)!=OK:
			return {}
		for index: int in group_ids.size():
			var id: int = group_ids[index]
			var points: PackedVector3Array = curves[id]
			var arc := PackedFloat64Array()
			arc.resize(count)
			var length: float = 0.0
			for i: int in count:
				var point: Vector3 = points[i]
				if not point.is_finite() or point.abs()[point.abs().max_axis_index()]>MAX_COORD:
					return {}
				minimum = minimum.min(point)
				maximum = maximum.max(point)
				if i>0:
					var edge: float = point.distance_to(points[i-1])
					if not is_finite(edge) or edge<MIN_EDGE:
						return {}
					length += edge
					arc[i] = length
			if length>MAX_LENGTH:
				return {}
			length_sum += length
			# Same physical radius and seeded width/tone draw as independent tubes.
			# No terminal shortening: the candidate intentionally retains the source.
			var rng := RandomNumberGenerator.new()
			rng.seed = id+918273
			rng.randf()
			rng.randf()
			rng.randf()
			var width_scale: float = 1.0+rng.randf_range(-0.2,0.2)*variation
			var tone: float = 1.0-rng.randf()*0.22*variation
			var base: int = index*INSTANCE_FLOATS
			# Transform3D row-major identity + four float custom attributes.
			buffer[base] = 1.0
			buffer[base+5] = 1.0
			buffer[base+10] = 1.0
			buffer[base+12] = float(cursor) # exact integer under 2^24
			buffer[base+13] = radius*visual_scale*float(widths.get(id,1.0))*width_scale
			buffer[base+14] = tone
			buffer[base+15] = float(id)
			for i: int in count:
				var offset: int = (cursor+i)*4
				data[offset] = points[i].x
				data[offset+1] = points[i].y
				data[offset+2] = points[i].z
				data[offset+3] = arc[i]/length
			cursor += count
		group_rows.append({"points":count,"ids":PackedInt32Array(group_ids),"buffer":buffer,"instances":group_ids.size()})
	var bounds := AABB(minimum,maximum-minimum).grow(radius*visual_scale*1.1+0.001)
	return {"data":data,"size":Vector2i(TEX_WIDTH,height),"groups":group_rows,"bounds":bounds,"source_count":ids.size(),"source_points":total,"source_length_m":length_sum,"triangles":2*(total-ids.size()),"vertices":2*total,"texture_bytes":data.size()*4,"instance_bytes":ids.size()*INSTANCE_FLOATS*4,"pack_ms":(Time.get_ticks_usec()-start)/1000.0}

static func _range(v: Variant, lo: float, hi: float) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and v>=lo and v<=hi

## A single tiny strip per knot count, reused by every instance.
static func _strip(count: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i: int in count:
		vertices.append(Vector3(-0.5,float(i),0.0))
		vertices.append(Vector3(0.5,float(i),0.0))
		uvs.append(Vector2(float(i),-1.0))
		uvs.append(Vector2(float(i),1.0))
		if i>0:
			var j: int = i*2
			indices.append_array(PackedInt32Array([j-2,j,j-1,j-1,j,j+1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

## Construct an unpublished render-only node. Caller owns the node and attaches
## it under the same body transform as the historical fiber mesh.
static func build(curves: Dictionary, widths: Dictionary, radius: float, material: ShaderMaterial, visual_scale: float = 1.0, variation: float = 0.5, pins: Dictionary = {}) -> Dictionary:
	var start: int = Time.get_ticks_usec()
	if material==null:
		return {}
	var packed: Dictionary = pack(curves,widths,radius,visual_scale,variation,pins)
	if packed.is_empty():
		return {}
	var result: Dictionary = build_packed(packed,material)
	if not result.is_empty():
		result.build_ms = (Time.get_ticks_usec()-start)/1000.0
	return result

## Main-thread publication of trusted internal pack() output. Never pass a
## disk/network document here. Worker threads may pack but not create nodes.
static func build_packed(packed: Dictionary, material: ShaderMaterial) -> Dictionary:
	if material==null or packed.is_empty():
		return {}
	var start: int = Time.get_ticks_usec()
	var size: Vector2i = packed.size
	var data: PackedFloat32Array = packed.data
	var image: Image = Image.create_from_data(size.x,size.y,false,Image.FORMAT_RGBAF,data.to_byte_array())
	if image==null or image.is_empty():
		return {}
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	if texture==null:
		return {}
	var node := Node3D.new()
	node.name = "ExperimentalGpuRibbonGroom"
	var materials: Array[ShaderMaterial] = []
	for group: Dictionary in packed.groups:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		for key: String in Appearance.DEFAULTS:
			m.set_shader_parameter(key,material.get_shader_parameter(key))
		for key: String in ["density_valid","density_volume","density_min","density_size","density_cell_m","density_decode","occlusion_strength"]:
			m.set_shader_parameter(key,material.get_shader_parameter(key))
		m.set_shader_parameter("curve_data",texture)
		m.set_shader_parameter("knot_count",group.points)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = _strip(group.points)
		multi.instance_count = group.instances
		multi.buffer = group.buffer
		multi.custom_aabb = packed.bounds
		var child := MultiMeshInstance3D.new()
		child.multimesh = multi
		child.material_override = m
		# Explicitly no shadow pass qualification for this view-facing geometry.
		child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		child.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		node.add_child(child)
		materials.append(m)
	var result: Dictionary = packed.duplicate()
	result.erase("data")
	result.erase("groups")
	result.node = node
	result.materials = materials
	result.group_count = packed.groups.size()
	result.build_ms = (Time.get_ticks_usec()-start)/1000.0
	return result
