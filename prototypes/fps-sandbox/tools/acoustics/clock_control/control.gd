extends SceneTree

const HZ := 60
var players: Array[Node] = []
var spatial := true
var phases: Array[Array] = []
var listener: Camera3D
var capture: AudioEffectCapture
var mix_increments: Array[int] = []
var mix_intervals_us: Array[int] = []

func _initialize() -> void:
	run.call_deferred()

func phase(ticks: int, offset: int, observe_mix: bool) -> int:
	var submitted := 0
	var available := capture.get_frames_available()
	var last_growth_us := Time.get_ticks_usec()
	for tick in ticks:
		await physics_frame
		if observe_mix:
			# WHY: frames-available growth between physics ticks exposes the driver's mix block cadence.
			var now_available := capture.get_frames_available()
			if now_available > available:
				var now_us := Time.get_ticks_usec()
				mix_increments.append(now_available - available)
				mix_intervals_us.append(now_us - last_growth_us)
				last_growth_us = now_us
			available = now_available
		var absolute := tick + offset
		var angle := TAU * float(absolute % 240) / 240.0
		listener.position = Vector3(0.7 * cos(angle), 1.4, 0.7 * sin(angle))
		for index: int in phases[absolute % HZ]:
			players[index].play()
			submitted += 1
	return submitted

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 5 or not args[0].is_valid_int() or not args[1].is_valid_int() or args[4] not in ["2d", "3d"]:
		printerr("Expected count seconds stimulus output mode (2d/3d)")
		quit(2)
		return
	spatial = args[4] == "3d"
	var count := int(args[0])
	var seconds := int(args[1])
	if count not in [0, 8, 16, 32, 64, 128] or seconds < 1 or seconds > 300 or FileAccess.file_exists(args[3]):
		printerr("Invalid count, duration or existing report")
		quit(2)
		return
	var pcm := FileAccess.get_file_as_bytes(args[2])
	var rate := int(AudioServer.get_mix_rate())
	if rate != 44100 or pcm.size() != 10584:
		printerr("Unexpected stimulus or rate: ", pcm.size(), " ", rate)
		quit(2)
		return
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = pcm
	root.audio_listener_enable_3d = true
	listener = Camera3D.new()
	root.add_child(listener)
	listener.current = true
	for i in HZ:
		phases.append([])
	for index in count:
		var player: Node
		if spatial:
			var positional := AudioStreamPlayer3D.new()
			positional.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
			var angle := TAU * index / count
			positional.position = Vector3(10.0 * cos(angle), 1.4 if index % 2 == 0 else 3.0, 10.0 * sin(angle))
			player = positional
		else:
			var flat := AudioStreamPlayer.new()
			flat.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
			player = flat
		player.stream = stream
		player.volume_db = -36.0
		root.add_child(player)
		players.append(player)
		phases[floori(float(index * HZ) / count)].append(index)
	capture = AudioEffectCapture.new()
	capture.buffer_length = seconds + 5.0
	AudioServer.add_bus_effect(0, capture)
	await create_timer(0.5).timeout
	await phase(HZ, 0, false)
	capture.clear_buffer()
	var discarded_before := capture.get_discarded_frames()
	var started := Time.get_ticks_usec()
	var events := await phase(seconds * HZ, HZ, true)
	var elapsed := (Time.get_ticks_usec() - started) / 1000000.0
	var frames := capture.get_buffer(capture.get_frames_available())
	var discarded := capture.get_discarded_frames() - discarded_before
	var energy := 0.0
	var peak := 0.0
	for frame in frames:
		energy += float(frame.x) * float(frame.x) + float(frame.y) * float(frame.y)
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	var pcm_path: String = args[3] + ".f32"
	var pcm_out := FileAccess.open(pcm_path, FileAccess.WRITE)
	if pcm_out == null:
		printerr("Cannot write PCM: ", pcm_path)
		quit(2)
		return
	for frame in frames:
		pcm_out.store_float(frame.x)
		pcm_out.store_float(frame.y)
	pcm_out.close()
	var drift := float(frames.size()) / rate - elapsed
	var valid := absf(drift) < 0.4 and discarded == 0 and events == count * seconds and (count == 0 or (peak > 0.0 and peak < 1.0))
	var report := {"schema_version": 1, "mode": args[4], "stimulus_sha256": FileAccess.get_sha256(args[2]), "godot": Engine.get_version_info().string, "driver": AudioServer.get_driver_name(), "sources": count, "events": events, "seconds": seconds, "elapsed_s": elapsed, "frames": frames.size(), "rate": rate, "drift_s": drift, "discarded": discarded, "energy": energy, "peak": peak, "pcm_f32_stereo": pcm_path.get_file(), "pcm_sha256": FileAccess.get_sha256(pcm_path), "mix_block_frames": summarize(mix_increments), "mix_growth_interval_us": summarize(mix_intervals_us), "output_latency_s": AudioServer.get_output_latency(), "valid": valid}
	print(JSON.stringify(report))
	var file := FileAccess.open(args[3], FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(report, "  "))
	file.flush()
	var saved := file.get_error() == OK
	file.close()
	for player in players:
		player.stop()
		player.stream = null
		player.queue_free()
	await create_timer(0.2).timeout
	players.clear()
	quit(0 if valid and saved else 1)

func summarize(values: Array[int]) -> Dictionary:
	if values.is_empty():
		return {"count": 0}
	var ordered := values.duplicate()
	ordered.sort()
	var histogram := {}
	for value in ordered:
		histogram[str(value)] = histogram.get(str(value), 0) + 1
	return {"count": ordered.size(), "min": ordered[0], "p50": ordered[ordered.size() / 2], "p95": ordered[mini(ordered.size() - 1, int(ceil(0.95 * ordered.size())) - 1)], "max": ordered[-1], "histogram": histogram}
