extends SceneTree

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var buffer := ArenaSnapshotBuffer.new()
	buffer.add(100, [Vector3.ZERO], false)
	buffer.advance(6.0 / 60.0)
	buffer.add(103, [Vector3.RIGHT * 3.0], false)
	buffer.add(109, [Vector3.RIGHT * 9.0], false)
	buffer.advance(5.0 / 60.0)
	var start: Vector3 = buffer.before[0]
	_expect(is_equal_approx(start.lerp(buffer.after[0], buffer.weight).x, 5.0),
		"Missing snapshot still interpolates between the surrounding server ticks")
	buffer.add(106, [Vector3.RIGHT * 30.0], false)
	_expect(buffer._samples.back()[0] == 109 and buffer._samples.size() == 2,
		"An obsolete snapshot does not reorder the playhead")
	buffer.advance(0.50)
	_expect(buffer.weight == 1.0 and buffer.after[0] == Vector3.RIGHT * 9.0,
		"Packet drought holds the newest authoritative pose")
	for tick in range(110, 150):
		buffer.add(tick, [Vector3.RIGHT * float(tick)], false)
	_expect(buffer._samples.size() == ArenaSnapshotBuffer.LIMIT,
		"Remote history has a fixed capacity")
	var respawn := Vector3.RIGHT * -10.0
	buffer.add(151, [respawn], true)
	buffer.advance(0.0)
	_expect(buffer.before[0] == respawn and buffer.after[0] == respawn,
		"A new life discards old motion instead of blending across a respawn")
	print("Network snapshot buffer: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
