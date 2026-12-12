extends RefCounted
## Conservative render-only relaxation of micro-clumps. Only an already valid
## pre-clump curve can replace its clumped version. A coarse orthographic
## head-local occupancy proxy guides selection, not a visibility/collision solve.
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const CELL_M: float = 0.003
const MAX_GRID: int = 256
const MAX_DISPLACEMENT_M: float = 0.003002
const MAX_EDGE_ERROR_M: float = 0.000002
const MAX_SEGMENT_STEPS: int = 8
const EPS: float = 0.00000001

static func apply(clumped: Dictionary, original: Dictionary, labels: Dictionary, head: Transform3D) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	for key: String in ["curves","parents","width_scales","pin_fractions"]:
		if not clumped.get(key) is Dictionary or not original.get(key) is Dictionary:
			return {}
	if clumped.curves.is_empty() or clumped.curves.size()>Limits.MAX_ROOTS or clumped.curves.size()!=original.curves.size() or clumped.parents!=original.parents or clumped.width_scales!=original.width_scales or clumped.pin_fractions!=original.pin_fractions:
		return {}
	if not head.origin.is_finite() or not head.basis.is_finite() or absf(head.basis.determinant()-1.0)>0.001:
		return {}
	var inverse: Transform3D = head.inverse()
	var ids: Array[int] = []
	var protected: Dictionary = {}
	var bounds: AABB
	for key: Variant in clumped.curves:
		if not key is int or key<0 or key>=Limits.MAX_ROOTS or not clumped.curves[key] is PackedVector3Array or not original.curves.get(key) is PackedVector3Array:
			return {}
		var parent: Variant = clumped.parents.get(key)
		var width: Variant = clumped.width_scales.get(key,1.0)
		if not parent is int or parent<0 or parent>=768 or not labels.get(parent,0) is int or not (width is float or width is int) or not is_finite(float(width)) or width<0.25 or width>1.0:
			return {}
		var line: PackedVector3Array = clumped.curves[key]
		var before: PackedVector3Array = original.curves[key]
		if line.size()<4 or line.size()>64 or line.size()!=before.size():
			return {}
		for i: int in line.size():
			if not line[i].is_finite() or not before[i].is_finite():
				return {}
		if line[0]!=before[0]:
			return {}
		if labels.get(parent,0)>=768 or not clumped.pin_fractions.get(key,[]).is_empty():
			protected[parent] = true
		var point: Vector3 = inverse*line[0]
		bounds = AABB(point,Vector3.ZERO) if ids.is_empty() else bounds.expand(point)
		ids.append(key)
	ids.sort()
	var result: Dictionary = clumped.duplicate()
	result.curves = clumped.curves.duplicate()
	var metrics: Dictionary = {"drape_changed":0,"drape_candidates":0,"drape_rejected":0,"drape_protected":0,"drape_max_displacement_m":0.0,"drape_energy_before":0.0,"drape_energy_after":0.0,"drape_mass_before":0.0,"drape_mass_after":0.0,"drape_cells":0}
	# Front depth gate and root-bounds ROI; no hidden-surface removal.
	var lo := Vector2(bounds.position.x,bounds.position.y)-Vector2.ONE*CELL_M
	var hi := Vector2(bounds.end.x,bounds.end.y)+Vector2.ONE*CELL_M
	var extent: Vector2 = (hi-lo)/CELL_M
	if extent.x>MAX_GRID-2 or extent.y>MAX_GRID-2 or bounds.size.z>0.75:
		return {}
	var size := Vector2i(ceili(extent.x)+2,ceili(extent.y)+2)
	var z_gate: float = bounds.position.z+bounds.size.z*0.45
	var grid := PackedFloat64Array()
	grid.resize(size.x*size.y)
	for id: int in ids:
		var footprint: Dictionary = _footprint(clumped.curves[id],inverse,lo,size,z_gate,float(clumped.width_scales.get(id,1.0)))
		for cell: int in footprint:
			grid[cell] += footprint[cell]
	var energy: float = 0.0
	var mass: float = 0.0
	for value: float in grid:
		energy += value*value
		mass += value
	metrics.drape_energy_before = energy
	metrics.drape_mass_before = mass
	metrics.drape_cells = grid.size()
	# Greedy updates use the current grid, so simultaneous moves cannot all
	# target the same low-density cell. Preserve mass inside the proxy ROI.
	for id: int in ids:
		var line: PackedVector3Array = clumped.curves[id]
		var before: PackedVector3Array = original.curves[id]
		if line==before:
			continue
		if protected.has(clumped.parents[id]) or float(clumped.width_scales.get(id,1.0))<0.70:
			metrics.drape_protected += 1
			continue
		metrics.drape_candidates += 1
		var displacement: float = _valid_replacement(line,before)
		if displacement<=0.0:
			metrics.drape_rejected += 1
			continue
		var width: float = float(clumped.width_scales.get(id,1.0))
		var old: Dictionary = _footprint(line,inverse,lo,size,z_gate,width)
		var new: Dictionary = _footprint(before,inverse,lo,size,z_gate,width)
		var delta: Dictionary = new.duplicate()
		var old_mass: float = 0.0
		var new_mass: float = 0.0
		for cell: int in old:
			old_mass += old[cell]
			delta[cell] = delta.get(cell,0.0)-old[cell]
		for cell: int in new:
			new_mass += new[cell]
		if old_mass<EPS or absf(new_mass-old_mass)>old_mass*0.005:
			metrics.drape_rejected += 1
			continue
		var change: float = 0.0
		for cell: int in delta:
			var d: float = delta[cell]
			change += d*(2.0*grid[cell]+d)
		if change>=-EPS:
			metrics.drape_rejected += 1
			continue
		for cell: int in delta:
			grid[cell] += delta[cell]
		result.curves[id] = before
		metrics.drape_changed += 1
		metrics.drape_max_displacement_m = maxf(metrics.drape_max_displacement_m,displacement)
	var final_energy: float = 0.0
	var final_mass: float = 0.0
	for value: float in grid:
		final_energy += value*value
		final_mass += value
	metrics.drape_energy_after = final_energy
	metrics.drape_mass_after = final_mass
	metrics.drape_ms = (Time.get_ticks_usec()-started)/1000.0
	result.merge(metrics,true)
	return result

