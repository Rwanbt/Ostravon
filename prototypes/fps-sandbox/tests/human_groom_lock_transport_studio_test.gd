extends SceneTree
## Actual Studio pipeline: opt-in cache isolation, anchoring and legacy reset.
const LAB = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_fiber_lod.gd")
const COUNT: int = 3072
var checks: int = 0
var failures: int = 0
var lab: Control

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _run() -> void:
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	lab.groom_start_menu.select(1)
	lab.groom_guide_density.select(1)
	lab.profile_menu.select(0)
	lab.length_slider.value = 0.25
	if not expect(lab.generate_groom(),"Real anatomical fixture"):
		quit(1)
		return
	var saved: Dictionary = lab.identity.groom.to_dictionary()
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.set_pressed_no_signal(false)
	lab.fiber_count_menu.select(0)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var preview = lab.backend._scalp_preview
	var before: Dictionary = preview._expanded_strands.duplicate(true)
	if not expect(before.get("curves",{}).size()==COUNT,"All baseline fibers"):
		quit(1)
		return
	var key: PackedByteArray = preview._last_key.duplicate()
	var expand_key: PackedByteArray = preview._expand_key.duplicate()
	var mesh: PackedByteArray = var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))
	lab.reference_lock_transport = 0.9
	lab._toggle_fibers(true)
	var active: Dictionary = preview._expanded_strands.duplicate(true)
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	expect(stats.get("surface_lock_transport",-1.0)==0.9 and stats.get("surface_omitted",-1)==0,"Opt-in reaches actual stage")
	expect(active.get("curves",{}).size()==COUNT and active.get("parents",{})==before.parents and active.get("width_scales",{})==before.width_scales,"Same roots, widths and population")
	expect(active.get("hairline_shortened",-1)==0,"Full authored length for free locks")
	expect(preview._last_key!=key and preview._expand_key!=expand_key and not stats.get("surface_expand_cache_hit",true),"Distinct geometry caches")
	expect(stats.get("surface_evaluate_cache_hit",false),"Unchanged fitted roots reused")
	var changed: int = 0
	var anchored: bool = true
	for id: int in active.curves:
		var a: PackedVector3Array = before.curves[id]
		var b: PackedVector3Array = active.curves[id]
		anchored = anchored and a[0]==b[0] and b.size()==a.size()
		changed += int(a!=b)
	expect(anchored and changed>COUNT/2,"Actual root positions retained, dense geometry changed")
	lab._toggle_fibers(true)
	expect(lab.backend.fiber_stats.get("surface_cache_hit",false) and preview._expanded_strands.curves==active.curves,"Warm result reused")
	for invalid: float in [-0.1,1.1,NAN,INF]:
		expect(not _request(invalid),"Reject invalid lock strength")
	expect(not _request(0.9,1.0) and not _request(0.9,0.0,1.0) and not _request(0.9,0.0,0.0,false),"Reject flow, drape and nonanatomical mode")
	# Spread changes only the residual follicle offset, not rotation,
	# population, first edge, or authored length.
	var active_key: PackedByteArray = preview._last_key.duplicate()
	var active_expand_key: PackedByteArray = preview._expand_key.duplicate()
	lab.reference_lock_spread = 0.6
	lab._toggle_fibers(true)
	var spread: Dictionary = preview._expanded_strands.duplicate(true)
	expect(lab.backend.fiber_stats.get("surface_lock_spread",-1.0)==0.6,"Independent spread reaches Studio")
	expect(preview._last_key!=active_key and preview._expand_key!=active_expand_key,"Spread cache identity separated")
	expect(spread.parents==active.parents and spread.width_scales==active.width_scales and spread.curves.size()==COUNT,"Spread preserves population")
	var exact: bool = true
	var different: int = 0
	var max_error: float = 0.0
	for id: int in active.curves:
		var a: PackedVector3Array = active.curves[id]
		var b: PackedVector3Array = spread.curves[id]
		exact = exact and a.size()==b.size() and a[0]==b[0] and a[1]==b[1]
		different += int(a!=b)
		for j: int in range(1,a.size()):
			max_error = maxf(max_error,absf(a[j].distance_to(a[j-1])-b[j].distance_to(b[j-1])))
	expect(exact and different>COUNT/2 and max_error<0.000003,"Spread changes offsets, preserves root and segment lengths")
	lab._toggle_fibers(true)
	expect(lab.backend.fiber_stats.get("surface_cache_hit",false),"Spread warm cache")
	lab.reference_lock_spread = 0.0
	lab._toggle_fibers(true)
	expect(preview._last_key==active_key and preview._expand_key==active_expand_key and preview._expanded_strands.curves==active.curves,"Disable spread restores exact lock mode")
	_part_binding(preview)
	_pins(preview)
	lab.reference_lock_transport = 0.0
	lab._toggle_fibers(true)
	expect(preview._last_key==key and preview._expand_key==expand_key and preview._expanded_strands.curves==before.curves,"Exact original cache keys and geometry restored")
	expect(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))==mesh and not lab.backend.fiber_stats.has("surface_lock_transport"),"Exact baseline mesh and stats restored")
	expect(lab.identity.groom.to_dictionary()==saved,"Authored document unchanged")
	lab.queue_free()
	await process_frame
	print("Lock transport studio: %d passed, %d failed; changed=%d"%[checks-failures,failures,changed])
	quit(0 if failures==0 else 1)

