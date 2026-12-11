extends RefCounted
## Neutral body UV follicle coverage, not optical extinction or a scalp material.
## R8 values are linear, zero outside the conservative raster mask. No mipmaps.
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const MAX_FACES: int = 100000
const MAX_VERTICES: int = 100000
const MAX_RASTER_VISITS: int = 16000000
const MAX_CURVE_POINTS: int = 64
const MAX_COVERAGE: float = 0.88
const HEIGHT_SLOPE_M_PER_RAD: float = 0.13
const MAX_HAIRLINE_Y: float = 1.612
const MIN_HAIRLINE_Y: float = 1.510
const HALF_WIDTH_M: float = 0.075

## Each sample has three vertex indices (in mesh triangle order) and barycentrics.
## Only active, nondegenerate expanded strands deposit support. The curves may
## be morphed; the binding and density field remain in neutral body coordinates.
## Radius controls the lattice cell size, not actual fibre radius. A fixed
## effective follicle footprint approximates coverage independently of cell size.
## Invalid input or a raster budget failure returns {}; empty curves bake zero.
static func bake(mesh: ArrayMesh, triangles: PackedInt32Array, weights: PackedVector3Array, curves: Dictionary, width_scales: Dictionary, options: Dictionary = {}) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var config: Dictionary = _config(options)
	if config.is_empty() or weights.size()>Limits.MAX_ROOTS or triangles.size()!=weights.size()*3 or curves.size()>weights.size() or width_scales.size()>curves.size():
		return {}
	var geometry: Dictionary = _geometry(mesh)
	if geometry.is_empty():
		return {}
	var field: Dictionary = _field(geometry,triangles,weights,curves,width_scales,config.radius)
	if field.is_empty():
		return {}
	var raster: Dictionary = _raster(geometry,config.resolution)
	if raster.is_empty():
		return {}
	var output: Dictionary = _encode(raster,field,config)
	var coverage: Image = output.coverage
	var texture: ImageTexture = null
	if config.create_texture:
		texture = ImageTexture.create_from_image(coverage)
		if texture==null:
			return {}
	output["texture"] = texture
	output.metrics["active_roots"] = curves.size()
	output.metrics["raster_visits"] = raster.visits
	output.metrics["blocked_texels"] = raster.blocked
	output.metrics["grid_nodes"] = field.nodes.size()
	output.metrics["root_weight"] = field.mass
	output.metrics["bake_ms"] = (Time.get_ticks_usec()-started)/1000.0
	return output

