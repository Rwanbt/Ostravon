extends RefCounted
## H2 static authoring representation. Each source ID is assigned exactly
## once: core ribbons or individual finishing fibres. Never mutate the groom.
const Core = preload("res://systems/character/groom/rendering/scalp_core_layer.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")


static func build(strands: Dictionary, normals: PackedVector3Array, labels: Dictionary, radius: float, visual_scale: float, options: Dictionary, adaptive: bool = false, coverage: bool = false, upper: bool = false) -> Dictionary:
	if upper and not coverage:
		return {}
	var curves: Variant = strands.get("curves")
	var parents: Variant = strands.get("parents")
	var pins: Variant = strands.get("pin_fractions")
	var widths: Variant = strands.get("width_scales")
	if not curves is Dictionary or not parents is Dictionary or not pins is Dictionary or not widths is Dictionary:
		return {}
	if curves.is_empty() or curves.size()>Volume.MAX_INDEPENDENT_ROOTS or parents.size()!=curves.size():
		return {}
	var validated: Dictionary = options.duplicate(true)
	validated.independent_roots = true
	validated.spread_m = 0.0
	validated.pin_fractions = pins
	validated.width_scales = widths
	if Volume._config(curves,validated).is_empty():
		return {}
	var budget: int = validated.get("max_vertices",Volume.DEFAULT_VERTICES)
	var samples: int = validated.get("max_samples",32)
	# Reserve the minimum four points per finishing fibre before allocating
	# the small core budget. The joint vertex ceiling is never relaxed.
	var core_budget: int = mini(36864,maxi(0,budget-curves.size()*4*Volume.SIDES))
	var core: Dictionary = Core.build(strands,normals,labels,radius,{"max_samples":mini(samples,12),"max_vertices":core_budget,"visual_scale":visual_scale,"adaptive":adaptive,"coverage":coverage})
	if core.is_empty() or not core.get("consumed_ids") is PackedInt32Array or not core.get("metrics") is Dictionary:
		return {}
	var core_mesh: Variant = core.get("mesh")
	var consumed: Dictionary = {}
	var protected: Dictionary = {}
	for id: Variant in pins:
		if not curves.has(id) or not pins[id] is Array:
			return {}
		if not pins[id].is_empty():
			protected[parents[id]] = true
	for parent: Variant in labels:
		if labels[parent]>=768:
			protected[parent] = true
	for id: int in core.consumed_ids:
		if not curves.has(id) or consumed.has(id) or protected.has(parents[id]):
			return {}
		consumed[id] = true
	if consumed.size()>curves.size()/2:
		return {}
	var core_vertices: int = 0
	var core_triangles: int = 0
	if not consumed.is_empty():
		if not core_mesh is ArrayMesh or core_mesh.get_surface_count()!=1 or core_mesh.surface_get_material(0)==null:
			return {}
		core_vertices = core_mesh.surface_get_array_len(0)
		core_triangles = core_mesh.surface_get_array_index_len(0)/3
		if core_vertices<=0 or core_vertices>core_budget or core_triangles<=0:
			return {}
	elif core_mesh!=null:
		return {}
	var remaining: Dictionary[int,PackedVector3Array] = {}
	var retained_pins: Dictionary = {}
	var retained_widths: Dictionary = {}
	for id: int in curves:
		if consumed.has(id):
			continue
		remaining[id] = curves[id]
		if pins.has(id):
			retained_pins[id] = pins[id]
		if widths.has(id):
			retained_widths[id] = widths[id]
	var tube_options: Dictionary = validated.duplicate()
	tube_options.pin_fractions = retained_pins
	tube_options.width_scales = retained_widths
	tube_options.max_vertices = budget-core_vertices
	if remaining.size()<=Volume.Limits.HIGH_DENSITY_ROOTS:
		tube_options.max_vertices = mini(tube_options.max_vertices,Volume.Limits.HIGH_DENSITY_VERTICES)
	var upper_selection: Dictionary = {}
	if upper:
		upper_selection = _upper_selection(remaining,strands,normals,protected,tube_options)
		tube_options.upper_ids = upper_selection.ids
		tube_options.max_samples = upper_selection.sample_cap
	var result: Dictionary = Volume.build(remaining,1,radius,visual_scale,tube_options)
	if result.is_empty() or result.skipped_roots!=0 or result.fibers!=remaining.size():
		return {}
	var mesh: ArrayMesh = result.mesh
	result.layered_core_surface = -1
	if core_vertices>0:
		result.layered_core_surface = mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,core_mesh.surface_get_arrays(0))
		mesh.surface_set_material(result.layered_core_surface,core_mesh.surface_get_material(0))
	result.vertices += core_vertices
	result.triangles += core_triangles
	if result.vertices>budget:
		return {}
	result.max_vertices = budget
	result.layered_source_fibers = curves.size()
	result.layered_tube_fibers = remaining.size()
	result.layered_core_fibers = consumed.size()
	result.layered_core_vertices = core_vertices
	result.layered_core_triangles = core_triangles
	if upper:
		result.layered_upper_sources = upper_selection.ids.size()
		result.layered_finishing_sources = remaining.size()-upper_selection.ids.size()
		result.layered_upper_candidates = upper_selection.candidates
		result.layered_upper_reserved_vertices = upper_selection.extra_vertices
		result.layered_upper_sides = Volume.UPPER_SIDES
	for key: String in core.metrics:
		if key not in ["mesh","consumed_ids","vertices","triangles"]:
			result["layered_"+key] = core.metrics[key]
	# Existing UI's fibers field counts the source population for mixed modes.
	result.fibers = curves.size()
	return result

