extends "res://tests/human_groom_gpu_ribbon_studio_probe.gd"
## Real Studio UI, fixed 60 Hz head movement. No XPBD or child contact claim.
func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var renderer: Node3D = backend._ribbon_node
	var material: ShaderMaterial = backend._ribbon_materials[0]
	var texture: Texture2D = material.get_shader_parameter("curve_data")
	var backing: int = backend.scalp_coverage_stats.get("active_roots",0)
	v.scaling_3d_scale = 1.0
	v.use_taa = false
	lab.preview.view("Front")
	await _image_for("rest")
	var start: int = Time.get_ticks_usec()
	lab.macro_motion_toggle.button_pressed = true
	lab.sim_toggle.button_pressed = true
	lab.set_process(false)
	var prepare_ms: float = (Time.get_ticks_usec()-start)/1000.0
	if not expect(backend.macro_motion_active() and backend.simulating() and lab.motion_toggle.button_pressed,"Macro motion starts from Studio controls"):
		quit(1)
		return
	expect(backend.scalp_coverage_stats.get("active_roots",0)==backing,"Root backing retained")
	expect(material.get_shader_parameter("macro_motion_enabled") and not material.get_shader_parameter("density_valid"),"Motion shader enabled, invalid rest density disabled")
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var peak: float = 0.0
	var peak_angle: float = 0.0
	var angle_at_stop: float = 0.0
	var motion_capture: int = -1
	for i: int in 180:
		start = Time.get_ticks_usec()
		if i<120:
			lab._advance_head_motion(1.0/60.0)
		lab.appearance.publish_pose(1.0/60.0)
		cpu.append((Time.get_ticks_usec()-start)/1000.0)
		if not expect(backend.macro_motion_active() and backend._ribbon_node==renderer and backend._ribbon_source_token==token and material.get_shader_parameter("curve_data")==texture and backend.fiber_node.visible,"Resident geometry frame %d"%i):
			quit(1)
			return
		var angle: float = backend._macro_motion.angle()
		if absf(angle)>peak:
			peak = absf(angle)
			peak_angle = angle
			motion_capture = i
		if i==119:
			angle_at_stop = angle
		expect(absf(angle)<=0.120001 and is_finite(angle),"Bounded motion")
		await _frame()
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid()))
		if i in [29,59,89,119,179]:
			expect(v.get_texture().get_image().save_png(output.path_join("motion-%03d.png"%i))==OK,"Actual dynamic capture")
	var last: Dictionary = backend.macro_motion_metrics
	expect(peak>0.0001 and absf(backend._macro_motion.angle())<0.001 and last.update_count==180,"Motion responds and settles")
	# Analytic isometry checked on a deterministic sample of actual source knots.
	var ids: Array = source.curves.keys()
	ids.sort()
	var max_edge: float = 0.0
	var max_anchor: float = 0.0
	var max_displacement: float = 0.0
	for j: int in 256:
		var line: PackedVector3Array = source.curves[ids[floori((float(j)+0.5)*ids.size()/256.0)]]
		var axis: Vector3 = (line[1]-line[0]).normalized()
		var rot := Basis(axis,peak_angle)
		var prev: Vector3 = line[0]
		for k: int in range(1,line.size()):
			var p: Vector3 = line[k] if k<=1 else line[0]+rot*(line[k]-line[0])
			max_edge = maxf(max_edge,absf(p.distance_to(prev)-line[k].distance_to(line[k-1])))
			max_displacement = maxf(max_displacement,p.distance_to(line[k]))
			if k<=1:
				max_anchor = maxf(max_anchor,p.distance_to(line[k]))
			prev = p
	expect(max_edge<0.000002 and max_anchor==0.0,"CPU mirror preserves every sampled edge and both anchors")
	expect(lab.identity.groom.to_dictionary()==before and backend._scalp_preview.source_data(token).curves==source.curves,"Author and source unchanged")
	# Reset at zero dt through UI, then stop and restore.
	lab.motion_toggle.button_pressed = false
	expect(backend.macro_motion_active() and absf(backend._macro_motion.angle())<0.000001,"Zero-dt head reset stays in macro mode")
	lab.sim_toggle.button_pressed = false
	expect(not backend.simulating() and not backend.macro_motion_active() and backend.fiber_node.visible and not backend._ribbon_materials[0].get_shader_parameter("macro_motion_enabled"),"Studio stop restores static mode")
	await _image_for("restored")
	var file := FileAccess.open(output.path_join("macro-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"sources":source.curves.size(),"frames":180,"prepare_ms":prepare_ms,"pose_cpu_ms":_summary(cpu),"gpu_ms":_summary(gpu),"peak_angle_rad":peak,"peak_frame":motion_capture,"angle_at_stop":angle_at_stop,"settled_angle":last.angle_rad,"sampled_fibers":256,"max_edge_error_m":max_edge,"max_anchor_error_m":max_anchor,"max_displacement_m":max_displacement,"checks":checks,"failures":failures,"scope":"bounded rigid secondary motion; no collision or XPBD claim"}, "\t"))
		file.close()
	print("Human groom macro motion: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
