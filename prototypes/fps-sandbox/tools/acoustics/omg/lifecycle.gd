extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		printerr("Expected reference output lifecycle case")
		quit(1)
		return
	var mode := args[2]
	var bus := -1
	var capture: AudioEffectCapture
	var world: OmgWorld
	if mode != "idle":
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Effects")
		capture = AudioEffectCapture.new()
		AudioServer.add_bus_effect(bus, capture)
	if mode.begins_with("world-"):
		world = OmgWorld.new()
		world.use_gpu = false
		world.realtime = mode != "world-offline"
		world.bus = &"Effects"
		root.add_child(world)
	await create_timer(0.5).timeout
	if world != null:
		print("Lifecycle stats: ", world.stats())
		if mode == "world-stop":
			capture = null
			await preload("res://shutdown.gd").release(self, world, bus)
		else:
			world.queue_free()
			await process_frame
	print("Lifecycle case: ", mode)
	quit(0)
