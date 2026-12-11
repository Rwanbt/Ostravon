extends SceneTree
## CPU-only reproducible benchmark. Geometry digest uses ArrayMesh readback,
## not intermediate buffers; run on the same renderer/engine for comparisons.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")

func _initialize() -> void:
	_run.call_deferred()

func _digest(mesh: ArrayMesh) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	for surface: int in mesh.get_surface_count():
		context.update(var_to_bytes(mesh.surface_get_arrays(surface)))
	return context.finish().hex_encode()

func _run() -> void:
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.groom_start_menu.select(1)
	lab.groom_guide_density.select(1)
	lab.groom_hairline_flow.value = 50
	if not lab.generate_groom():
		quit(1)
		return
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_count_menu.select(4)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	if not lab.backend.fiber_node.visible:
		quit(1)
		return
	var curves: Dictionary[int,PackedVector3Array] = {}
	curves.assign(lab.backend._scalp_preview._optical_curves)
	var widths: Dictionary = lab.backend._scalp_preview._optical_widths.duplicate()
	if curves.size()!=24576:
		printerr("Unexpected strand count ",curves.size())
		quit(1)
		return
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	var records: Array[Dictionary] = []
	for count: int in [3072,24576]:
		var selected: Dictionary[int,PackedVector3Array] = {}
		var selected_widths: Dictionary = {}
		var ids: Array = curves.keys()
		ids.sort()
		for i: int in count:
			selected[ids[i]] = curves[ids[i]]
			if widths.has(ids[i]):
				selected_widths[ids[i]] = widths[ids[i]]
		for variation: float in [0.0,0.5]:
			var options: Dictionary = {"independent_roots":true,"spread_m":0.0,"variation":variation,"width_scales":selected_widths}
			var digest: String = ""
			for iteration: int in 2:
				var profile: Dictionary = {}
				var result: Dictionary = Volume.build(selected,1,0.00004,1.0,options,profile)
				if result.is_empty() or result.fibers!=count:
					quit(1)
					return
				var hash: String = _digest(result.mesh)
				if not digest.is_empty() and hash!=digest:
					printerr("Non deterministic output")
					quit(1)
					return
				digest = hash
				result.erase("mesh")
				records.append({"count":count,"variation":variation,"iteration":iteration,"sha256":hash,"geometry":result,"profile":profile})
				print("VOLUME PERF ",JSON.stringify(records[-1]))
	# Nonzero spread, mixed lengths and pins exercise the historical bundle path.
	var bundled: Dictionary[int,PackedVector3Array] = {}
	for id: int in 12:
		var points := PackedVector3Array()
		for k: int in (12+id%5):
			points.append(Vector3(id*0.004+sin(k*0.15)*0.004,k*0.008,cos(k*0.2)*0.002))
		bundled[id] = points
	var profile: Dictionary = {}
	var result: Dictionary = Volume.build(bundled,4,0.00004,2.0,{"pin_fractions":{1:[0.37,0.8],7:[0.5]},"variation":0.7,"max_samples":12},profile)
	if result.is_empty():
		quit(1)
		return
	var hash: String = _digest(result.mesh)
	result.erase("mesh")
	records.append({"count":48,"variation":0.7,"iteration":0,"sha256":hash,"geometry":result,"profile":profile})
	print("VOLUME PERF ",JSON.stringify(records[-1]))
	var output: String = OS.get_environment("OSTRAVON_HUMAN_PERF_FILE")
	if output.is_absolute_path():
		var file := FileAccess.open(output,FileAccess.WRITE)
		if file==null:
			quit(1)
			return
		file.store_string(JSON.stringify(records,"\t"))
		file.close()
	quit(0)
