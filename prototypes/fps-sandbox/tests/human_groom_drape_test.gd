extends SceneTree
const Drape = preload("res://systems/character/groom/rendering/scalp_drape_relaxation.gd")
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
	var curves: Dictionary[int,PackedVector3Array] = {}
	var originals: Dictionary[int,PackedVector3Array] = {}
	var parents: Dictionary = {}
	var widths: Dictionary = {}
	var labels: Dictionary = {}
	for i: int in 18:
		var root := Vector3((i%3-1)*0.00015,0.0,0.10)
		var parent: int = i
		if i>=16:
			root = Vector3(-0.012 if i==16 else 0.012,0.035,0.10)
		var line := PackedVector3Array([root,root+Vector3(0,0.004,0),root+Vector3(0.001,0.010,0),root+Vector3(0.001,0.020,0)])
		var before := PackedVector3Array([root,root+Vector3(0,0.004,0),root+Vector3(-0.001,0.010,0),root+Vector3(-0.001,0.020,0)])
		curves[i] = line
		originals[i] = before if i<12 else line
		parents[i] = 0 if i in [0,1] else parent
		widths[i] = 0.5 if i==2 else 1.0
		labels[parent] = 768 if i==3 else 0
	var fixture: Dictionary = {"curves":curves,"parents":parents,"width_scales":widths,"pin_fractions":{0:[0.5]}}
	var base: Dictionary = fixture.duplicate()
	base.curves = originals
	var saved: PackedByteArray = var_to_bytes(fixture)
	var saved_base: PackedByteArray = var_to_bytes(base)
	var result: Dictionary = Drape.apply(fixture,base,labels,Transform3D.IDENTITY)
	expect(not result.is_empty(),"Valid synthetic projection")
	if not result.is_empty():
		expect(result.drape_changed>0 and result.drape_energy_after<result.drape_energy_before,"Overlapping projected shafts redistributed")
		expect(absf(result.drape_mass_after-result.drape_mass_before)<0.000001,"Projected length retained")
		expect(result.curves.size()==curves.size() and result.parents==parents and result.width_scales==widths and result.pin_fractions==fixture.pin_fractions,"Exhaustive identity and metadata")
		expect(result.drape_protected==4,"Pinned parent, thin and protected-label curves excluded")
		for i: int in [0,1,2,3]:
			expect(result.curves[i]==curves[i],"Protected curve unchanged")
		for id: int in result.curves:
			var line: PackedVector3Array = result.curves[id]
			expect(line==curves[id] or line==originals[id],"Only previously accepted trajectories")
			expect(line[0]==curves[id][0] and line[1]==curves[id][1],"Exact root and initial segment")
			for i: int in range(1,line.size()):
				expect(absf(line[i].distance_to(line[i-1])-curves[id][i].distance_to(curves[id][i-1]))<=Drape.MAX_EDGE_ERROR_M,"Per-segment length retained")
		expect(result.drape_max_displacement_m<=Drape.MAX_DISPLACEMENT_M,"Bounded displacement")
		var repeat: Dictionary = Drape.apply(fixture,base,labels,Transform3D.IDENTITY)
		expect(repeat.curves==result.curves and repeat.drape_energy_after==result.drape_energy_after,"Deterministic selection")
		print("Drape synthetic: ",result.drape_changed,"/",result.drape_candidates," energy ",result.drape_energy_before," -> ",result.drape_energy_after)
	expect(saved==var_to_bytes(fixture) and saved_base==var_to_bytes(base),"Source stages immutable")
	var noop: Dictionary = Drape.apply(fixture,fixture,labels,Transform3D.IDENTITY)
	expect(not noop.is_empty() and noop.curves==curves and noop.drape_changed==0,"Exact no-clump no-op")
	var invalid: Dictionary = base.duplicate(true)
	invalid.curves[4][0] += Vector3.RIGHT
	expect(Drape.apply(fixture,invalid,labels,Transform3D.IDENTITY).is_empty(),"Reject changed root")
	# Regional diagnostic: all 16 tiles have 100 blue scalp pixels each.
	var image: Image = Image.create_empty(40,40,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	var mask: Dictionary = Coverage.mask_pixels(image)
	var fiber: Image = image.duplicate()
	fiber.fill_rect(Rect2i(0,0,20,20),Color.GREEN)
	var regional: Dictionary = Coverage.regions(fiber,fiber,mask)
	expect(regional.get("cells",[]).size()==16,"Sixteen diagnostic regions")
	if regional.get("cells",[]).size()==16:
		var pixels: int = 0
		var covered: int = 0
		for tile: Dictionary in regional.cells:
			pixels += tile.pixels
			covered += tile.get("fiber_pixels",0)
		expect(pixels==1600 and covered==400,"Regional totals exact")
		expect(regional.cells[0].fiber_fraction==1.0 and regional.cells[-1].fiber_fraction==0.0,"Regional sparse area detected")
	print("Human groom drape: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
