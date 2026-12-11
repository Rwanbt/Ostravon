extends SceneTree
const Recovery = preload("res://systems/character/groom/rendering/scalp_frontal_length.gd")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
func _run() -> void:
	var curves: Dictionary = {}
	var guides: Dictionary = {}
	var parents: Dictionary = {}
	var widths: Dictionary = {}
	var margins := PackedFloat32Array([0.001,0.004,0.005,0.020,0.004,0.004,0.004,0.004,0.004])
	var weights := PackedFloat32Array([1,1,1,1,1,1,1,0,1])
	for id: int in margins.size():
		var root := Vector3(id*0.001,0,0)
		curves[id] = PackedVector3Array([root,root+Vector3.UP*0.01,root+Vector3.UP*0.03,root+Vector3.UP*0.06])
		parents[id] = 4 if id==5 else id
		guides[id] = PackedVector3Array([root,root+Vector3.UP*0.02,root+Vector3.UP*0.05,root+Vector3.UP*0.10])
		widths[id] = 0.6
	var source: Dictionary = {"curves":curves,"parents":parents,"width_scales":widths,"pin_fractions":{4:[0.5]}}
	var samples: Dictionary = {"margins":margins,"hairline_weights":weights}
	var labels: Dictionary = {6:768}
	var saved: PackedByteArray = var_to_bytes(source)
	var result: Dictionary = Recovery.apply(source,samples,guides,labels,1.0)
	expect(not result.is_empty(),"Valid length recovery")
	if not result.is_empty():
		expect(result.frontal_length_changed==3 and result.frontal_length_protected==3,"Only eligible transition strands")
		expect(result.width_scales==widths and result.parents==parents and result.pin_fractions==source.pin_fractions,"Metadata and physical caliber unchanged")
		for id: int in margins.size():
			var line: PackedVector3Array = result.curves[id]
			var original: PackedVector3Array = curves[id]
			expect(line[0]==original[0] and line.size()==original.size(),"Root and sample count exact")
			expect((line[1]-line[0]).normalized().is_equal_approx((original[1]-original[0]).normalized()),"Initial direction unchanged")
			for i: int in line.size():
				expect(line[i].distance_to(original[i])<=0.005001,"Displacement bounded")
			if id in [0,3,4,5,6,7]:
				expect(line==original,"Edge, dense, protected and unrelated preserved")
			else:
				expect(Recovery._length(line)>Recovery._length(original) and Recovery._length(line)<=0.100001,"Recovers existing shortening only")
		expect(result.frontal_length_max_relative_recovery<=0.100001,"Recovery fraction bounded")
		expect(Recovery.apply(source,samples,guides,labels,1.0).curves==result.curves,"Deterministic")
	expect(var_to_bytes(source)==saved,"No source mutation")
	expect(Recovery.apply(source,samples,guides,labels,0.0).curves==curves,"Disabled exact no-op")
	expect(Recovery.apply(source,samples,guides,labels,NAN).is_empty(),"Reject invalid strength")
	# Synthetic pure-colour band map and ambiguous boundary.
	var img: Image = Image.create_empty(7,1,false,Image.FORMAT_RGBA8)
	var colors: Array[Color] = [Color.RED,Color.GREEN,Color.BLUE,Color.YELLOW,Color.CYAN,Color.MAGENTA,Color(0.4,0.4,0.4)]
	for i: int in colors.size():
		img.set_pixel(i,0,colors[i])
	var mask: Dictionary = {"size":img.get_size(),"scalp":PackedInt32Array([0,4,8,12,16,20,24])}
	mask.bands = Coverage.band_masks(img,mask)
	var diagnostic: Image = Image.create_empty(7,1,false,Image.FORMAT_RGBA8)
	diagnostic.fill(Color.GREEN)
	var bands: Dictionary = Coverage.measure_bands(diagnostic,diagnostic,mask)
	for name: String in Coverage.BAND_NAMES:
		expect(bands[name].scalp_pixels==1 and bands[name].fiber_pixels==1,"Disjoint exhaustive diagnostic band")
	print("Human groom frontal length: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