func _part_binding(preview) -> void:
	lab.reference_lock_transport = 1.0
	lab.reference_lock_spread = 0.6
	lab._toggle_fibers(true)
	var baseline: Dictionary = preview._expanded_strands.duplicate(true)
	var samples: Dictionary = preview._evaluated_samples.duplicate(true)
	var key: PackedByteArray = preview._last_key.duplicate()
	var evaluate_key: PackedByteArray = preview._evaluate_key.duplicate()
	var expand_key: PackedByteArray = preview._expand_key.duplicate()
	var original: PackedInt32Array = preview.sampler.parents.duplicate()
	lab.reference_part_binding = true
	lab._toggle_fibers(true)
	var active: Dictionary = preview._expanded_strands
	var stats: Dictionary = lab.backend.fiber_stats
	var changed: int = 0
	var exact: bool = true
	if expect(active.curves.size()==COUNT and stats.get("surface_part_binding",false) and stats.get("surface_omitted",-1)==0,"Part binding reaches actual Studio"):
		for id: int in active.curves:
			var a: PackedVector3Array = baseline.curves[id]
			var b: PackedVector3Array = active.curves[id]
			var different_parent: bool = baseline.parents[id]!=active.parents[id]
			changed += int(different_parent)
			exact = exact and a[0]==b[0] and (different_parent or a==b)
		expect(exact and changed>0 and changed==stats.get("surface_part_changed",-1),"Only reassigned daughter curves change; roots exact")
	expect(preview.sampler.parents==original and preview._evaluated_samples.positions==samples.positions and preview._evaluated_samples.normals==samples.normals,"Sampler and fitted root geometry unchanged")
	expect(preview._last_key!=key and preview._evaluate_key!=evaluate_key and preview._expand_key!=expand_key and stats.get("surface_sample_cache_hit",false),"Part binding isolates evaluation and expansion, reuses sampling")
	lab._toggle_fibers(true)
	expect(lab.backend.fiber_stats.get("surface_cache_hit",false),"Part binding warm cache")
	_density_and_front_transition(preview)
	lab.reference_part_binding = false
	lab._toggle_fibers(true)
	expect(preview._last_key==key and preview._evaluate_key==evaluate_key and preview._expand_key==expand_key and preview._expanded_strands.curves==baseline.curves and not lab.backend.fiber_stats.has("surface_part_binding"),"Disable binding restores exact prior source")
	lab.reference_lock_spread = 0.0
	lab.reference_lock_transport = 0.9
	lab._toggle_fibers(true)
	print("PART_BINDING_STUDIO changed=",changed)

