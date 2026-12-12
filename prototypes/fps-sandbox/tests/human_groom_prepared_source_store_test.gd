extends SceneTree
const Store = preload("res://systems/character/groom/rendering/scalp_prepared_source_store.gd")
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const Profile = preload("res://systems/character/human_character_profile.gd")
const GroomDocument = preload("res://systems/character/groom/data/groom_document.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
var checks: int = 0
var failures: int = 0
var path: String = "user://test-avatar-source-%d-%d.bin"%[Time.get_ticks_usec(),randi()]

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _run() -> void:
	var profile := Profile.new()
	var guides := GuideSet.new()
	var batch: Dictionary = {}
	for id: int in GuideSet.ROOT_COUNT:
		batch[id] = PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.002,0.02,0),Vector3(0.005,0.03,0)])
	expect(guides.replace_batch(batch),"Canonical curve fixture")
	profile.advanced_groom = GroomDocument.new()
	profile.advanced_groom.curves = guides
	var avatar := Avatar.new()
	root.add_child(avatar)
	if not expect(avatar.initialize_profile(profile,4,true,false,path),"Cold avatar initializes"):
		_finish(avatar)
		return
	var cold: Dictionary = avatar.status()
	if not expect(cold.hair_mode=="gpu_ribbon_rigid" and cold.hair_stats.get("surface_disk_cache_saved",false) and FileAccess.file_exists(path),"Cold source saved"):
		print(cold)
		_finish(avatar)
		return
	var source: Dictionary = avatar.groom_backend._scalp_preview.source_data(cold.source_token).duplicate(true)
	var material: ShaderMaterial = avatar.groom_backend._ribbon_materials[0]
	var curve_image: PackedByteArray = material.get_shader_parameter("curve_data").get_image().get_data() if DisplayServer.get_name()!="headless" else PackedByteArray()
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var key: PackedByteArray = raw.slice(8,40)
	var loaded: Dictionary = Store.decode(key,raw)
	expect(not loaded.is_empty() and loaded.source==source,"Binary roundtrip exact source")
	var wrong: PackedByteArray = key.duplicate()
	wrong[0] = wrong[0]^1
	expect(Store.decode(wrong,raw).is_empty(),"Reject mismatched content key")
	expect(Store.decode(key,raw.slice(0,raw.size()-1)).is_empty(),"Reject truncated file")
	var corrupt: PackedByteArray = raw.duplicate()
	corrupt[Store.HEADER+2] = corrupt[Store.HEADER+2]^1
	expect(Store.decode(key,corrupt).is_empty(),"Reject corrupted payload")
	# A valid checksum is not enough: impossible record size rejected.
	var invalid: PackedByteArray = raw.duplicate()
	invalid.encode_u32(Store.HEADER+4,65)
	var digest: PackedByteArray = Store._sha(invalid.slice(0,invalid.size()-32))
	for i: int in 32:
		invalid[invalid.size()-32+i] = digest[i]
	expect(Store.decode(key,invalid).is_empty(),"Reject structurally invalid record with valid checksum")
	avatar.clear()
	if not expect(avatar.initialize_profile(profile,4,true,false,path),"Warm avatar initializes"):
		_finish(avatar)
		return
	var warm: Dictionary = avatar.status()
	expect(warm.hair_stats.get("surface_disk_cache_hit",false) and warm.hair_stats.surface_sample_ms==0.0 and warm.hair_stats.surface_expand_ms==0.0,"Warm source skips sampling and expansion")
	expect(avatar.groom_backend._scalp_preview.source_data(warm.source_token)==source,"Warm source matches cold geometry")
	if not curve_image.is_empty():
		expect(avatar.groom_backend._ribbon_materials[0].get_shader_parameter("curve_data").get_image().get_data()==curve_image,"Identical GPU curve texture bytes")
	var node: Node3D = avatar.groom_backend._ribbon_node
	expect(avatar.select_clip(&"Walk") and avatar.advance(0.1) and avatar.groom_backend._ribbon_node==node and avatar.status().source_token==warm.source_token,"Resident animation after warm load")
	print("PREPARED_SOURCE ",JSON.stringify({"bytes":raw.size(),"cold_prepare_ms":cold.prepare_ms,"warm_prepare_ms":warm.prepare_ms,"cold_surface_ms":cold.hair_stats.surface_build_ms,"warm_surface_ms":warm.hair_stats.surface_build_ms,"cache_read_ms":warm.hair_stats.surface_disk_cache_ms}))
	avatar.clear()
	profile.set_render_settings({"color":Color("#a47455")})
	expect(avatar.initialize_profile(profile,4,true,false,path) and avatar.status().hair_stats.get("surface_disk_cache_hit",false),"Material-only changes reuse geometry")
	avatar.clear()
	profile.dna.set_morph("height",0.15)
	expect(avatar.initialize_profile(profile,4,true,false,path) and not avatar.status().hair_stats.get("surface_disk_cache_hit",false) and avatar.status().hair_stats.get("surface_disk_cache_saved",false),"Morph change regenerates source")
	avatar.clear()
	expect(avatar.initialize_profile(profile,4,true,false,path) and avatar.status().hair_stats.get("surface_disk_cache_hit",false),"Morphed source reuses exact key")
	avatar.clear()
	var broken := FileAccess.open(path,FileAccess.WRITE)
	broken.store_buffer(PackedByteArray([1,2,3]))
	broken.close()
	expect(avatar.initialize_profile(profile,4,true,false,path) and not avatar.status().hair_stats.get("surface_disk_cache_hit",false) and avatar.status().hair_stats.get("surface_disk_cache_saved",false),"Corrupted cache regenerates without losing profile")
	avatar.clear()
	expect(avatar.initialize_profile(profile,2,true,false,path) and avatar.status().source_count==1536 and not avatar.status().hair_stats.get("surface_disk_cache_hit",false),"Density invalidates slot")
	avatar.clear()
	expect(profile.advanced_groom.curves.replace(0,PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.004,0.02,0),Vector3(0.009,0.035,0)])),"Change authored curve")
	expect(avatar.initialize_profile(profile,2,true,false,path) and not avatar.status().hair_stats.get("surface_disk_cache_hit",false) and avatar.status().hair_stats.get("surface_disk_cache_saved",false),"Curve edit invalidates slot")
	_finish(avatar)

func _finish(avatar: Avatar) -> void:
	avatar.free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Prepared avatar source: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
