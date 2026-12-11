extends RefCounted
## One two-sided ribbon per canonical parent. Atlas alpha is projected from
## the actual expanded strands, not an external texture or invented bundle.
## Rest-preview only: pins deliberately refused until a hybrid path exists.
const Frames = preload("res://systems/character/groom/curves/curve_frames.gd")
const SHADER = preload("res://systems/character/groom/rendering/hair_card.gdshader")
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const MAX_STRANDS: int = Limits.MAX_ROOTS
const MAX_PARENTS: int = 768
const COLS: int = 16
const TILE_W: int = 32
const TILE_H: int = 64
const GUTTER: int = 2
const CELL_W: int = TILE_W+GUTTER*2
const CELL_H: int = TILE_H+GUTTER*2
const EPS: float = 0.000001


static func build(strands: Dictionary, radius: float, visual_scale: float = 1.0, max_samples: int = 12, max_vertices: int = 1200000) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	if not is_finite(radius) or radius<0.00001 or radius>0.00015 or not is_finite(visual_scale) or visual_scale<1.0 or visual_scale>4.0 or max_samples<4 or max_samples>64 or max_vertices<12 or max_vertices>Limits.HIGH_DENSITY_VERTICES:
		return {}
	var curves: Variant = strands.get("curves")
	var parents: Variant = strands.get("parents")
	var widths: Variant = strands.get("width_scales")
	var pins: Variant = strands.get("pin_fractions")
	if not curves is Dictionary or not parents is Dictionary or not widths is Dictionary or not pins is Dictionary:
		return {}
	if curves.is_empty() or curves.size()>MAX_STRANDS or parents.size()!=curves.size() or widths.size()>curves.size() or not pins.is_empty():
		return {}
	var ids: Array[int] = []
	for id: Variant in curves:
		if not id is int or id<0 or id>=MAX_STRANDS or not curves[id] is PackedVector3Array:
			return {}
		var parent: Variant = parents.get(id)
		var width: Variant = widths.get(id,1.0)
		if not parent is int or parent<0 or parent>=MAX_PARENTS or not (width is float or width is int) or not is_finite(float(width)) or width<0.25 or width>1.0:
			return {}
		ids.append(id)
	for id: Variant in widths:
		if not curves.has(id):
			return {}
	ids.sort()
	var groups: Dictionary = {}
	for id: int in ids:
		var parent: int = parents[id]
		if not groups.has(parent):
			groups[parent] = []
		groups[parent].append(id)
	var group_ids: Array[int] = []
	group_ids.assign(groups.keys())
	group_ids.sort()
	var samples: int = mini(max_samples,12)
	if group_ids.size()*samples*2>max_vertices:
		return {}
	var atlas_w: int = mini(COLS,group_ids.size())*CELL_W
	var atlas_h: int = ceili(float(group_ids.size())/COLS)*CELL_H
	var bytes := PackedByteArray()
	bytes.resize(atlas_w*atlas_h*4)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var max_depth: float = 0.0
	var max_width: float = 0.0
	var alpha_sum: float = 0.0
	var covered: int = 0
	for tile: int in group_ids.size():
		var card: Dictionary = _card(groups[group_ids[tile]],curves,widths,radius*visual_scale,samples)
		if card.is_empty():
			return {}
		max_depth = maxf(max_depth,card.depth)
		max_width = maxf(max_width,card.max_width)
		var x0: int = (tile%COLS)*CELL_W+GUTTER
		var y0: int = (tile/COLS)*CELL_H+GUTTER
		var raster: Dictionary = _raster(card,atlas_w,x0,y0,bytes)
		alpha_sum += raster.alpha_sum
		covered += raster.covered
		var base: int = vertices.size()
		for row: int in samples:
			var frame: Basis = card.frames[row]
			var center: Vector3 = card.centers[row]
			for sign: float in [-1.0,1.0]:
				vertices.append(center+frame.x*card.half_widths[row]*sign)
				normals.append(frame.z)
				tangents.append_array(PackedFloat32Array([frame.y.x,frame.y.y,frame.y.z,1.0]))
				uvs.append(Vector2((x0+0.5+(TILE_W-1)*(sign+1.0)*0.5)/atlas_w,(y0+0.5+float(row)/(samples-1)*(TILE_H-1))/atlas_h))
			if row>0:
				var a: int = base+(row-1)*2
				indices.append_array(PackedInt32Array([a,a+2,a+1,a+1,a+2,a+3]))
	var atlas: Image = Image.create_from_data(atlas_w,atlas_h,false,Image.FORMAT_RGBA8,bytes)
	if atlas==null or atlas.is_empty():
		return {}
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("strand_atlas",ImageTexture.create_from_image(atlas))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material)
	return {"mesh":mesh,"atlas_image":atlas,"fibers":ids.size(),"vertices":vertices.size(),
		"triangles":indices.size()/3,"skipped_roots":0,"card_count":group_ids.size(),
		"card_samples":samples,"card_atlas_width":atlas_w,"card_atlas_height":atlas_h,
		"card_max_projection_depth_m":max_depth,"card_max_width_m":max_width,
		"card_mean_alpha":alpha_sum/(group_ids.size()*TILE_W*TILE_H),
		"card_covered_texels":covered,"card_build_ms":(Time.get_ticks_usec()-started)/1000.0}


