extends SceneTree
## Real studio centerlines and stage cache qualification, no GPU renderer.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_fiber_lod.gd")
const COUNT: int = 3072
var lab: Control
var checks: int = 0
var failures: int = 0
var prepared: Dictionary
var head: Transform3D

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
	if not expect(lab.generate_groom(),"Anatomical guide fixture"):
		quit(1)
		return
	var saved: Dictionary = lab.identity.groom.to_dictionary()
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.set_pressed_no_signal(false)
	lab.fiber_count_menu.select(0)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var preview: Preview = lab.backend._scalp_preview
	var baseline: Dictionary = preview._expanded_strands.duplicate(true)
	var base_stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	if not expect(baseline.get("curves",{}).size()==COUNT and base_stats.get("surface_omitted",-1)==0,"Real 3072 independent curves"):
		quit(1)
		return
	var legacy_key: PackedByteArray = preview._last_key.duplicate()
	var legacy_expand_key: PackedByteArray = preview._expand_key.duplicate()
	var mesh_bytes: PackedByteArray = var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))
	lab.reference_drape_transport = 1.0
	lab._toggle_fibers(true)
	var after: Dictionary = preview._expanded_strands.duplicate(true)
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	expect(stats.get("surface_drape_transport",-1.0)==1.0 and stats.get("surface_omitted",-1)==0,"Studio parameter reaches expansion")
	expect(not stats.get("surface_cache_hit",true) and stats.get("surface_evaluate_cache_hit",false) and not stats.get("surface_expand_cache_hit",true),"Transport invalidates expansion only")
	expect(preview._last_key!=legacy_key and preview._expand_key!=legacy_expand_key,"Tagged overall and expansion keys")
	_compare(baseline,after)
	expect(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))!=mesh_bytes,"Visible mesh geometry changes")
	lab._toggle_fibers(true)
	expect(lab.backend.fiber_stats.get("surface_cache_hit",false) and preview._expanded_strands.curves==after.curves,"Warm full reuse")
	_invalid_requests()
	expect(lab.backend._drape_transport==1.0 and preview._expanded_strands.curves==after.curves,"Invalid requests preserve active state")
	lab.reference_drape_transport = 0.0
	lab._toggle_fibers(true)
	expect(preview._last_key==legacy_key and preview._expand_key==legacy_expand_key and preview._expanded_strands.curves==baseline.curves,"Reset restores exact legacy cache keys and curves")
	expect(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))==mesh_bytes and not lab.backend.fiber_stats.has("surface_drape_transport"),"Reset restores exact mesh bytes and metadata")
	expect(lab.identity.groom.to_dictionary()==saved,"Authored document unchanged")
	prepared = lab.backend._prepare_volume_curves()
	head = lab.backend._frame.skin_transform(&"head").orthonormalized()
	_source_cache()
	_pins(preview)
	lab.queue_free()
	await process_frame
	print("Drape transport studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _compare(before: Dictionary, after: Dictionary) -> void:
	if not expect(after.get("curves",{}).size()==COUNT and before.parents==after.parents and before.width_scales==after.width_scales and before.pin_fractions==after.pin_fractions,"Sample IDs, parent assignment, width and pins unchanged"):
		return
	var changed: int = 0
	var identical_normals: int = 0
	var unchanged_identity: bool = true
	var anchors: bool = true
	var error: float = 0.0
	var samples: Dictionary = lab.backend._scalp_preview._evaluated_samples
	var head_basis: Basis = lab.backend._frame.skin_transform(&"head").orthonormalized().basis
	for id: int in before.curves:
		var a: PackedVector3Array = before.curves[id]
		var b: PackedVector3Array = after.curves[id]
		anchors = anchors and a.size()==b.size() and a[0]==b[0] and a[1]==b[1]
		changed += int(a!=b)
		var parent_normal: Vector3 = (head_basis*lab.backend.fitted.normals[before.parents[id]]).normalized()
		if samples.normals[id]==parent_normal:
			identical_normals += 1
			unchanged_identity = unchanged_identity and a==b
		for i: int in range(1,a.size()):
			error = maxf(error,absf(a[i].distance_to(a[i-1])-b[i].distance_to(b[i-1])))
	expect(anchors and error<0.000002,"Exact root and first edge, segment lengths preserved")
	expect(unchanged_identity and identical_normals>0,"Equal normals preserve exact identity")
	expect(changed>=1000 and changed>=int((COUNT-identical_normals)*0.95),"Distal curves with differing normals actually change")
	print("DRAPE_TRANSPORT curves=",COUNT," changed=",changed," identical_normals=",identical_normals," max_segment_error_um=",error*1e6)

func _invalid_requests() -> void:
	for invalid: float in [-0.01,1.01,NAN,INF]:
		expect(not _backend_request(invalid),"Reject invalid strength")
	expect(not _backend_request(1.0,1.0),"Reject simultaneous flow")
	expect(not _backend_request(1.0,0.0,false),"Reject nonanatomical transport")
	for mode: int in [Lod.GPU_RIBBON_COILS,Lod.GPU_RIBBON_COMPACT_COILS]:
		expect(not _backend_request(1.0,0.0,true,mode),"Reject coil mode")

func _backend_request(strength: float, flow: float = 0.0, anatomical: bool = true, mode: int = Lod.REFERENCE) -> bool:
	return lab.backend.set_fiber_preview(true,4,1.0,lab._volume_options(),anatomical,flow,0.0,0.0,0.0,0.006,0.0,mode,0.0,0.0,0.0,strength)

func _source(preview: Preview, strength: float, flow: float = 0.0, coils: Dictionary = {}) -> Dictionary:
	return preview.build(lab.backend.body,lab.backend._neutral_roots,lab.backend.fitted,head,prepared,COUNT,0.00004,1.0,lab._volume_options(),flow,{},0.0,0.0,0.0,0.006,0.0,Lod.REFERENCE,0.0,true,coils,false,0.0,0.0,strength)

func _source_cache() -> void:
	var preview := Preview.new()
	preview.prepared_cache_path = "user://drape-transport-source-%d.bin"%Time.get_ticks_usec()
	var baseline: Dictionary = _source(preview,0.0)
	if not expect(baseline.get("surface_disk_cache_saved",false) and FileAccess.file_exists(preview.prepared_cache_path),"Legacy disk cache remains eligible"):
		return
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(preview.prepared_cache_path)
	var active: Dictionary = _source(preview,1.0)
	expect(active.get("surface_drape_transport",0.0)==1.0 and not active.has("surface_disk_cache_hit") and not active.has("surface_disk_cache_saved") and FileAccess.get_file_as_bytes(preview.prepared_cache_path)==bytes,"Nonzero bypasses disk read and write")
	for invalid: float in [-0.01,1.01,NAN,INF]:
		expect(_source(preview,invalid).is_empty(),"Preview rejects invalid strength")
	expect(_source(preview,1.0,1.0).is_empty() and _source(preview,1.0,0.0,{0:true}).is_empty(),"Preview rejects flow and coils")
	expect(_source(preview,1.0).get("surface_cache_hit",false),"Preview failure preserves warm result")
	expect(_source(Preview.new(),1.0).get("surface_drape_transport",0.0)==1.0,"Fresh source uses transport")
	expect(_source(preview,0.0).get("surface_disk_cache_hit",false),"Reset can read untouched legacy slot")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(preview.prepared_cache_path))

func _pins(preview: Preview) -> void:
	var samples: Dictionary = preview._evaluated_samples
	var normals: PackedVector3Array = lab.backend.fitted.normals.duplicate()
	for i: int in normals.size():
		normals[i] = (head.basis*normals[i]).normalized()
	var parent: int = samples.parents[0]
	var pins: Dictionary = {parent:[0.5]}
	var a: Dictionary = Strands.expand(samples,head*lab.backend.fitted.positions,normals,prepared.curves,pins)
	var b: Dictionary = Strands.expand(samples,head*lab.backend.fitted.positions,normals,prepared.curves,pins,{"drape_transport":1.0})
	if not expect(not a.is_empty() and not b.is_empty() and a.attached>0 and a.pin_fractions==b.pin_fractions,"Attached sample coverage unchanged"):
		return
	var exact: bool = true
	for id: int in a.pin_fractions:
		exact = exact and a.curves[id]==b.curves[id] and a.width_scales[id]==b.width_scales[id]
	expect(exact,"Pinned strands remain byte identical")
	expect(Strands.expand(samples,head*lab.backend.fitted.positions,normals,prepared.curves,pins,{"drape_transport":NAN}).is_empty(),"Strands rejects invalid option")
