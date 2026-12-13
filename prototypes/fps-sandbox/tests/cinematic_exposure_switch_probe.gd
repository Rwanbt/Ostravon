extends "res://tests/cinematic_exposure_probe.gd"
## The first native meter activation is unbounded on this engine build.
## Compare cold activation to an in-place switch with preserved history.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or RegEx.create_from_string("^res://[.]godot/cinematic-exposure-switch-[a-zA-Z0-9_-]+$").search(args[0]) == null or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		quit(1)
		return
	output = args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output) != OK:
		quit(1)
		return
	root.size = Vector2i(320,160)
	Engine.max_fps = 60
	_build_scene()
	await _settle("fixed",2.0,0.5)
	if not meter.apply(camera,true,Exposure.Mode.COMFORT):
		quit(1)
		return
	await _settle("cold",2.0,2.0)
	var owned := camera.attributes
	if not meter.select(Exposure.Mode.WIDE):
		quit(1)
		return
	await _settle("wide",2.0,2.0)
	if not meter.select(Exposure.Mode.COMFORT):
		quit(1)
		return
	await _settle("comfort",2.0,2.0)
	var same_resource := camera.attributes == owned
	meter.restore()
	await _settle("restored",2.0,0.5)
	var checks := {"resource_preserved":same_resource,
		"wide_switch_bounded":_minimum("wide") >= samples.wide[-1].gray - 2.0/255.0,
		"comfort_switch_bounded":_minimum("comfort") >= samples.wide[-1].gray - 2.0/255.0,
		"fixed_restored":absf(samples.fixed[-1].gray-samples.restored[-1].gray)<=2.0/255.0}
	var report := FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report == null:
		quit(1)
		return
	report.store_string(JSON.stringify({"device":RenderingServer.get_video_adapter_name(),"checks":checks,"samples":samples},"\t"))
	report.close()
	print("EXPOSURE SWITCH GPU ",checks)
	quit(0 if not checks.values().has(false) else 1)

func _minimum(label: String) -> float:
	var value := 1.0
	for sample in samples[label]: value = minf(value,float(sample.gray))
	return value