static func _resample(points: PackedVector3Array, samples: int) -> PackedVector3Array:
	if points.size()<4 or points.size()>64 or not points[0].is_finite() or points[0].length()>10.0:
		return PackedVector3Array()
	var arc := PackedFloat64Array([0.0])
	for i: int in range(1,points.size()):
		var distance: float = points[i].distance_to(points[i-1])
		if not points[i].is_finite() or points[i].length()>10.0 or not is_finite(distance) or distance<EPS:
			return PackedVector3Array()
		arc.append(arc[-1]+distance)
	if arc[-1]>2.0:
		return PackedVector3Array()
	var result := PackedVector3Array()
	var cursor: int = 1
	for row: int in samples:
		var d: float = arc[-1]*row/(samples-1)
		while cursor<arc.size()-1 and arc[cursor]<d:
			cursor += 1
		result.append(points[cursor-1].lerp(points[cursor],clampf((d-arc[cursor-1])/(arc[cursor]-arc[cursor-1]),0.0,1.0)))
	return result


static func _card(ids: Array, curves: Dictionary, widths: Dictionary, radius: float, samples: int) -> Dictionary:
	var lines: Array[PackedVector3Array] = []
	var centers := PackedVector3Array()
	centers.resize(samples)
	for id: int in ids:
		var points: PackedVector3Array = _resample(curves[id],samples)
		if points.size()!=samples:
			return {}
		lines.append(points)
		for row: int in samples:
			centers[row] += points[row]/float(ids.size())
	var axis: Vector3 = (centers[1]-centers[0]).normalized()
	if axis.length_squared()<EPS:
		return {}
	var side := Vector3.ZERO
	for points: PackedVector3Array in lines:
		var delta: Vector3 = points[0]-centers[0]
		delta -= axis*axis.dot(delta)
		if delta.length_squared()>side.length_squared():
			side = delta
	var frames: Array[Basis] = Frames.transport(centers,side)
	if frames.size()!=samples:
		return {}
	var half_widths := PackedFloat32Array()
	var depth: float = 0.0
	var max_width: float = 0.0
	for row: int in samples:
		var half_width: float = radius*2.0
		for i: int in lines.size():
			var delta: Vector3 = lines[i][row]-centers[row]
			half_width = maxf(half_width,absf(delta.dot(frames[row].x))+radius*float(widths.get(ids[i],1.0)))
			depth = maxf(depth,absf(delta.dot(frames[row].z)))
		# Two interior transparent texels at the sides, plus external gutters.
		half_width *= float(TILE_W)/float(TILE_W-4)
		if not is_finite(half_width) or half_width>0.10:
			return {}
		half_widths.append(half_width)
		max_width = maxf(max_width,half_width*2.0)
	return {"lines":lines,"ids":ids,"widths":widths,"radius":radius,"centers":centers,
		"frames":frames,"half_widths":half_widths,"depth":depth,"max_width":max_width}


static func _raster(card: Dictionary, atlas_w: int, x0: int, y0: int, bytes: PackedByteArray) -> Dictionary:
	var lines: Array[PackedVector3Array] = card.lines
	var samples: int = card.centers.size()
	var alpha_sum: float = 0.0
	var covered: int = 0
	for y: int in TILE_H:
		var f: float = float(y)/(TILE_H-1)*(samples-1)
		var lo: int = mini(floori(f),samples-2)
		var t: float = f-lo
		var center: Vector3 = card.centers[lo].lerp(card.centers[lo+1],t)
		var edge: Vector3 = (card.frames[lo].x*card.half_widths[lo]).lerp(card.frames[lo+1].x*card.half_widths[lo+1],t)
		var half_width: float = maxf(edge.length(),EPS)
		var side: Vector3 = edge/half_width
		var mass := PackedFloat32Array()
		var tones := PackedFloat32Array()
		mass.resize(TILE_W)
		tones.resize(TILE_W)
		for i: int in lines.size():
			var delta: Vector3 = lines[i][lo].lerp(lines[i][lo+1],t)-center
			var x: float = (0.5+delta.dot(side)/(2.0*half_width))*(TILE_W-1)+0.5
			var r: float = card.radius*float(card.widths.get(card.ids[i],1.0))/(2.0*half_width)*(TILE_W-1)
			var tone: float = 0.65+0.35*float((int(card.ids[i])*173+37)%101)/100.0
			for pixel: int in range(maxi(0,floori(x-r)),mini(TILE_W,ceili(x+r))):
				var weight: float = maxf(0.0,minf(float(pixel+1),x+r)-maxf(float(pixel),x-r))
				mass[pixel] += weight
				tones[pixel] += weight*tone
		for x: int in TILE_W:
			var index: int = ((y0+y)*atlas_w+x0+x)*4
			var alpha: float = 1.0-exp(-mass[x])
			bytes[index] = roundi(255.0*tones[x]/mass[x]) if mass[x]>EPS else 255
			bytes[index+1] = 128
			bytes[index+2] = 128
			bytes[index+3] = roundi(255.0*alpha)
			alpha_sum += alpha
			covered += int(alpha>=0.12)
	return {"alpha_sum":alpha_sum,"covered":covered}
