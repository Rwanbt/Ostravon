extends SceneTree
## Small actual fitted-body fixture; no full-density generation or renderer.
const Store = preload("res://systems/character/groom/rendering/scalp_rest_contact_store.gd")
const Codec = preload("res://systems/character/groom/rendering/scalp_rest_contact_codec.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const MODEL = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0
var folder: String

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _run() -> void:
	folder = "user://rest-contact-store-test-%d"%OS.get_process_id()
	if not expect(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))==OK,"Isolated slot directory"):
		_finish()
		return
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if expect(appearance.bind_model(model) and appearance.apply_anatomy(dna),"Actual neutral foundation"):
		var body: MeshInstance3D = appearance.body_mesh()
		var surface := Surface.new()
		var canonical := Roots.new()
		if expect(surface.fit(body) and canonical.load_canonical(body.mesh),"Actual fitted rest surface and roots"):
			_exercise(body,appearance,dna,surface,canonical)
	model.free()
	_finish()

func _exercise(body: MeshInstance3D,appearance: Appearance,dna: DNA,surface: Surface,canonical: Roots) -> void:
	var head := Transform3D.IDENTITY
	var request: PackedByteArray = var_to_bytes(["fixture",4,0.6,true])
	var key: String = Store.key_for(surface,head,request)
	if not expect(key.length()==64,"Valid dependency key"):
		return
	var fingerprint: String = surface.rest_contact_fingerprint()
	expect(fingerprint.length()==64 and surface.prepare_contacts() and surface.rest_contact_fingerprint()==fingerprint,"Contact preparation does not change geometry identity")
	var second := Surface.new()
	expect(second.fit(body) and Store.key_for(second,head,request)==key,"Independent identical fit has exact key")
	var shifted := Transform3D(Basis.IDENTITY,Vector3(0.001,0,0))
	var rotated := Transform3D(Basis(Vector3.UP,0.01),Vector3.ZERO)
	expect(Store.key_for(surface,shifted,request)!=key and Store.key_for(surface,rotated,request)!=key,"Head translation and rotation invalidate")
	expect(Store.key_for(surface,head,var_to_bytes(["fixture",8,0.6,true]))!=key,"Density request bytes invalidate")
	expect(Store.key_for(surface,head,var_to_bytes(["fixture",4,0.7,true]))!=key,"Spread request bytes invalidate")
	expect(Store.key_for(surface,head,var_to_bytes(["fixture",4,0.6,false]))!=key,"Part request bytes invalidate")
	expect(Store.key_for(surface,head,PackedByteArray()).is_empty() and Store.key_for(null,head,request).is_empty() and Store.key_for(Surface.new(),head,request).is_empty(),"Reject missing request or invalid fitted surface")
	var fitted: Dictionary = canonical.evaluate(body)
	if not expect(not fitted.is_empty(),"Actual fitted follicle fixture"):
		return
	var baseline: Dictionary[int,PackedVector3Array] = {}
	var corrected: Dictionary[int,PackedVector3Array] = {}
	for id: int in 4:
		var root_position: Vector3 = fitted.positions[id]
		var normal: Vector3 = fitted.normals[id].normalized()
		var tangent: Vector3 = fitted.frames[id].x.normalized()
		var anchor: Vector3 = root_position+normal*0.015
		baseline[id] = PackedVector3Array([root_position,anchor,anchor+normal*0.01,anchor+normal*0.02])
		corrected[id] = PackedVector3Array([root_position,anchor,anchor+tangent*0.01,anchor+tangent*0.01+normal*0.01]) if id==1 else baseline[id]
	_file_cases(key,baseline,corrected)
	# Exercise the real preview wrapper with tiny, valid free segments outside
	# the fitted body's bounds. No claim that these are a qualified hairstyle.
	var top: float = -INF
	for vertex: Vector3 in surface.surface_vertices():
		top = maxf(top,vertex.y)
	var free: Dictionary[int,PackedVector3Array] = {}
	for id: int in 4:
		var p := Vector3(float(id)*0.01,top+0.04,0)
		free[id] = PackedVector3Array([p,p+Vector3.UP*0.01,p+Vector3.UP*0.02,p+Vector3.UP*0.03])
	_preview_cases(body,head,request,free)
	if expect(dna.set_morph("gender",-0.7) and dna.set_morph("head_width",-0.6) and appearance.apply_anatomy(dna) and second.fit(body),"Actual feminine morph refit"):
		var morph_key: String = Store.key_for(second,head,request)
		expect(morph_key.length()==64 and morph_key!=key and second.rest_contact_fingerprint()!=fingerprint,"Actual morphed triangle geometry invalidates")
		expect(Store.load_slot(folder+"/slot.bin",morph_key,baseline).is_empty(),"Morph key cannot load neutral slot")

