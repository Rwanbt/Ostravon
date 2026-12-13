extends SceneTree

const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _fixture(reverse: bool = false) -> Dictionary:
	var source: Dictionary = {"curves":{},"parents":{},"width_scales":{},"pin_fractions":{}}
	# Consecutive IDs occupy contiguous cells: low-ID selection fails spatial coverage.
	for j: int in 256:
		var id: int = 255-j if reverse else j
		var cell: int = id/16
		var root_position := Vector3((cell%4)*0.024+0.002+(id%16)*0.0002,1.6,(cell/4)*0.024+0.002)
		var line := PackedVector3Array()
		for i: int in 64:
			var t: float = float(i)/63.0
			line.append(root_position+Vector3(0.005*t*t,0.12*t,0.0))
		source.curves[id] = line
		source.parents[id] = cell
		source.width_scales[id] = 0.25+float(id%4)*0.25
	source.pin_fractions[255] = [0.37,0.8]
	# A singleton protected parent with a tight coil must survive even FAR.
	var coil := PackedVector3Array()
	for i: int in 64:
		var angle: float = float(i)*TAU/6.0
		coil.append(Vector3(0.1+0.0015*cos(angle),1.6+i*0.0004,0.1+0.0015*sin(angle)))
	source.curves[254] = coil
	source.parents[254] = 99
	return source

func _run() -> void:
	_check_selector()
	var source: Dictionary = _fixture()
	var before: PackedByteArray = var_to_bytes(source)
	var near: Dictionary = Lod.select(source,Lod.NEAR)
	var mid: Dictionary = Lod.select(source,Lod.MID)
	var far: Dictionary = Lod.select(source,Lod.FAR)
	if expect(not near.is_empty() and not mid.is_empty() and not far.is_empty(),"All levels valid"):
		_check_levels(source,near,mid,far)
		expect(far.ids==Lod.select(_fixture(true),Lod.FAR).ids,"Independent of dictionary insertion order")
		expect(var_to_bytes(source)==before,"Source unmodified")
		# Returned mutable pin array must not alias original pins.
		far.pin_fractions[255][0] = 0.5
		expect(source.pin_fractions[255][0]==0.37,"Detached pin metadata")
	_check_protection_floor()
	_check_invalid(source)
	print("GPU ribbon LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _check_selector() -> void:
	expect(Lod.choose_level(300)==Lod.NEAR and Lod.choose_level(150)==Lod.MID and Lod.choose_level(50)==Lod.FAR,"Initial projected size")
	expect(Lod.choose_level(210,Lod.NEAR)==Lod.NEAR and Lod.choose_level(230,Lod.MID)==Lod.MID,"Near hysteresis")
	expect(Lod.choose_level(180,Lod.NEAR)==Lod.MID and Lod.choose_level(260,Lod.MID)==Lod.NEAR,"Near transitions")
	expect(Lod.choose_level(90,Lod.MID)==Lod.MID and Lod.choose_level(110,Lod.FAR)==Lod.FAR,"Far hysteresis")
	expect(Lod.choose_level(80,Lod.MID)==Lod.FAR and Lod.choose_level(120,Lod.FAR)==Lod.MID,"Far transitions")
	expect(Lod.choose_level(20,Lod.NEAR)==Lod.FAR and Lod.choose_level(500,Lod.FAR)==Lod.NEAR,"Large size jumps")
	expect(Lod.choose_level(NAN,Lod.FAR)==Lod.NEAR and Lod.choose_level(-1.0)==Lod.NEAR,"Invalid size conservative")

func _check_levels(source: Dictionary, near: Dictionary, mid: Dictionary, far: Dictionary) -> void:
	expect(near.fibers==256 and mid.fibers==128 and far.fibers==64,"Exact 100/50/25 percent budgets")
	expect(near.curves==source.curves and near.width_scales==source.width_scales and near.points==near.source_points,"Near exact source")
	var nested: bool = true
	for id: int in far.ids:
		nested = nested and mid.curves.has(id) and near.curves.has(id)
	expect(nested,"Nested density IDs")
	for level: Dictionary in [mid,far]:
		var parents: Dictionary = {}
		var cells: Dictionary = {}
		var exact: bool = true
		for id: int in level.ids:
			parents[level.parents[id]] = true
			cells[id/16] = cells.get(id/16,0)+1
			exact = exact and level.width_scales[id]==source.width_scales[id] and level.parents[id]==source.parents[id]
			exact = exact and _subsequence(source.curves[id],level.curves[id])
		expect(parents.size()==17 and level.curves.has(255),"Parent coverage and pin protection")
		expect(exact,"Exact original knots, IDs, widths, parent and endpoints")
		expect(level.curves[255]==source.curves[255] and level.pin_fractions[255]==source.pin_fractions[255],"Pinned geometry exact")
		expect(level.curves[254]==source.curves[254] and level.unsafe_fibers>=1,"Unsafe tight curl kept full")
		expect(level.points<level.selected_source_points and level.coarsened_fibers>0,"Actual knot reduction")
		var balanced: bool = cells.size()==16
		for cell: int in cells:
			balanced = balanced and cells[cell]>=2 and cells[cell]<=level.budget/16+3
		expect(balanced,"Spatial balance over all 16 cells")
		var tolerance: float = 0.00035 if level.level==Lod.MID else 0.0007
		var length_error: float = 0.01 if level.level==Lod.MID else 0.02
		expect(level.max_error_m<=tolerance and level.max_relative_length_error<=length_error,"Geometry error bounds")
		# GPU packing is deliberately unsupported for attached sources; verify
		# nonattached subset packs with unchanged original IDs and widths.
		var unpinned: Dictionary = level.curves.duplicate()
		var widths: Dictionary = level.width_scales.duplicate()
		unpinned.erase(255)
		widths.erase(255)
		var packed: Dictionary = Ribbon.pack(unpinned,widths,0.00004)
		expect(not packed.is_empty() and packed.source_count==level.fibers-1,"Existing ribbon packing accepts LOD data")
		print("LOD ",level.level," fibers=",level.fibers," points=",level.points," source_selected_points=",level.selected_source_points," max_error_m=",level.max_error_m," length_error=",level.max_relative_length_error," unsafe=",level.unsafe_fibers)

func _subsequence(original: PackedVector3Array, reduced: PackedVector3Array) -> bool:
	if reduced[0]!=original[0] or reduced[-1]!=original[-1] or reduced[1]!=original[1] or reduced[-2]!=original[-2]:
		return false
	var index: int = 0
	for point: Vector3 in reduced:
		while index<original.size() and original[index]!=point:
			index += 1
		if index==original.size():
			return false
		index += 1
	return true

func _check_protection_floor() -> void:
	var source: Dictionary = _fixture()
	for id: int in 256:
		source.parents[id] = id
	var far: Dictionary = Lod.select(source,Lod.FAR)
	expect(not far.is_empty() and far.fibers==256 and far.mandatory==256 and far.budget==64,"Protection overrides target budget")

func _check_invalid(source: Dictionary) -> void:
	expect(Lod.select(source,3).is_empty(),"Reject invalid level")
	var invalid: Dictionary = source.duplicate(true)
	invalid.width_scales[0] = 2.0
	expect(Lod.select(invalid,Lod.MID).is_empty(),"Reject width inflation")
	invalid = source.duplicate(true)
	invalid.curves[0] = PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
	expect(Lod.select(invalid,Lod.FAR).is_empty(),"Reject degenerate source even if unselected")
	invalid = source.duplicate(true)
	invalid.pin_fractions[0] = [NAN]
	expect(Lod.select(invalid,Lod.FAR).is_empty(),"Reject invalid pins")
