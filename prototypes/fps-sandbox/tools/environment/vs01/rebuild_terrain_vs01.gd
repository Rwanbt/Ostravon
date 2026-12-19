extends SceneTree

## Rebuilds labs/world_lab_v02/terrain3d_data with the VS01 palette and the
## narrower, noisy wet-earth trail / industrial approach. Heights still come
## from the single analytic heightfield owned by terrain3d_builder.gd.
##
## Usage (after `godot --headless --editor --import`):
##   godot --headless --path prototypes/fps-sandbox \
##       --script res://tools/environment/vs01/rebuild_terrain_vs01.gd

const Builder = preload("res://labs/world_lab_v02/terrain3d_builder.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var builder := Builder.new()
	var terrain: Node3D = builder.create_node()
	root.add_child(terrain)
	await process_frame
	var started := Time.get_ticks_msec()
	if not builder.import(terrain):
		push_error("VS01_TERRAIN_FAIL import")
		quit(1)
		return
	var save_error: Error = builder.save(terrain)
	if save_error != OK:
		push_error("VS01_TERRAIN_FAIL save error=%d" % int(save_error))
		quit(1)
		return
	print("VS01_TERRAIN_OK ms=", Time.get_ticks_msec() - started,
		" textures=", Builder.TEXTURES.size())
	quit(0)