static func _valid_replacement(line: PackedVector3Array, before: PackedVector3Array) -> float:
	if line[0]!=before[0] or line[1]!=before[1]:
		return -1.0
	var maximum: float = 0.0
	for i: int in range(1,line.size()):
		var a: Vector3 = line[i]-line[i-1]
		var b: Vector3 = before[i]-before[i-1]
		if a.length()<0.000001 or b.length()<0.000001 or absf(a.length()-b.length())>MAX_EDGE_ERROR_M or a.normalized().dot(b.normalized())<0.90:
			return -1.0
		maximum = maxf(maximum,line[i].distance_to(before[i]))
	return maximum if maximum<=MAX_DISPLACEMENT_M else -1.0

## Projected length-weighted samples, smooth bilinear deposition. Segment
## sampling is bounded at 8 steps, so long edges are only approximated.
static func _footprint(line: PackedVector3Array, inverse: Transform3D, lo: Vector2, size: Vector2i, z_gate: float, width: float) -> Dictionary:
	var bins: Dictionary = {}
	var a: Vector3 = inverse*line[0]
	for i: int in range(1,line.size()):
		var b: Vector3 = inverse*line[i]
		var projected: float = Vector2(b.x-a.x,b.y-a.y).length()
		var steps: int = clampi(ceili(projected/CELL_M),1,MAX_SEGMENT_STEPS)
		var weight: float = width*projected/steps
		for step: int in steps:
			var point: Vector3 = a.lerp(b,(float(step)+0.5)/steps)
			if point.z<z_gate:
				continue
			var uv: Vector2 = (Vector2(point.x,point.y)-lo)/CELL_M
			var cell := Vector2i(uv.floor())
			if cell.x<0 or cell.y<0 or cell.x>=size.x-1 or cell.y>=size.y-1:
				continue
			var f: Vector2 = uv-Vector2(cell)
			var index: int = cell.y*size.x+cell.x
			bins[index] = bins.get(index,0.0)+weight*(1.0-f.x)*(1.0-f.y)
			bins[index+1] = bins.get(index+1,0.0)+weight*f.x*(1.0-f.y)
			bins[index+size.x] = bins.get(index+size.x,0.0)+weight*(1.0-f.x)*f.y
			bins[index+size.x+1] = bins.get(index+size.x+1,0.0)+weight*f.x*f.y
		a = b
	return bins