func _density_and_front_transition(preview) -> void:
	var baseline: Dictionary = preview._expanded_strands.duplicate(true)
	var roots: PackedVector3Array = preview._evaluated_samples.positions.duplicate()
	var key: PackedByteArray = preview._last_key.duplicate()
	var old_taper: int = lab.hairline_taper_menu.selected
	lab.reference_part_density = 1.0
	lab._toggle_fibers(true)
	var resampled: Dictionary = preview._expanded_strands.duplicate(true)
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	var moved: int = 0
	if expect(resampled.curves.size()==COUNT and stats.get("surface_part_moved",0)>0 and stats.get("surface_omitted",-1)==0,"Local density reaches actual Studio"):
		for id: int in COUNT:
			moved += int(roots[id]!=preview._evaluated_samples.positions[id])
		expect(moved==stats.get("surface_part_moved",-1) and preview._last_key!=key and not stats.get("surface_sample_cache_hit",true),"Only declared roots moved and sampling cache isolated")
	lab._toggle_fibers(true)
	expect(lab.backend.fiber_stats.get("surface_cache_hit",false),"Density warm cache")
	lab.hairline_taper_menu.select(lab.hairline_taper_menu.get_item_index(100))
	lab._toggle_fibers(true)
	var tapered: Dictionary = preview._expanded_strands
	var thicker: int = 0
	var bounded: bool = true
	for id: int in resampled.width_scales:
		var old_width: float = resampled.width_scales[id]
		var new_width: float = tapered.width_scales.get(id,-1.0)
		bounded = bounded and new_width>=old_width-0.000001 and new_width<=1.000001
		thicker += int(new_width>old_width+0.000001)
	expect(tapered.curves==resampled.curves and tapered.parents==resampled.parents and tapered.get("hairline_shortened",-1)==0,"Front transition changes no centerlines or lengths")
	expect(bounded and thicker>0,"Transition restores only bounded nominal calibre")
	lab.hairline_taper_menu.select(old_taper)
	lab.reference_part_density = 0.0
	lab._toggle_fibers(true)
	expect(preview._last_key==key and preview._expanded_strands.curves==baseline.curves and preview._expanded_strands.width_scales==baseline.width_scales and preview._evaluated_samples.positions==roots,"Disable density and taper restores exact geometry and widths")
	print("V17_DENSITY_TRANSITION moved=",moved," restored_calibre=",thicker)

func _request(strength: float, flow: float = 0.0, drape: float = 0.0, anatomical: bool = true) -> bool:
	return lab.backend.set_fiber_preview(true,4,1.0,lab._volume_options(),anatomical,flow,0.0,0.0,0.0,0.006,0.0,Lod.REFERENCE,0.0,0.0,0.0,drape,strength)

func _pins(preview) -> void:
	var samples: Dictionary = preview._evaluated_samples
	var head: Transform3D = lab.backend._frame.skin_transform(&"head").orthonormalized()
	var normals: PackedVector3Array = lab.backend.fitted.normals.duplicate()
	for i: int in normals.size():
		normals[i] = (head.basis*normals[i]).normalized()
	var prepared: Dictionary = lab.backend._prepare_volume_curves()
	var pins: Dictionary = {samples.parents[0]:[0.5]}
	var a: Dictionary = Strands.expand(samples,head*lab.backend.fitted.positions,normals,prepared.curves,pins)
	var b: Dictionary = Strands.expand(samples,head*lab.backend.fitted.positions,normals,prepared.curves,pins,{"lock_transport":0.9})
	if not expect(not a.is_empty() and not b.is_empty() and a.attached>0 and a.pin_fractions==b.pin_fractions,"Pin population stable"):
		return
	var exact: bool = true
	for id: int in a.pin_fractions:
		exact = exact and a.curves[id]==b.curves[id] and a.width_scales[id]==b.width_scales[id]
	expect(exact,"Pinned fibers byte identical")