## Allocate spare vertex capacity to the outer half of the retained strands
## in each local parent. Never alter radius, trajectory, root or source count.
## All protected and thin fibres keep the exact original tube representation.
static func _upper_selection(remaining: Dictionary, strands: Dictionary, normals: PackedVector3Array, protected: Dictionary, options: Dictionary) -> Dictionary:
	var groups: Dictionary = {}
	var cap: int = options.get("max_samples",32)
	var budget: int = options.max_vertices
	var master: bool = remaining.size()>Volume.Limits.HIGH_DENSITY_ROOTS
	var largest: int = 4
	for id: int in remaining:
		largest = maxi(largest,remaining[id].size()+options.pin_fractions.get(id,[]).size())
	# The master builder uses a uniform cap. Bound its allocation pessimistically.
	if master:
		cap = mini(cap,mini(largest,budget/(remaining.size()*Volume.SIDES)))
	var base: int = 0
	for id: int in remaining:
		var line: PackedVector3Array = remaining[id]
		var count: int = cap if master else mini(cap,line.size()+options.pin_fractions.get(id,[]).size())
		base += count*Volume.SIDES
		var parent: int = strands.parents[id]
		if protected.has(parent) or float(strands.width_scales.get(id,1.0))<Core.MIN_WIDTH_SCALE:
			continue
		var normal: Vector3 = normals[id]
		var depth: float = ((line[line.size()/2]-line[0]).dot(normal)+(line[-1]-line[0]).dot(normal))*0.5
		if not groups.has(parent):
			groups[parent] = []
		groups[parent].append({"id":id,"depth":depth,"cost":count*(Volume.UPPER_SIDES-Volume.SIDES)})
	var candidates: Array = []
	for parent: int in groups:
		var group: Array = groups[parent]
		group.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.depth>b.depth or (a.depth==b.depth and a.id<b.id))
		for rank: int in range(group.size()/2):
			candidates.append(group[rank])
	candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.depth>b.depth or (a.depth==b.depth and a.id<b.id))
	var ids: Dictionary = {}
	var extra: int = 0
	var spare: int = maxi(0,budget-base)
	for entry: Dictionary in candidates:
		if extra+entry.cost>spare:
			continue
		ids[entry.id] = true
		extra += entry.cost
	return {"ids":ids,"sample_cap":cap,"candidates":candidates.size(),"extra_vertices":extra}
