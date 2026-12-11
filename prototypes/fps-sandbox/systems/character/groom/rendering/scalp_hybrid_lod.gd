extends RefCounted
## Mixed rest-preview: retain every strand of pinned/protected parents as tubes.
## The remaining parents are projected into original cards, never duplicated.
const Cards = preload("res://systems/character/groom/rendering/scalp_hair_cards.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const PROTECTED_LABEL: int = 768


static func build(strands: Dictionary, labels: Dictionary, radius: float, visual_scale: float, options: Dictionary) -> Dictionary:
	var curves: Variant = strands.get("curves")
	var parents: Variant = strands.get("parents")
	var widths: Variant = strands.get("width_scales")
	var pins: Variant = strands.get("pin_fractions")
	if not curves is Dictionary or not parents is Dictionary or not widths is Dictionary or not pins is Dictionary:
		return {}
	if curves.is_empty() or curves.size()>Volume.MAX_INDEPENDENT_ROOTS or parents.size()!=curves.size() or labels.size()>Volume.MAX_ROOTS:
		return {}
	var samples: Variant = options.get("max_samples",32)
	var budget: Variant = options.get("max_vertices",Volume.DEFAULT_VERTICES)
	if not samples is int or samples<4 or samples>64 or not budget is int or budget<12 or budget>Volume.Limits.MASTER_VERTICES:
		return {}
	for parent: Variant in labels:
		if not parent is int or parent<0 or parent>=Volume.MAX_ROOTS or not labels[parent] is int:
			return {}
	var protected: Dictionary = {}
	for id: Variant in curves:
		if not id is int or id<0 or id>=Volume.MAX_INDEPENDENT_ROOTS or not curves[id] is PackedVector3Array:
			return {}
		var parent: Variant = parents.get(id)
		if not parent is int or parent<0 or parent>=Volume.MAX_ROOTS:
			return {}
		if labels.get(parent,0)>=PROTECTED_LABEL:
			protected[parent] = true
	for id: Variant in pins:
		if not curves.has(id) or not pins[id] is Array:
			return {}
		if not pins[id].is_empty():
			protected[parents[id]] = true
	for id: Variant in widths:
		if not curves.has(id):
			return {}
	var validated_options: Dictionary = options.duplicate(true)
	validated_options.independent_roots = true
	validated_options.spread_m = 0.0
	validated_options.pin_fractions = pins
	validated_options.width_scales = widths
	if Volume._config(curves,validated_options).is_empty():
		return {}
	var card_curves: Dictionary[int,PackedVector3Array] = {}
	var card_parents: Dictionary = {}
	var card_widths: Dictionary = {}
	var tube_curves: Dictionary[int,PackedVector3Array] = {}
	var tube_pins: Dictionary = {}
	var tube_widths: Dictionary = {}
	for id: int in curves:
		if protected.has(parents[id]):
			tube_curves[id] = curves[id]
			if pins.has(id):
				tube_pins[id] = pins[id]
			if widths.has(id):
				tube_widths[id] = widths[id]
		else:
			card_curves[id] = curves[id]
			card_parents[id] = parents[id]
			if widths.has(id):
				card_widths[id] = widths[id]
	# No cards possible: caller must explicitly fall back to reference.
	if card_curves.is_empty():
		return {}
	var card_groups: Dictionary = {}
	for parent: int in card_parents.values():
		card_groups[parent] = true
	var card_vertices: int = card_groups.size()*mini(samples,12)*2
	var tube_budget: int = budget-card_vertices
	if card_vertices>budget or (not tube_curves.is_empty() and tube_budget<12):
		return {}
	var tubes: Dictionary = {}
	if not tube_curves.is_empty():
		var tube_options: Dictionary = options.duplicate(true)
		tube_options.independent_roots = true
		tube_options.spread_m = 0.0
		tube_options.pin_fractions = tube_pins
		tube_options.width_scales = tube_widths
		tube_options.max_vertices = tube_budget
		if tube_curves.size()<=Volume.Limits.HIGH_DENSITY_ROOTS:
			tube_options.max_vertices = mini(tube_budget,Volume.Limits.HIGH_DENSITY_VERTICES)
		tubes = Volume.build(tube_curves,1,radius,visual_scale,tube_options)
		if tubes.is_empty() or tubes.skipped_roots!=0 or tubes.fibers!=tube_curves.size():
			return {}
	var result: Dictionary = Cards.build({"curves":card_curves,"parents":card_parents,"width_scales":card_widths,"pin_fractions":{}},radius,visual_scale,samples,maxi(12,card_vertices))
	if result.is_empty():
		return {}
	result.hybrid_card_source_fibers = card_curves.size()
	result.hybrid_tube_fibers = tube_curves.size()
	result.hybrid_protected_parents = protected.size()
	result.hybrid_tube_surface = -1
	if not tubes.is_empty():
		# Card material remains on surface 0. Caller binds its fibre material to 1.
		for surface: int in tubes.mesh.get_surface_count():
			result.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,tubes.mesh.surface_get_arrays(surface))
		result.hybrid_tube_surface = 1
		result.vertices += tubes.vertices
		result.triangles += tubes.triangles
		for metric: String in ["pin_samples","max_pin_offset_m","max_pin_radius_m","effective_samples_min","effective_samples_max"]:
			result[metric] = tubes[metric]
	result.fibers = curves.size()
	return result
