extends SceneTree

const Capture = preload("res://tools/human/groom/capture_hair_impostor.gd")
const Playback = preload("res://tools/human/groom/hair_impostor_playback.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)

func _source(reverse: bool = false) -> Dictionary:
	var source: Dictionary = {"curves":{},"width_scales":{},"pin_fractions":{},"parents":{},"radius":0.00004,"visual_scale":1.0}
	for j: int in 3:
		var id: int = 2-j if reverse else j
		source.curves[id] = PackedVector3Array([Vector3(id*0.01,1.5,0),Vector3(id*0.01,1.55,0.01),Vector3(id*0.01,1.6,0.02)])
		source.width_scales[id] = 0.75
		source.parents[id] = id
	source.pin_fractions[1] = [0.4]
	return source

func _run() -> void:
	var source: Dictionary = _source()
	var before: PackedByteArray = var_to_bytes(source)
	var signature: String = Capture.source_signature(source,"appearance-A")
	expect(signature.length()==64 and signature==Capture.source_signature(_source(true),"appearance-A"),"Stable sorted SHA256")
	expect(signature!=Capture.source_signature(source,"appearance-B"),"Appearance invalidates")
	var changed: Dictionary = source.duplicate(true)
	var curve: PackedVector3Array = changed.curves[2]
	curve[1].x += 0.000001
	changed.curves[2] = curve
	expect(signature!=Capture.source_signature(changed,"appearance-A"),"Every interior coordinate included")
	changed = source.duplicate(true)
	changed.width_scales[2] = 0.750001
	expect(signature!=Capture.source_signature(changed,"appearance-A"),"Width included")
	changed = source.duplicate(true)
	changed.pin_fractions[1][0] = 0.400001
	expect(signature!=Capture.source_signature(changed,"appearance-A"),"Pin included")
	changed = source.duplicate(true)
	changed.radius = 0.000041
	expect(signature!=Capture.source_signature(changed,"appearance-A"),"Radius included")
	changed = source.duplicate(true)
	changed.visual_scale = 1.01
	expect(signature!=Capture.source_signature(changed,"appearance-A"),"Visual scale included")
	changed = source.duplicate(true)
	changed.parents[1] = 2
	expect(signature!=Capture.source_signature(changed,"appearance-A"),"Parent identity included")
	changed = source.duplicate(true)
	changed.curves.erase(0)
	expect(Capture.source_signature(changed,"appearance-A").is_empty(),"Reject invalid source")
	expect(Capture.source_signature(source,"").is_empty() and var_to_bytes(source)==before,"Require appearance and preserve source")
	_publish(signature)
	print("Hair impostor signatures: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _publish(signature: String) -> void:
	var directory: String = "user://hair-impostor-signature-test-"+str(Time.get_ticks_usec())
	var absolute: String = ProjectSettings.globalize_path(directory)
	var plan: Dictionary = Capture.view_plan(AABB(Vector3(-0.15,1.4,-0.15),Vector3(0.3,0.3,0.3)),128)
	var center: Vector3 = plan.center
	var size: Vector2i = plan.atlas_size
	var rows: Array[Dictionary] = []
	for view: Dictionary in plan.views:
		var basis: Basis = view.basis
		var rect: Rect2i = view.rect
		rows.append({"index":view.index,"direction":[basis.z.x,basis.z.y,basis.z.z],
			"right":[basis.x.x,basis.x.y,basis.x.z],"up":[basis.y.x,basis.y.y,basis.y.z],
			"rect":[rect.position.x,rect.position.y,rect.size.x,rect.size.y]})
	var report: Dictionary = {"manifest_version":Capture.MANIFEST_VERSION,"source_signature":signature,
		"tile_size":plan.tile_size,"atlas_size":[size.x,size.y],"center":[center.x,center.y,center.z],
		"diameter_m":plan.diameter_m,"radius_m":0.00004,"visual_scale":1.0,
		"source_ids":[0,1,2],"source_count":3,"views":rows}
	var img: Image = Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	img.set_pixel(64,64,Color(0.3,0.2,0.1,0.5))
	expect(Capture.publish_atlas(directory,img,report),"Publish under user://")
	expect(Playback.validate_signature(report,signature) and not Playback.validate_signature(report,"0".repeat(64)),"Strict signature matching")
	var node = Playback.build(directory,AABB(),0,signature)
	expect(is_instance_valid(node),"Strict load from published file")
	if is_instance_valid(node):
		expect(node.source_signature==signature,"Playback retains signature")
		node.free()
	expect(Playback.build(directory,AABB(),0,"0".repeat(64))==null,"Stale atlas rejected")
	var legacy: Dictionary = report.duplicate()
	for key: String in ["manifest_version","source_signature","atlas_file","atlas_sha256"]:
		legacy.erase(key)
	expect(not Playback.validate_signature(legacy,signature) and not Playback.validate_manifest(legacy,img).is_empty(),"Legacy diagnostic only")
	var invalid: Dictionary = report.duplicate()
	invalid.manifest_version = 999
	expect(Playback.validate_manifest(invalid,img).is_empty(),"Unknown version rejected")
	invalid = report.duplicate()
	invalid.atlas_file = "../outside.png"
	expect(not Playback.validate_signature(invalid,signature),"Unsafe atlas path rejected")
	var old_file: String = report.atlas_file
	img.set_pixel(65,64,Color.WHITE)
	expect(Capture.publish_atlas(directory,img,report),"Atomic replacement")
	expect(report.atlas_file!=old_file and not FileAccess.file_exists(directory.path_join(old_file)),"Old generation removed after publish")
	var bad: Dictionary = report.duplicate()
	bad.source_signature = ""
	expect(not Capture.publish_atlas(directory,img,bad),"Invalid publication rejected")
	node = Playback.build(directory,AABB(),0,signature)
	expect(is_instance_valid(node),"Rejected publication retains last generation")
	if is_instance_valid(node):
		node.free()
	var path: String = directory.path_join(report.atlas_file)
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string("corrupt")
	file.close()
	expect(Playback.build(directory,AABB(),0,signature)==null,"Corrupt pixels rejected by digest")
	for name: String in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
