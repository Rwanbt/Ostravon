extends SceneTree
## Bounded rest-review stage, exact source population, cache separation.
const LAB = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Gravity = preload("res://systems/character/groom/curves/reference_long_gravity.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_fiber_lod.gd")
const COUNT: int = 3072
var checks: int = 0
var failures: int = 0
var lab: Control
var preview: Preview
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
	if not expect(lab.ready_for_review and lab.select_morph(3),"Actual feminine Studio"):
		_finish()
		return
	var backend = lab.backend
	var ids: Array[int] = []
	for id: int in Set.ROOT_COUNT:
		ids.append(id)
	var raw: Dictionary = Gravity.generate(backend.fitted,ids,1.0,lab.pick_surface)
	var corrected: Dictionary = Clearance.correct(backend.fitted,raw,lab.pick_surface)
	var guides := Set.new()
	if not expect(corrected.size()==768 and guides.replace_batch(corrected),"All gravity guides"):
		_finish()
		return
	lab.identity.groom.curves = guides
	lab.editor.bind(guides)
	if not expect(lab._refresh("Contact review fixture"),"Publish exact authored document"):
		_finish()
		return
	var document: Dictionary = lab.identity.groom.to_dictionary()
	preview = Preview.new()
	var a: Dictionary = _request(false)
	if not expect(a.get("fibers",0)==COUNT and a.get("surface_omitted",-1)==0,"Full baseline source"):
		_finish()
		return
	var before: Dictionary = preview.source_data(a.source_token)
	var key: PackedByteArray = preview._last_key.duplicate()
	var b: Dictionary = _request(true)
	if not expect(b.get("fibers",0)==COUNT and b.get("surface_omitted",-1)==0 and b.get("surface_contact_review",false),"Corrected source fully published"):
		_finish()
		return
	var after: Dictionary = preview.source_data(b.source_token)
	expect(b.source_token!=a.source_token and preview.source_data(a.source_token).is_empty(),"Old source invalidated")
	expect(preview._last_key!=key and b.get("surface_expand_cache_hit",false),"Separate final cache, unchanged expansion reused")
	expect(before.parents==after.parents and before.width_scales==after.width_scales and before.root_positions==after.root_positions and before.root_normals==after.root_normals,"Exact follicle identity and widths")
	var anchors: bool = true
	var changed: int = 0
	var max_error: float = 0.0
	for id: int in before.curves:
		var old: PackedVector3Array = before.curves[id]
		var line: PackedVector3Array = after.curves[id]
		anchors = anchors and old.size()==line.size() and old[0]==line[0] and old[1]==line[1]
		changed += int(old!=line)
		for j: int in range(1,line.size()):
			max_error = maxf(max_error,absf(line[j].distance_to(line[j-1])-old[j].distance_to(old[j-1])))
	expect(anchors and changed>0 and max_error<0.000003,"Corrected geometry preserves every anchor and edge length")
	expect(b.get("surface_contact_changed",-1)==changed,"Accurate change count")
	expect(b.get("surface_contact_failed",-1)==0,"No unresolved contact solve")
	var cached: Dictionary = _request(true)
	expect(cached.get("surface_cache_hit",false) and cached.source_token==b.source_token and cached.get("surface_contact_ms",-1)==0.0,"Warm source reused")
	expect(_request(true,6144).is_empty() and _request(true,COUNT,0.0).is_empty(),"Bounded opt-in mode")
	var restored: Dictionary = _request(false)
	expect(restored.get("fibers",0)==COUNT and not restored.has("surface_contact_review") and preview._last_key==key and preview.source_data(restored.source_token).curves==before.curves,"Disable restores identical geometry")
	_offline_spread()
	expect(lab.identity.groom.to_dictionary()==document,"Author document unchanged")
	print("DENSE_CONTACT_STUDIO ",JSON.stringify({"changed":changed,"failed":b.get("surface_contact_failed"),"edges":b.get("surface_contact_corrected_edges"),"ms":b.get("surface_contact_ms"),"max_edge_error_m":max_error}))
	_finish()

