extends "res://tests/cinematic_exposure_probe.gd"
## Compare the same native meter with two bounded correction ranges.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or RegEx.create_from_string("^res://[.]godot/cinematic-exposure-comfort-[a-zA-Z0-9_-]+$").search(args[0]) == null or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		quit(1)
		return
	output = args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output) != OK:
		quit(1)
		return
	root.size = Vector2i(320, 160)
	Engine.max_fps = 60
	_build_scene()
	await _settle("fixed", 0.18, 0.5)
	for profile in [Exposure.Mode.WIDE, Exposure.Mode.COMFORT]:
		var name := "wide" if profile == Exposure.Mode.WIDE else "comfort"
		if not meter.apply(camera, true, profile):
			quit(1)
			return
		await _settle(name + "_bright", 2.0, 3.0)
		await _settle(name + "_dark", 0.05, 4.0)
		await _flash(name)
		await _settle(name + "_recovery", 0.05, 4.0)
		meter.restore()
		await _settle(name + "_fixed_return", 0.18, 0.5)
	var wide_span: float = samples.wide_dark[-1].gray - samples.wide_bright[-1].gray
	var comfort_span: float = samples.comfort_dark[-1].gray - samples.comfort_bright[-1].gray
	var wide_flash := _flash_delta("wide")
	var comfort_flash := _flash_delta("comfort")
	var checks := {"comfort_responds": comfort_span > 4.0 / 255.0,
		"comfort_span_reduced": comfort_span < wide_span * 0.60,
		"flash_excursion_reduced": comfort_flash < wide_flash,
		"fixed_restored": absf(samples.fixed[-1].gray - samples.comfort_fixed_return[-1].gray) <= 2.0 / 255.0}
	var report := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
	if report == null:
		quit(1)
		return
	report.store_string(JSON.stringify({"device": RenderingServer.get_video_adapter_name(), "samples": samples, "checks": checks,
		"wide_span": wide_span, "comfort_span": comfort_span, "wide_flash_delta": wide_flash, "comfort_flash_delta": comfort_flash}, "\t"))
	report.close()
	print("CINEMATIC COMFORT GPU ", checks)
	quit(0 if not checks.values().has(false) else 1)

func _flash(name: String) -> void:
	# A short full-field luminance stimulus is a deliberately severe surrogate,
	# not a measurement of a specific weapon's muzzle flash.
	background.set_shader_parameter("radiance", 8.0)
	var start := Time.get_ticks_msec()
	var values: Array[Dictionary] = []
	while Time.get_ticks_msec() - start < 100 or values.is_empty():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var pixel := image.get_pixel(image.get_width() / 2, image.get_height() / 2)
		values.append({"seconds": float(Time.get_ticks_msec() - start) / 1000.0, "gray": pixel.r})
	samples[name + "_flash"] = values
	background.set_shader_parameter("radiance", 0.05)

func _flash_delta(name: String) -> float:
	var baseline: float = samples[name + "_dark"][-1].gray
	var peak := 0.0
	for stage in ["_flash", "_recovery"]:
		for sample in samples[name + stage]:
			peak = maxf(peak, absf(float(sample.gray) - baseline))
	return peak