static func _range(value: Variant, lower: float, upper: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=lower and value<=upper

static func _config(options: Dictionary) -> Dictionary:
	for key: Variant in options:
		if key not in ["resolution","radius_m","strength","create_texture"]:
			return {}
	var resolution: Variant = options.get("resolution",512)
	var radius: Variant = options.get("radius_m",0.003)
	var strength: Variant = options.get("strength",1.0)
	var create_texture: Variant = options.get("create_texture",true)
	if not resolution is int or resolution not in [512,1024] or not create_texture is bool or not _range(radius,0.0015,0.008) or not _range(strength,0.0,1.0):
		return {}
	return {"resolution":resolution,"radius":float(radius),"strength":float(strength),"create_texture":create_texture}

static func _geometry(mesh: ArrayMesh) -> Dictionary:
	if mesh==null or mesh.get_surface_count()!=1 or mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
		return {}
	var arrays: Array = mesh.surface_get_arrays(0)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array or not arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		return {}
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if vertices.is_empty() or vertices.size()>MAX_VERTICES or vertices.size()!=uvs.size() or indices.is_empty() or indices.size()%3!=0 or indices.size()>MAX_FACES*3:
		return {}
	for id: int in vertices.size():
		var uv: Vector2 = uvs[id]
		if not vertices[id].is_finite() or not uv.is_finite() or uv.x<0.0 or uv.x>1.0 or uv.y<0.0 or uv.y>1.0:
			return {}
	var faces: Dictionary = {}
	for offset: int in range(0,indices.size(),3):
		var face := Vector3i(indices[offset],indices[offset+1],indices[offset+2])
		if mini(face.x,mini(face.y,face.z))<0 or maxi(face.x,maxi(face.y,face.z))>=vertices.size():
			return {}
		faces[face] = true
	return {"vertices":vertices,"uvs":uvs,"indices":indices,"faces":faces}

static func _field(geometry: Dictionary, triangles: PackedInt32Array, weights: PackedVector3Array, curves: Dictionary, widths: Dictionary, cell: float) -> Dictionary:
	for id: Variant in widths:
		if not id is int or not curves.has(id) or not _range(widths[id],0.25,1.0):
			return {}
	var ids: Array = curves.keys()
	for id: Variant in ids:
		if not id is int or id<0 or id>=weights.size() or not _valid_curve(curves[id]):
			return {}
	ids.sort()
	var vertices: PackedVector3Array = geometry.vertices
	var nodes: Dictionary = {}
	var mass: float = 0.0
	for id: int in ids:
		var face := Vector3i(triangles[id*3],triangles[id*3+1],triangles[id*3+2])
		var bary: Vector3 = weights[id]
		if not geometry.faces.has(face) or not bary.is_finite() or minf(bary.x,minf(bary.y,bary.z))<0.0 or absf(bary.x+bary.y+bary.z-1.0)>0.00001:
			return {}
		var point: Vector3 = vertices[face.x]*bary.x+vertices[face.y]*bary.y+vertices[face.z]*bary.z
		if not point.is_finite() or Mask.signed_margin(point)<0.0 or point.y>2.0 or absf(point.z)>0.25:
			return {}
		var weight: float = float(widths.get(id,1.0))
		_splat(nodes,point/cell,weight)
		mass += weight
	return {"nodes":nodes,"mass":mass}

static func _valid_curve(value: Variant) -> bool:
	if not value is PackedVector3Array or value.size()<2 or value.size()>MAX_CURVE_POINTS:
		return false
	var length: float = 0.0
	for id: int in value.size():
		var point: Vector3 = value[id]
		if not point.is_finite():
			return false
		if id>0:
			length += point.distance_to(value[id-1])
	return is_finite(length) and length>0.000001 and length<=2.0

static func _splat(nodes: Dictionary, position: Vector3, mass: float) -> void:
	var base := Vector3i(position.floor())
	var fraction: Vector3 = position-Vector3(base)
	for z: int in 2:
		for y: int in 2:
			for x: int in 2:
				var weight: float = _weight(fraction,x,y,z)
				if weight>0.0:
					var key: Vector3i = base+Vector3i(x,y,z)
					nodes[key] = float(nodes.get(key,0.0))+mass*weight

static func _weight(fraction: Vector3, x: int, y: int, z: int) -> float:
	return (fraction.x if x else 1.0-fraction.x)*(fraction.y if y else 1.0-fraction.y)*(fraction.z if z else 1.0-fraction.z)

static func _sample(nodes: Dictionary, position: Vector3) -> float:
	var base := Vector3i(position.floor())
	var fraction: Vector3 = position-Vector3(base)
	var result: float = 0.0
	for z: int in 2:
		for y: int in 2:
			for x: int in 2:
				result += float(nodes.get(base+Vector3i(x,y,z),0.0))*_weight(fraction,x,y,z)
	return result

## Raster conservatively detects triangle/pixel overlap, including subpixel
## non-scalp faces. Any unsafe face blocks a texel regardless of face order.
static func _raster(geometry: Dictionary, resolution: int) -> Dictionary:
	var flags := PackedByteArray()
	var positions := PackedVector3Array()
	flags.resize(resolution*resolution)
	positions.resize(flags.size())
	var vertices: PackedVector3Array = geometry.vertices
	var uvs: PackedVector2Array = geometry.uvs
	var indices: PackedInt32Array = geometry.indices
	var visits: int = 0
	for offset: int in range(0,indices.size(),3):
		var a: int = indices[offset]
		var b: int = indices[offset+1]
		var c: int = indices[offset+2]
		var face: Dictionary = _raster_face(uvs[a]*resolution,uvs[b]*resolution,uvs[c]*resolution,vertices[a],vertices[b],vertices[c],resolution)
		visits += face.rect.size.x*face.rect.size.y
		if visits>MAX_RASTER_VISITS:
			return {}
		_draw_face(face,flags,positions,resolution)
	return {"flags":flags,"positions":positions,"visits":visits,"blocked":flags.count(2)}

static func _raster_face(uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, a: Vector3, b: Vector3, c: Vector3, resolution: int) -> Dictionary:
	var lower := Vector2i(uv_a.min(uv_b).min(uv_c).floor()).clamp(Vector2i.ZERO,Vector2i.ONE*(resolution-1))
	var upper := Vector2i(uv_a.max(uv_b).max(uv_c).floor()).clamp(Vector2i.ZERO,Vector2i.ONE*(resolution-1))
	var rect := Rect2i(lower,upper-lower+Vector2i.ONE)
	var u: Vector2 = uv_b-uv_a
	var v: Vector2 = uv_c-uv_a
	var det: float = u.cross(v)
	if absf(det)<0.00000001:
		return {"rect":rect,"degenerate":true}
	var grad_b := Vector2(v.y,-v.x)/det
	var grad_c := Vector2(-u.y,u.x)/det
	var grad_a: Vector2 = -grad_b-grad_c
	var dx: Vector3 = (b-a)*grad_b.x+(c-a)*grad_c.x
	var dy: Vector3 = (b-a)*grad_b.y+(c-a)*grad_c.y
	var radius: float = (dx.length()+dy.length())*0.5
	var pad := Vector3((absf(grad_a.x)+absf(grad_a.y))*0.5,(absf(grad_b.x)+absf(grad_b.y))*0.5,(absf(grad_c.x)+absf(grad_c.y))*0.5)
	var possible: bool = maxf(a.y,maxf(b.y,c.y))>=MIN_HAIRLINE_Y and minf(a.x,minf(b.x,c.x))<=HALF_WIDTH_M and maxf(a.x,maxf(b.x,c.x))>=-HALF_WIDTH_M
	return {"rect":rect,"degenerate":false,"uv":uv_a,"grad_b":grad_b,"grad_c":grad_c,"pad":pad,"a":a,"b":b,"c":c,"radius":radius,"possible":possible}

static func _draw_face(face: Dictionary, flags: PackedByteArray, positions: PackedVector3Array, resolution: int) -> void:
	var rect: Rect2i = face.rect
	for y: int in range(rect.position.y,rect.end.y):
		for x: int in range(rect.position.x,rect.end.x):
			var index: int = y*resolution+x
			if flags[index]==2:
				continue
			if face.degenerate:
				flags[index] = 2
				continue
			var delta: Vector2 = Vector2(x+0.5,y+0.5)-face.uv
			var wb: float = delta.dot(face.grad_b)
			var wc: float = delta.dot(face.grad_c)
			var wa: float = 1.0-wb-wc
			var bary := Vector3(wa,wb,wc)
			var padded: Vector3 = bary+face.pad
			# SAT: rectangle axes covered by bounding box; triangle edges
			# expanded by a half texel in their normal direction.
			if minf(padded.x,minf(padded.y,padded.z))< -0.000001:
				continue
			if not face.possible:
				flags[index] = 2
				continue
			var point: Vector3 = face.a*wa+face.b*wb+face.c*wc
			if not _safe_pixel(point,face.radius):
				flags[index] = 2
			elif minf(wa,minf(wb,wc))>= -0.000001:
				if flags[index]==1 and positions[index].distance_to(point)>0.001:
					flags[index] = 2
				else:
					flags[index] = 1
					positions[index] = point

## Bound the hairline's angular change over the whole physical pixel footprint.
## The maximum slope of the authored smoothstep height curve is <0.13 m/rad.
static func _safe_pixel(point: Vector3, radius: float) -> bool:
	if not point.is_finite() or not is_finite(radius) or absf(point.x)+radius>=HALF_WIDTH_M:
		return false
	if point.y-radius>MAX_HAIRLINE_Y:
		return true
	var horizontal: float = Vector2(point.x,point.z-Mask.CENTER_Z).length()
	if horizontal<=radius:
		return false
	var angular: float = asin(clampf(radius/horizontal,0.0,1.0))
	return Mask.signed_margin(point)>radius+HEIGHT_SLOPE_M_PER_RAD*angular

static func _encode(raster: Dictionary, field: Dictionary, config: Dictionary) -> Dictionary:
	var size: int = config.resolution
	var flags: PackedByteArray = raster.flags
	var positions: PackedVector3Array = raster.positions
	var mask_bytes := PackedByteArray()
	var bytes := PackedByteArray()
	mask_bytes.resize(flags.size())
	bytes.resize(flags.size())
	var count: int = 0
	var covered: int = 0
	var sum: float = 0.0
	var peak: float = 0.0
	# Effective footprint is artistic, fixed at 1.5 mm radius; lattice
	# density scales by cell area rather than by atlas texel area.
	var scale: float = PI*0.0015*0.0015/(config.radius*config.radius)
	for y: int in range(1,size-1):
		for x: int in range(1,size-1):
			var index: int = y*size+x
			if flags[index]!=1 or not _safe_neighbors(flags,index,size):
				continue
			mask_bytes[index] = 255
			count += 1
			var point: Vector3 = positions[index]
			var density: float = _sample(field.nodes,point/config.radius)*scale
			var taper: float = smoothstep(0.0,0.008,Mask.signed_margin(point))
			# Retain density contrast even at the 98k authoring limit.
			var value: int = roundi(255.0*MAX_COVERAGE*(density/(density+0.7))*taper*config.strength)
			bytes[index] = clampi(value,0,255)
			covered += int(value>0)
			sum += float(value)/255.0
			peak = maxf(peak,float(value)/255.0)
	return {"coverage":Image.create_from_data(size,size,false,Image.FORMAT_R8,bytes),"mask":Image.create_from_data(size,size,false,Image.FORMAT_R8,mask_bytes),"metrics":{"resolution":size,"mask_texels":count,"covered_texels":covered,"mean_coverage":sum/maxi(1,count),"peak_coverage":peak}}

## One texel of guard band prevents base-level bilinear bleed into unsafe UVs.
static func _safe_neighbors(flags: PackedByteArray, index: int, size: int) -> bool:
	for y: int in range(-1,2):
		for x: int in range(-1,2):
			if flags[index+y*size+x]!=1:
				return false
	return true
