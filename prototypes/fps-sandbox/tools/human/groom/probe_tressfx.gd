extends SceneTree
const Fixture=preload("res://tools/human/groom/solver_fixture.gd")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	if not ClassDB.class_exists("TressFXHair"):
		printerr("Native extension unavailable")
		quit(2)
		return
	var rest: Array[PackedVector3Array]=Fixture.curves()
	if not Fixture.write_tfx("user://fixture.tfx",rest) or not Fixture.write_tfx("user://short.tfx",Fixture.curves(0.12)):
		quit(2)
		return
	var stage:=Node3D.new()
	root.add_child(stage)
	var camera:=Camera3D.new()
	stage.add_child(camera)
	camera.position=Vector3(0.3,0.2,0.65)
	camera.look_at(Vector3(0.1,0.18,0))
	camera.current=true
	var light:=DirectionalLight3D.new()
	stage.add_child(light)
	light.rotation_degrees=Vector3(-35,-30,0)
	var hair: Node3D=ClassDB.instantiate("TressFXHair")
	hair.set("tfx_path","user://fixture.tfx")
	hair.set("num_follow_hairs",0)
	hair.set("gravity",9.81)
	var tuned: bool="--tuned" in OS.get_cmdline_user_args()
	hair.set("length_iterations",32 if tuned else 16)
	hair.set("local_iterations",8 if tuned else 4)
	hair.set("local_stiffness",0.7 if tuned else 0.2)
	hair.set("global_stiffness",0.0)
	hair.set("damping",1.0-exp(-8.0/60.0))
	hair.set("simulate_offscreen",true)
	stage.add_child(hair)
	var timings:=PackedFloat32Array()
	for frame: int in 240:
		await process_frame
		await RenderingServer.frame_post_draw
		if frame>=60:
			timings.append(float(hair.call("get_cpu_time_usec"))/1000.0)
	var current: Array[PackedVector3Array]=await capture(hair)
	var metrics: Dictionary=Fixture.metrics(rest,current)
	print("GPU ",JSON.stringify(metrics))
	timings.sort()
	print("GPU submission p50_ms=",timings[90]," p95_ms=",timings[171]," strands=",hair.call("get_guide_strand_count")," vertices=",hair.call("get_vertex_count"))
	var start: int=Time.get_ticks_usec()
	hair.set("tfx_path","user://short.tfx")
	var submission: float=(Time.get_ticks_usec()-start)/1000.0
	for frame: int in 10:
		await process_frame
		await RenderingServer.frame_post_draw
	current=await capture(hair)
	var reload_metrics: Dictionary=Fixture.metrics(Fixture.curves(0.12),current)
	print("GPU reload submit_ms=",submission," result=",JSON.stringify(reload_metrics))
	stage.queue_free()
	await process_frame
	quit(0 if metrics.valid and reload_metrics.valid else 1)
func capture(hair: Node3D) -> Array[PackedVector3Array]:
	hair.call("capture_positions")
	for frame: int in 5:
		await process_frame
		await RenderingServer.frame_post_draw
	var values: PackedFloat32Array=hair.call("get_captured_positions")
	var result: Array[PackedVector3Array]=[]
	if values.size()<Fixture.STRANDS*Fixture.POINTS*4:
		return result
	for strand: int in Fixture.STRANDS:
		var points:=PackedVector3Array()
		for index: int in Fixture.POINTS:
			var offset: int=(strand*Fixture.POINTS+index)*4
			points.append(Vector3(values[offset],values[offset+1],values[offset+2]))
		result.append(points)
	return result
