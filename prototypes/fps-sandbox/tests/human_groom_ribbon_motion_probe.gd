extends "res://tests/human_groom_gpu_ribbon_studio_probe.gd"
## Real XPBD guides, sparse GPU displacement, fixed dt. Qualification of
## rendered motion and resource residency, not of individual fibre contacts.
const Geometry = preload("res://systems/character/groom/simulation/collision_geometry.gd")

func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var renderer: Node3D = backend._ribbon_node
	var rest_stats: Dictionary = backend.fiber_stats.duplicate(true)
	var material: ShaderMaterial = backend._ribbon_materials[0]
	var texture: Texture2D = material.get_shader_parameter("curve_data")
	var ids: Array[int] = lab.identity.groom.curves.ids()
	var selected: Array[int] = []
	var guide_count: int = 12
	var frames: int = 60
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--guides="):
			guide_count = clampi(int(arg.trim_prefix("--guides=")),1,12)
		if arg.begins_with("--frames="):
			frames = clampi(int(arg.trim_prefix("--frames=")),12,120)
	for i: int in mini(guide_count,ids.size()):
		selected.append(ids[floori(float(i)*ids.size()/mini(guide_count,ids.size()))])
	v.scaling_3d_scale = 1.0
	v.use_taa = false
	lab.preview.view("Front")
	await _image_for("rest")
	backend.ribbon_motion_requested = true
	var at: int = Time.get_ticks_usec()
	if not expect(backend.enable_simulation(lab.identity.groom,selected) and backend.ribbon_motion_active(),"Sparse motion activated on actual Studio groom"):
		quit(1)
		return
	var prepare_ms: float = (Time.get_ticks_usec()-at)/1000.0
	var motion = backend._guide_motion
	var map: Texture2D = material.get_shader_parameter("guide_motion_map")
	var delta: Texture2D = material.get_shader_parameter("guide_motion_delta")
	expect(material.get_shader_parameter("guide_motion_enabled") and not material.get_shader_parameter("density_valid"),"Dynamic material, static density disabled")
	await _image_for("motion-start")
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	var update_ms: Array[float] = []
	var cpu_ms: Array[float] = []
	var gpu_ms: Array[float] = []
	var maximum: float = 0.0
	var anchor_error: float = 0.0
	var audits: Array[Dictionary] = []
	var rest_head: Transform3D = backend._frame.skin_transform(&"head").orthonormalized()
	for i: int in frames:
		at = Time.get_ticks_usec()
		lab._advance_head_motion(1.0/60.0)
		lab.appearance.publish_pose(1.0/60.0)
		cpu_ms.append((Time.get_ticks_usec()-at)/1000.0)
		if not expect(backend.ribbon_motion_active() and backend._guide_motion==motion and backend._ribbon_node==renderer and backend._ribbon_source_token==token and backend.fiber_node.visible and material.get_shader_parameter("curve_data")==texture and material.get_shader_parameter("guide_motion_map")==map and material.get_shader_parameter("guide_motion_delta")==delta,"Resident geometry and textures frame %d"%i):
			printerr("Motion failure: ",backend.error," simulation=",backend.simulating()," active=",backend.ribbon_motion_active()," solver=",backend.dynamics.metrics(backend.colliders))
			quit(1)
			return
		var metrics: Dictionary = backend.ribbon_motion_metrics
		update_ms.append(metrics.update_ms)
		maximum = maxf(maximum,metrics.max_residual_m)
		anchor_error = maxf(anchor_error,metrics.max_guide_anchor_residual_m)
		var expected: Transform3D = backend._frame.skin_transform(&"head").orthonormalized()*rest_head.inverse()
		expect(renderer.transform.is_equal_approx(expected),"Rigid head anchoring")
		await _frame()
		gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid()))
		if i in [frames/3-1,2*frames/3-1,frames-1]:
			var img: Image = v.get_texture().get_image()
			expect(img.save_png(output.path_join("motion-%02d.png"%i))==OK,"Motion capture")
			audits.append(_audit(source.curves,motion,backend.colliders,i))
	var last: Dictionary = backend.ribbon_motion_metrics.duplicate(true)
	var solver: Dictionary = backend.dynamics.metrics(backend.colliders)
	expect(maximum>0.0001 and last.update_count==frames,"Nonzero guide residual over all updates")
	expect(lab.identity.groom.to_dictionary()==before and backend._scalp_preview.source_data(token).curves==source.curves,"Rest author and source immutable")
	lab._reset_head()
	lab.appearance.publish_pose()
	backend.stop_simulation()
	expect(not backend.ribbon_motion_active() and backend.fiber_node.visible and backend.fiber_stats.fibers==rest_stats.fibers and not backend._ribbon_materials[0].get_shader_parameter("guide_motion_enabled"),"Stop restores static renderer")
	await _image_for("restored")
	var file := FileAccess.open(output.path_join("motion-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"sources":source.curves.size(),"guides":selected.size(),"frames":frames,"prepare_ms":prepare_ms,"update_ms":_summary(update_ms),"pose_cpu_ms":_summary(cpu_ms),"gpu_ms":_summary(gpu_ms),"max_residual_m":maximum,"max_guide_anchor_error_m":anchor_error,"motion":last,"guide_solver":solver,"audits":audits,"checks":checks,"failures":failures,"scope":"Static source and interpolated GPU displacement; individual length/contact diagnostics sampled CPU reconstruction, not constrained or fully qualified"},"\t"))
		file.close()
	print("Human groom ribbon motion: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _audit(curves: Dictionary, motion, colliders: Array[Dictionary], frame: int) -> Dictionary:
	var ids: Array = curves.keys()
	ids.sort()
	var maximum: float = 0.0
	var sum_sq: float = 0.0
	var edges: int = 0
	var penetration: float = 0.0
	var penetrated: int = 0
	var baseline_penetration: float = 0.0
	var baseline_penetrated: int = 0
	var count: int = mini(128,ids.size())
	var map_image: Image = motion._map_image
	var delta_image: Image = motion._delta_image
	var rigid: Transform3D = motion.rigid_transform()
	for index: int in count:
		var id: int = ids[floori((float(index)+0.5)*ids.size()/count)]
		var line: PackedVector3Array = curves[id]
		var arc := PackedFloat64Array([0.0])
		for i: int in range(1,line.size()):
			arc.append(arc[-1]+line[i].distance_to(line[i-1]))
		var binding: Color = map_image.get_pixel(id*2%1024,id*2/1024)
		var weights: Color = map_image.get_pixel((id*2+1)%1024,(id*2+1)/1024)
		var previous: Vector3 = rigid*line[0]
		var bad: bool = false
		var baseline_bad: bool = false
		for i: int in range(1,line.size()):
			var f: float = arc[i]/arc[-1]
			var residual := Vector3.ZERO
			if i>1 and weights.a>binding.a:
				var x: float = f*31.0
				var lo: int = floori(x)
				for k: int in 3:
					var row: int = roundi(binding[k])
					var a: Color = delta_image.get_pixel(lo,row)
					var b: Color = delta_image.get_pixel(mini(lo+1,31),row)
					var c: Color = a.lerp(b,x-lo)
					residual += Vector3(c.r,c.g,c.b)*weights[k]
				residual *= smoothstep(binding.a,weights.a,f)
			var point: Vector3 = rigid*(line[i]+residual)
			var err: float = absf(point.distance_to(previous)/line[i].distance_to(line[i-1])-1.0)
			maximum = maxf(maximum,err)
			sum_sq += err*err
			edges += 1
			if i>1:
				for collider: Dictionary in colliders:
					var a: Vector3 = collider.a
					var b: Vector3 = collider.b
					var distance: float = point.distance_to(Geometry3D.get_closest_point_to_segment(point,a,b))
					var depth: float = maxf(0.0,float(collider.radius)-distance)
					penetration = maxf(penetration,depth)
					bad = bad or depth>0.002
					var rigid_point: Vector3 = rigid*line[i]
					var base_depth: float = maxf(0.0,float(collider.radius)-rigid_point.distance_to(Geometry3D.get_closest_point_to_segment(rigid_point,a,b)))
					baseline_penetration = maxf(baseline_penetration,base_depth)
					baseline_bad = baseline_bad or base_depth>0.002
			previous = point
		penetrated += int(bad)
		baseline_penetrated += int(baseline_bad)
	return {"frame":frame,"sampled_fibers":count,"edges":edges,"edge_rms_pct":sqrt(sum_sq/maxi(edges,1))*100.0,"edge_max_pct":maximum*100.0,"max_capsule_penetration_m":penetration,"fibers_penetrating_gt_2mm":penetrated,"rigid_baseline_max_penetration_m":baseline_penetration,"rigid_baseline_fibers_gt_2mm":baseline_penetrated}
