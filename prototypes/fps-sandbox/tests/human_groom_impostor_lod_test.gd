extends SceneTree

const Controller = preload("res://tools/human/groom/hair_impostor_lod.gd")
class FakePlayback extends Node3D:
	var calls: int = 0
	var valid: bool = true
	var direction: Vector3
	func update_view(value: Vector3) -> int:
		calls += 1
		direction = value
		return 0 if valid else -1

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for px: float in [NAN,INF,-1.0,0.0]:
		expect(Controller.choose_level(px,Controller.IMPOSTOR)==Controller.FULL,"Invalid projected size fails closed")
	expect(Controller.choose_level(65.0)==Controller.IMPOSTOR,"Inclusive enter")
	expect(Controller.choose_level(65.01)==Controller.FULL,"Full above enter")
	expect(Controller.choose_level(80.0)==Controller.FULL,"Full remains in deadband")
	expect(Controller.choose_level(80.0,Controller.IMPOSTOR)==Controller.IMPOSTOR,"Impostor remains in deadband")
	expect(Controller.choose_level(90.0,Controller.IMPOSTOR)==Controller.FULL,"Inclusive exit")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640,640)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var full := Node3D.new()
	var playback := FakePlayback.new()
	stage.add_child(full)
	stage.add_child(playback)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(0,0,2)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	var bounds := AABB(Vector3(-0.1,-0.1,-0.1),Vector3(0.2,0.2,0.2))
	var controller = Controller.new()
	expect(controller.configure(full,playback,bounds) and full.visible and not playback.visible,"Configure starts full")
	camera.size = 3.2
	expect(controller.update(camera)==Controller.IMPOSTOR and not full.visible and playback.visible,"Far orthographic projection switches")
	expect(playback.direction.normalized().is_equal_approx(Vector3.BACK),"Orthographic view direction")
	camera.size = 1.6
	expect(controller.update(camera)==Controller.IMPOSTOR,"Deadband stays impostor")
	camera.size = 1.0
	expect(controller.update(camera)==Controller.FULL and full.visible and not playback.visible,"Near exits impostor")
	expect(controller.metrics().switches==2,"Counts actual switches")
	camera.size = 3.2
	playback.valid = false
	expect(controller.update(camera)==Controller.FULL and full.visible,"Failed playback view fails closed")
	playback.valid = true
	expect(controller.update(camera)==Controller.IMPOSTOR,"Recovers valid playback")
	playback.position.x = 0.1
	expect(controller.update(camera)==Controller.FULL,"Mismatched transforms fail closed")
	playback.position.x = 0.0
	expect(controller.update(camera)==Controller.IMPOSTOR,"Matching transforms recover")
	expect(controller.update(null)==Controller.FULL,"Invalid camera fails closed")
	camera.position.z = 0.1
	expect(controller.update(camera)==Controller.FULL,"Near-plane intersection fails closed")
	camera.position.z = 2.0
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.position.z = 10.0
	expect(controller.update(camera)==Controller.IMPOSTOR,"Far perspective switch")
	expect(playback.direction.normalized().is_equal_approx(Vector3.BACK),"Perspective camera direction")
	controller.reset()
	expect(full.visible and not playback.visible,"Explicit reset shows full")
	expect(not controller.configure(full,playback,AABB()),"Invalid bounds rejected")
	expect(controller.update(camera)==Controller.FULL,"Invalid reconfigure cannot reuse old bounds")
	expect(controller.configure(full,playback,bounds),"Valid reconfigure")
	playback.free()
	expect(controller.update(camera)==Controller.FULL and full.visible,"Freed playback fails closed")
	viewport.free()
	print("HAIR_IMPOSTOR_LOD_CPU checks=",checks," failures=",failures)
	print("%d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
