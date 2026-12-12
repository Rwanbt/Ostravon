extends RefCounted
## Experimental fixed-geometry shadow proxy. Parent under the same body-local
## transform as the visible ribbon node. No width inflation or density rebake.
const Tube = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const MAX_STRANDS: int = 8192
const MAX_SAMPLES: int = 16

static func build(curves: Dictionary, widths: Dictionary, radius: float, max_strands: int = 4096, max_samples: int = 12, pins: Dictionary = {}) -> Dictionary:
	if curves.is_empty() or curves.size()>Limits.MAX_ROOTS or widths.size()>curves.size() or pins.size()>curves.size():
		return {}
	if max_strands<1 or max_strands>MAX_STRANDS or max_samples<4 or max_samples>MAX_SAMPLES or not is_finite(radius) or radius<0.00001 or radius>0.00015:
		return {}
	var ids: Array[int] = []
	for id: Variant in curves:
		if not id is int or id<0 or id>=Limits.MAX_ROOTS or not curves[id] is PackedVector3Array:
			return {}
		ids.append(id)
	for id: Variant in widths:
		if not curves.has(id) or not (widths[id] is float or widths[id] is int) or not is_finite(float(widths[id])) or widths[id]<0.25 or widths[id]>1.0:
			return {}
	for id: Variant in pins:
		if not curves.has(id) or not pins[id] is Array:
			return {}
	ids.sort()
	var count: int = mini(max_strands,ids.size())
	var selected: Dictionary[int,PackedVector3Array] = {}
	var selected_widths: Dictionary = {}
	var selected_pins: Dictionary = {}
	var selected_ids: Array[int] = []
	for index: int in count:
		var id: int = ids[floori((float(index)+0.5)*ids.size()/count)]
		selected[id] = curves[id]
		selected_ids.append(id)
		if widths.has(id):
			selected_widths[id] = widths[id]
		if pins.has(id):
			selected_pins[id] = pins[id]
	var built: Dictionary = Tube.build(selected,1,radius,1.0,{"independent_roots":true,
		"spread_m":0.0,"variation":0.0,"width_scales":selected_widths,"pin_fractions":selected_pins,
		"max_samples":max_samples,"max_vertices":count*max_samples*Tube.SIDES})
	if built.is_empty() or built.fibers!=count or built.skipped_roots!=0 or built.mesh==null:
		return {}
	var node := MeshInstance3D.new()
	node.name = "ExperimentalHairShadowProxy"
	node.mesh = built.mesh
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	return {"node":node,"ids":selected_ids,"metrics":{"experimental":true,"source_strands":curves.size(),
		"proxy_strands":count,"fraction":float(count)/curves.size(),"radius_m":radius,
		"visual_scale":1.0,"max_samples":max_samples,"vertices":built.vertices,"triangles":built.triangles,
		"resampled_roots":built.resampled_roots,"max_vertices":count*max_samples*Tube.SIDES}}