func _offline_spread() -> void:
	# Bounded full-density authoring mode also supports a small fixture.
	# The original 3072-fibre gate remains enforced for normal review.
	var n: int = 768
	var a: Dictionary = _request(false,n,1.0,1.0)
	if not expect(a.get("fibers",0)==n and a.get("surface_lock_spread",0.0)==1.0,"Spread source ready"):
		return
	var before: Dictionary = preview.source_data(a.source_token)
	var slot: String = "user://groom-contact-test-%d.bin"%OS.get_process_id()
	if FileAccess.file_exists(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
	preview.rest_contact_cache_path = slot
	var b: Dictionary = _request(true,n,1.0,1.0)
	if not expect(b.get("fibers",0)==n and b.get("surface_contact_offline",false) and b.get("surface_contact_failed",-1)==0,"Offline source corrected with zero solve failures"):
		return
	var after: Dictionary = preview.source_data(b.source_token)
	expect(b.get("surface_contact_grid_cells",0)>0 and b.get("surface_expand_cache_hit",false),"Offline grid used, expansion reused")
	expect(before.parents==after.parents and before.width_scales==after.width_scales and before.root_positions==after.root_positions and before.root_normals==after.root_normals,"Offline follicle identity exact")
	var exact: bool = true
	var max_error: float = 0.0
	for id: int in before.curves:
		var old: PackedVector3Array = before.curves[id]
		var line: PackedVector3Array = after.curves[id]
		exact = exact and old.size()==line.size() and old[0]==line[0] and old[1]==line[1]
		for i: int in range(1,line.size()):
			max_error = maxf(max_error,absf(line[i].distance_to(line[i-1])-old[i].distance_to(old[i-1])))
	expect(exact and max_error<0.000003,"Offline preserves every exact root and edge length")
	expect(b.get("surface_contact_disk_write",false) and not b.get("surface_contact_disk_hit",true),"Offline cache writes complete corrected source")
	var cached: Dictionary = _request(true,n,1.0,1.0)
	expect(cached.get("surface_cache_hit",false) and cached.get("surface_contact_ms",-1)==0.0 and cached.source_token==b.source_token,"Offline result reused")
	var cold: Dictionary = after.curves.duplicate()
	preview = Preview.new()
	preview.rest_contact_cache_path = slot
	var disk: Dictionary = _request(true,n,1.0,1.0)
	expect(disk.get("surface_contact_disk_hit",false) and disk.get("surface_contact_ms",-1)==0.0,"Fresh preview reuses disk correction")
	var disk_source: Dictionary = preview.source_data(disk.get("source_token",0))
	expect(disk_source.get("curves",{})==cold and disk_source.get("root_positions",[])==before.root_positions and disk_source.get("root_normals",[])==before.root_normals and disk_source.get("parents",{})==before.parents and disk_source.get("width_scales",{})==before.width_scales,"Disk correction and follicle metadata exactly preserved")
	expect(disk.get("surface_contact_changed",-1)==b.get("surface_contact_changed",-2) and disk.get("surface_contact_corrected_edges",-1)==b.get("surface_contact_corrected_edges",-2) and disk.get("surface_contact_grid_cells",-1)==b.get("surface_contact_grid_cells",-2),"Disk diagnostics preserved")
	print("REST_CONTACT_DISK cold_ms=",b.get("surface_contact_ms")," warm_io_ms=",disk.get("surface_contact_disk_ms")," warm_build_ms=",disk.get("surface_build_ms")," bytes=",FileAccess.get_file_as_bytes(slot).size())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
	preview.rest_contact_cache_path = ""
	expect(_request(true,98304,1.0,1.0).is_empty() and _request(true,6144,1.0,1.0,false).is_empty(),"Offline cap and GPU-only source enforced")
	var restored: Dictionary = _request(false,n,1.0,1.0)
	expect(restored.get("fibers",0)==n and not restored.has("surface_contact_offline") and preview.source_data(restored.source_token).curves==before.curves,"Disable offline restores exact spread source")
	print("DENSE_OFFLINE_STUDIO count=",n," changed=",b.get("surface_contact_changed")," failed=",b.get("surface_contact_failed")," ms=",b.get("surface_contact_ms")," max_edge_error_m=",max_error)

func _request(contact: bool,count: int=COUNT,strength: float=1.0,spread: float=0.0,source_only: bool=true) -> Dictionary:
	var backend = lab.backend
	var prepared: Dictionary = backend._prepare_volume_curves()
	return preview.build(backend.body,backend._neutral_roots,backend.fitted,backend._frame.skin_transform(&"head").orthonormalized(),prepared,count,0.00004,1.0,lab._volume_options(),0.0,{},0.0,0.0,0.0,0.006,0.0,Lod.REFERENCE,0.0,source_only,{},false,0.0,0.0,0.0,strength,contact,spread)

func _finish() -> void:
	lab.queue_free()
	await process_frame
	print("Dense contact Studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
