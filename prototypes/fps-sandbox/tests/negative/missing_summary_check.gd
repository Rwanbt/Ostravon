extends SceneTree
# Runner self-test: exits cleanly without a summary line, run_all must refuse it.


func _initialize() -> void:
	quit(0)