func _file_cases(key: String,baseline: Dictionary,corrected: Dictionary) -> void:
	var path: String = folder+"/slot.bin"
	expect(Store.load_slot(path,key,baseline).is_empty(),"Missing slot is a miss")
	if not expect(Store.save_slot(path,key,baseline,corrected,2,17),"Save valid sparse slot"):
		return
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var restored: Dictionary = Store.load_slot(path,key,baseline)
	expect(not restored.is_empty() and restored.get("changed")==1 and restored.get("corrected_edges")==2 and restored.get("grid_cells")==17,"Restore exact metadata")
	expect(_same(restored.get("curves",{}),corrected),"Restore exact packed curves")
	expect(Store.load_slot(path,"wrong",baseline).is_empty(),"Wrong key")
	var wrong: Dictionary = baseline.duplicate()
	var line: PackedVector3Array = wrong[0].duplicate()
	for i: int in line.size():
		line[i].x += 0.0001
	wrong[0] = line
	expect(Store.load_slot(path,key,wrong).is_empty(),"Wrong baseline under same key")
	expect(not Store.save_slot(path,key,baseline,corrected,-1,17) and not Store.save_slot(path,key,baseline,corrected,9999,17) and not Store.save_slot(path,key,baseline,corrected,2,65537),"Invalid metadata refuses save")
	expect(not Store.save_slot(path,key,baseline,{},2,17),"Invalid corrected population refuses save")
	expect(FileAccess.get_file_as_bytes(path)==bytes,"Invalid writes preserve previous valid bytes")
	expect(not Store.save_slot(folder+"/missing/slot.bin",key,baseline,corrected,2,17),"Missing parent fails closed")
	expect(not Store.save_slot(folder,key,baseline,corrected,2,17) and not Store.save_slot("res://forbidden-rest-contact.bin",key,baseline,corrected,2,17),"Reject directory and resource paths")
	expect(Store.save_slot(path,key,baseline,baseline,0,3),"Replace slot atomically with zero patches")
	restored = Store.load_slot(path,key,baseline)
	expect(restored.get("changed")==0 and restored.get("grid_cells")==3 and _same(restored.get("curves",{}),baseline),"Replacement has only new payload")
	expect(_no_temps(),"No leftover temp files after successful and rejected saves")
	var corrupt: PackedByteArray = bytes.duplicate()
	corrupt[8] ^= 1
	expect(_write(path,corrupt) and Store.load_slot(path,key,baseline).is_empty(),"Outer checksum rejects metadata corruption")
	expect(_write(path,bytes.slice(0,bytes.size()-1)) and Store.load_slot(path,key,baseline).is_empty(),"Truncated slot rejected")
	corrupt = bytes.duplicate()
	corrupt.encode_u32(12,65537)
	expect(_write(path,_resign(corrupt)) and Store.load_slot(path,key,baseline).is_empty(),"Re-signed invalid grid count rejected")
	corrupt = bytes.duplicate()
	corrupt.encode_u32(8,9999)
	expect(_write(path,_resign(corrupt)) and Store.load_slot(path,key,baseline).is_empty(),"Re-signed invalid edge count rejected")
	corrupt = bytes.duplicate()
	corrupt.encode_u32(16,0)
	expect(_write(path,_resign(corrupt)) and Store.load_slot(path,key,baseline).is_empty(),"Re-signed invalid payload size rejected")
	corrupt = bytes.duplicate()
	corrupt[Store.HEADER+10] ^= 1
	expect(_write(path,_resign(corrupt)) and Store.load_slot(path,key,baseline).is_empty(),"Inner checksum/key still validated after outer checksum")
	expect(Store.save_slot(path,key,baseline,corrected,2,17) and FileAccess.get_file_as_bytes(path)==bytes,"Valid save repairs corrupt slot deterministically")

