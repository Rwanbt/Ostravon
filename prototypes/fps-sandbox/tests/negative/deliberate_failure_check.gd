extends SceneTree
# Runner self-test: must be reported as a failure by run_all.


func _initialize() -> void:
	push_error("FAIL: deliberate failure checks the test runner")
	print("Deliberate failure: 0 passed, 1 failed.")
	quit(1)
