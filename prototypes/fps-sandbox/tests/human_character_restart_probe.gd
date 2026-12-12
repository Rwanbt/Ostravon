extends SceneTree
## Two independent processes, including from an exported client PCK.
const Profile = preload("res://systems/character/human_character_profile.gd")
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
const Store = preload("res://systems/character/groom/rendering/scalp_prepared_source_store.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size()!=2 or args[0] not in ["write","read"] or not args[1].is_absolute_path() or not DirAccess.dir_exists_absolute(args[1]):
		printerr("Usage: -- write|read <absolute scratch directory>")
		quit(2)
		return
	var directory: String = args[1]
	var profile_path: String = directory.path_join("profile.json")
	var cache_path: String = directory.path_join("prepared.bin")
	var receipt_path: String = directory.path_join("receipt.json")
	var profile: RefCounted
	if args[0]=="write":
		if FileAccess.file_exists(profile_path) or FileAccess.file_exists(cache_path) or FileAccess.file_exists(receipt_path):
			printerr("Refusing to overwrite an existing fixture")
			quit(2)
			return
		profile = Profile.new()
		profile.dna.set_morph("height",0.15)
		profile.dna.set_morph("head_width",0.2)
		profile.dna.skin = Color("#b6947e")
		var guides := GuideSet.new()
		var batch: Dictionary = {}
		for id: int in GuideSet.ROOT_COUNT:
			batch[id] = PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.002,0.02,0),Vector3(0.005,0.03,0)])
		expect(guides.replace_batch(batch) and profile.import_groom(guides.to_dictionary()),"Create custom authored groom")
		expect(profile.set_render_settings({"color":Color("#4b3023"),"melanin":0.65}),"Custom pigment")
		expect(profile.save(profile_path),"Persist profile")
	else:
		profile = Profile.load_profile(profile_path)
	if not expect(profile!=null and profile.advanced_groom!=null,"Valid persistent profile"):
		quit(1)
		return
	var avatar := Avatar.new()
	root.add_child(avatar)
	if not expect(avatar.initialize_profile(profile,4,true,false,cache_path),"Prepare actual avatar from exported resources"):
		avatar.free()
		quit(1)
		return
	var status: Dictionary = avatar.status()
	var source: Dictionary = avatar.groom_backend._scalp_preview.source_data(status.source_token)
	expect(status.hair_mode=="gpu_ribbon_rigid" and status.source_count==3072 and source.curves.size()==3072,"Full bounded source")
	expect(is_equal_approx(avatar.identity.morphs.head_width,0.2) and is_equal_approx(avatar.groom_backend.advanced_hair_material.get_shader_parameter("melanin"),0.65),"Morph and pigment retained")
	var receipt: Dictionary = {"profile_sha":FileAccess.get_sha256(profile_path),"cache_sha":FileAccess.get_sha256(cache_path),"curves_sha":Store._sha(var_to_bytes(source.curves)).hex_encode(),"source_count":status.source_count}
	if args[0]=="write":
		expect(status.hair_stats.get("surface_disk_cache_saved",false) and not receipt.cache_sha.is_empty(),"Cold cache published")
		var file := FileAccess.open(receipt_path,FileAccess.WRITE)
		if expect(file!=null,"Create comparison receipt"):
			file.store_string(JSON.stringify(receipt))
			file.close()
	else:
		expect(status.hair_stats.get("surface_disk_cache_hit",false),"Cache reused in fresh process")
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(receipt_path))
		var same: bool = old is Dictionary
		if same:
			for field: String in ["profile_sha","cache_sha","curves_sha"]:
				if receipt[field]!=old.get(field):
					printerr("Receipt mismatch ",field,": ",receipt[field]," vs ",old.get(field))
					same = false
			same = same and int(old.get("source_count",-1))==receipt.source_count
		expect(same,"Identical profile, cache and exact curve hash")
	var node: Node3D = avatar.groom_backend._ribbon_node
	expect(avatar.select_clip(&"Walk") and avatar.advance(0.2) and avatar.groom_backend._ribbon_node==node and avatar.status().source_token==status.source_token,"Animation without regeneration")
	print("RESTART ",args[0]," ",JSON.stringify({"prepare_ms":status.prepare_ms,"surface_ms":status.hair_stats.surface_build_ms,"cache_hit":status.hair_stats.get("surface_disk_cache_hit",false),"cache_bytes":FileAccess.get_file_as_bytes(cache_path).size()}))
	avatar.free()
	print("Character restart probe: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
