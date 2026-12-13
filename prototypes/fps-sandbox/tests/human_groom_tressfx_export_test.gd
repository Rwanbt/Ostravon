extends SceneTree

const Export = preload("res://tools/human/groom/tressfx_groom_export.gd")
var failures: int = 0
var checks: int = 0
var directory: String

func _initialize() -> void:
	directory = "user://tfx-export-test-"+str(OS.get_process_id())+"-"+str(Time.get_ticks_usec())
	if DirAccess.make_dir_absolute(directory)!=OK:
		quit(2)
		return
	_roundtrip()
	_rejections()
	for name: String in DirAccess.get_files_at(directory):
		expect(DirAccess.remove_absolute(directory.path_join(name))==OK,"Remove own fixture")
	expect(DirAccess.remove_absolute(directory)==OK,"Remove own test directory")
	print("TFX export checks=",checks," failures=",failures)
	print("%d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _roundtrip() -> void:
	var line := PackedVector3Array([Vector3(0,1.5,0),Vector3(0,1.52,0),Vector3(0,1.7,0)])
	var corner := PackedVector3Array([Vector3.ZERO,Vector3(0.1,0,0),Vector3(0.1,0.1,0)])
	var curves: Dictionary = {19:corner,2:line}
	var uvs: Dictionary = {19:Vector2(0.75,0.5),2:Vector2(0.25,0.125)}
	for count: int in [4,8,16,32,64]:
		var path: String = directory.path_join("hair-"+str(count)+".tfx")
		var result: Dictionary = Export.write(path,curves,count,{},uvs)
		if not expect(result.ok,"Export valid fixture: "+str(result.error)):
			continue
		expect(result.ids==[2,19],"Numeric sorted IDs")
		expect(result.metrics.loader_padded_strands==64 and result.metrics.padding_strands==62,"Actual loader padding")
		var file := FileAccess.open(path,FileAccess.READ)
		if not expect(file!=null,"Open exported data"):
			continue
		expect(file.get_float()==4.0 and file.get_32()==2 and file.get_32()==count,"Version, guide count and fixed point count")
		expect(file.get_32()==160 and file.get_32()==160+2*count*16,"8-byte aligned section offsets")
		expect(file.get_length()==160+2*count*16+16 and result.metrics.file_bytes==file.get_length(),"Exact payload size")
		for index: int in 35:
			expect(file.get_32()==0,"Reserved field zero")
		_check_strand(file,line,count,true)
		_check_strand(file,corner,count,false)
		expect(Vector2(file.get_float(),file.get_float())==uvs[2],"UV follows sorted ID")
		expect(Vector2(file.get_float(),file.get_float())==uvs[19],"Second UV")
		file.close()
		var again: String = directory.path_join("again.tfx")
		var reordered: Dictionary = {2:line,19:corner}
		expect(Export.write(again,reordered,count,{},uvs).ok,"Second export")
		expect(FileAccess.get_file_as_bytes(path)==FileAccess.get_file_as_bytes(again),"Byte deterministic")
		expect(result.metrics.max_length_error_m>0.0 and result.metrics.max_arc_correspondence_error_m>0.0,"Curved downsampling loss reported")
		if count==4:
			expect(absf(result.metrics.max_arc_correspondence_error_m-0.1*sqrt(2.0)/6.0)<0.000001,"Known midpoint approximation error")
			expect(absf(result.metrics.max_length_error_m-(0.2-(2.0+sqrt(0.5))*0.2/3.0))<0.000001,"Known chord length loss")
	expect(curves[2]==line and curves[19]==corner,"Source curves not modified")

func _check_strand(file: FileAccess, source: PackedVector3Array, count: int, straight: bool) -> void:
	for index: int in count:
		var point := Vector3(file.get_float(),file.get_float(),file.get_float())
		var inverse_mass: float = file.get_float()
		expect(inverse_mass==(0.0 if index<2 else 1.0),"Two root anchors only")
		if index==0 or index==count-1:
			expect(point==source[0 if index==0 else -1],"Exact endpoint")
		if straight:
			expect(point.distance_to(source[0].lerp(source[-1],float(index)/float(count-1)))<0.000001,"Uniform arc-length spacing independent of source spacing")

func _rejections() -> void:
	var path: String = directory.path_join("protected.tfx")
	var good := PackedVector3Array([Vector3.ZERO,Vector3.UP*0.1])
	var curves: Dictionary = {0:good}
	var result: Dictionary = Export.write(path,curves,16)
	if not expect(result.ok,"Valid baseline"):
		return
	var before: PackedByteArray = FileAccess.get_file_as_bytes(path)
	expect(not result.metrics.root_uvs_supplied,"Absent UVs flagged")
	expect(before.decode_u32(16)==160+16*16 and before.decode_float(before.size()-8)==0.0 and before.decode_float(before.size()-4)==0.0,"Explicit zero UV placeholders for upstream")
	expect(not Export.write(path,curves,12).ok,"Reject unsupported point count")
	expect(not Export.write(path,{},16).ok,"Reject empty groom")
	expect(not Export.write(path,curves,16,{0:[0.5]}).ok,"Reject accessory pins")
	expect(not Export.write(path,curves,16,{0:[]}).ok,"Conservative explicit pin metadata rejection")
	expect(not Export.write(path,curves,16,{}, {0:Vector2(NAN,0)}).ok,"Reject nonfinite UV")
	expect(not Export.write(path,curves,16,{}, {1:Vector2.ZERO}).ok,"Reject mismatched UV IDs")
	expect(not Export.write(path,{"0":good},16).ok,"Reject unsupported ID")
	expect(not Export.write(path,{0:PackedVector3Array([Vector3.ZERO,Vector3(NAN,0,0)])},16).ok,"Reject nonfinite geometry")
	expect(not Export.write(path,{0:good,1:PackedVector3Array([Vector3.ZERO,Vector3.ZERO])},16).ok,"Reject degenerate geometry even after writing previous strand")
	expect(FileAccess.get_file_as_bytes(path)==before,"Failed exports preserve destination")
	expect(DirAccess.get_files_at(directory).size()==7,"No temporary file leaked")
	expect(not Export.write(directory.path_join("missing/path.tfx"),curves).ok,"Missing directory reported")
	var full_group: Dictionary = {}
	for id: int in 64:
		full_group[id] = good
	var aligned: Dictionary = Export.write(path,full_group,4)
	expect(aligned.ok and aligned.metrics.padding_strands==64,"Aligned file still gets a full loader padding group")