func _preview_cases(body: MeshInstance3D,head: Transform3D,request: PackedByteArray,curves: Dictionary) -> void:
	var path: String = folder+"/preview.bin"
	var preview := Preview.new()
	preview.rest_contact_cache_path = path
	var strands: Dictionary = {"curves":curves,"omitted":0,"parents":{0:1,1:2,2:3,3:4},"width_scales":{0:0.5}}
	var cold: Dictionary = preview._rest_contact_review(body,head,strands,true,request)
	if not expect(cold.get("surface_contact_failed",-1)==0 and cold.get("surface_contact_disk_write",false) and not cold.get("surface_contact_disk_hit",true),"Actual rest solve writes only complete result"):
		return
	var before: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var warm_preview := Preview.new()
	warm_preview.rest_contact_cache_path = path
	var warm: Dictionary = warm_preview._rest_contact_review(body,head,strands,true,request)
	expect(warm.get("surface_contact_disk_hit",false) and warm.get("surface_contact_ms",-1)==0.0 and warm.get("surface_contact_failed",-1)==0,"Fresh wrapper loads exact cache")
	expect(_same(warm.get("curves",{}),cold.curves) and warm.get("parents")==strands.parents and warm.get("width_scales")==strands.width_scales,"Warm curves and existing metadata preserved")
	expect(warm.get("surface_contact_grid_cells",-1)==cold.surface_contact_grid_cells and warm.get("surface_contact_corrected_edges",-1)==cold.surface_contact_corrected_edges and warm.get("surface_contact_changed",-1)==cold.surface_contact_changed,"Warm diagnostics match cold")
	var bad: Dictionary = strands.duplicate()
	var invalid: Dictionary = curves.duplicate()
	var short_line: PackedVector3Array = invalid[0]
	invalid[0] = short_line.slice(0,3)
	bad.curves = invalid
	var failed: Dictionary = preview._rest_contact_review(body,head,bad,true,request)
	expect(failed.get("surface_contact_failed",0)>0 and not failed.get("surface_contact_disk_write",true) and not failed.get("surface_contact_disk_hit",true),"Actual failed solve cannot publish disk cache")
	expect(FileAccess.get_file_as_bytes(path)==before,"Failed solve preserves last good slot")
	preview.rest_contact_cache_path = folder+"/failed.bin"
	failed = preview._rest_contact_review(body,head,bad,true,request)
	expect(failed.get("surface_contact_failed",0)>0 and not FileAccess.file_exists(preview.rest_contact_cache_path),"Failed solve creates no new slot")
	preview.rest_contact_cache_path = folder+"/omitted.bin"
	var omitted: Dictionary = strands.duplicate()
	omitted.omitted = 1
	var result: Dictionary = preview._rest_contact_review(body,head,omitted,true,request)
	expect(not result.is_empty() and not result.has("surface_contact_disk_hit") and not FileAccess.file_exists(preview.rest_contact_cache_path),"Omitted population bypasses cache")
	preview.rest_contact_cache_path = folder+"/disabled.bin"
	result = preview._rest_contact_review(body,head,strands,false,request)
	expect(not result.is_empty() and not result.has("surface_contact_disk_hit") and not FileAccess.file_exists(preview.rest_contact_cache_path),"Non-offline path bypasses cache")
	expect(_no_temps(),"No leftover temporary files")

func _same(a: Dictionary,b: Dictionary) -> bool:
	if a.size()!=b.size() or a.keys()!=b.keys():
		return false
	for id: int in a:
		if a[id].to_byte_array()!=b[id].to_byte_array():
			return false
	return true

func _resign(data: PackedByteArray) -> PackedByteArray:
	var end: int = data.size()-Store.CHECKSUM
	var digest: PackedByteArray = Codec._sha(data.slice(0,end))
	for i: int in Store.CHECKSUM:
		data[end+i] = digest[i]
	return data

func _write(path: String,data: PackedByteArray) -> bool:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		return false
	file.store_buffer(data)
	file.flush()
	var ok: bool = file.get_error()==OK
	file.close()
	return ok

func _no_temps() -> bool:
	for name: String in DirAccess.get_files_at(folder):
		if ".tmp-" in name:
			return false
	return true

func _finish() -> void:
	for name: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder+"/"+name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	print("Human groom rest contact store: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
