extends RefCounted

static func release(tree: SceneTree, world: OmgWorld, bus: int) -> void:
	# Give the audio thread time to release the native playback before
	# OmgWorld.exit_tree drops its host; immediate quit reproduced a leak warning.
	for child in world.get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
	await tree.create_timer(0.1).timeout
	world.queue_free()
	await tree.process_frame
	AudioServer.remove_bus(bus)
	await tree.create_timer(0.1).timeout
