extends "res://tests/human_groom_gpu_ribbon_studio_probe.gd"
const Auto = preload("res://tools/human/groom/hair_impostor_lod.gd")
const Capture = preload("res://tools/human/groom/capture_hair_impostor.gd")
const Playback = preload("res://tools/human/groom/hair_impostor_playback.gd")

func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var bounds: AABB = backend._ribbon_metrics.bounds
	var directory: String = ProjectSettings.globalize_path("res://../../build/human/groom-backend-audit/studio-impostor-integration/atlas")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--atlas="):
			directory = arg.trim_prefix("--atlas=")
	var signature: String = Capture.source_signature(source,lab._impostor_appearance_key())
	var template = Playback.build(directory,AABB(),0,signature)
	if not expect(is_instance_valid(template),"Exact signed matching atlas"):
		quit(1)
		return
	var body_mesh: ArrayMesh = backend.body.bake_mesh_from_current_skeleton_pose()
	if not expect(body_mesh!=null and body_mesh.get_surface_count()>0,"Real baked character body"):
		template.free()
		quit(1)
		return
	var crowd := Node3D.new()
	lab.preview.stage.add_child(crowd)
	var actors: Array[Node3D] = []
	var controllers: Array[Auto] = []
	var hairs: Array[Node3D] = []
	var proxies: Array[Node3D] = []
	var full_source: Node3D = backend._ribbon_node
	var build_at: int = Time.get_ticks_usec()
	for i: int in 12:
		var actor := Node3D.new()
		crowd.add_child(actor)
		# Four columns, three depth rows. Identical asset resources;
		# distinct transforms and per-actor view state.
		actor.position = Vector3((float(i%4)-1.5)*1.0,0.0,-4.0-float(i/4)*1.8)
		var body := MeshInstance3D.new()
		body.mesh = body_mesh
		body.material_override = backend.body.material_override
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		actor.add_child(body)
		var hair: Node3D = full_source.duplicate(0)
		actor.add_child(hair)
		var proxy: Node3D = template.instantiate_shared()
		if not expect(is_instance_valid(proxy),"Shared playback instance created"):
			template.free()
			crowd.free()
			quit(1)
			return
		actor.add_child(proxy)
		var controller := Auto.new()
		expect(controller.configure(hair,proxy,bounds),"Resident actor LOD")
		expect(proxy._material.get_shader_parameter("hair_atlas")==template._material.get_shader_parameter("hair_atlas"),"Shared atlas texture")
		expect(hair.get_child(0).multimesh==full_source.get_child(0).multimesh,"Shared full strand buffer")
		actors.append(actor)
		controllers.append(controller)
		hairs.append(hair)
		proxies.append(proxy)
		actor.hide()
	var build_ms: float = (Time.get_ticks_usec()-build_at)/1000.0
	template.free()
	lab.preview.pivot.hide()
	var camera: Camera3D = lab.preview.camera
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.position = Vector3(0,1.35,0)
	camera.look_at(Vector3(0,1.1,-5))
	camera.force_update_transform()
	v.scaling_3d_scale = 1.0
	v.use_taa = false
	var rid: RID = v.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows: Array[Dictionary] = []
	for n: int in [4,8,12]:
		for i: int in 12:
			actors[i].visible = i<n
		var results: Dictionary = {}
		for condition: String in ["full","auto"]:
			# One near actor; remaining actors at their distant locations.
			actors[0].position = Vector3(-0.65,0,-1.35)
			actors[0].force_update_transform()
			for i: int in n:
				controllers[i].reset()
			var update: Array[float] = []
			var gpu: Array[float] = []
			var cpu: Array[float] = []
			var counts: Dictionary = {}
			for frame: int in 76:
				var at: int = Time.get_ticks_usec()
				var far: int = 0
				for i: int in n:
					if condition=="auto":
						far += int(controllers[i].update(camera)==Auto.IMPOSTOR)
				var update_ms: float = (Time.get_ticks_usec()-at)/1000.0
				if frame>=16:
					update.append(update_ms)
				await _frame()
				if frame>=16:
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
					cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
				counts = {"full":n-far,"atlas":far}
			expect(counts.full+counts.atlas==n and (counts.atlas==0 if condition=="full" else counts.atlas==n-1),"Expected mixed LOD population")
			for i: int in n:
				expect(hairs[i].visible!=proxies[i].visible,"One hair representation per actor")
			expect(v.get_texture().get_image().save_png(output.path_join("crowd-%02d-%s.png"%[n,condition]))==OK,"Crowd capture")
			results[condition] = {"gpu_ms":_summary(gpu),"cpu_ms":_summary(cpu),"controller_ms":_summary(update),"counts":counts,"primitives":v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}
		rows.append({"actors":n,"results":results})
		print("CROWD ",JSON.stringify(rows[-1]))
	# Explicit near/far transition for an individual actor, with all resources resident.
	var full: Node3D = hairs[0]
	var proxy: Node3D = proxies[0]
	actors[0].position = Vector3(-1.5,0,-4.0)
	actors[0].force_update_transform()
	expect(controllers[0].update(camera)==Auto.IMPOSTOR and not full.visible and proxy.visible,"Near actor retreats to atlas")
	actors[0].position = Vector3(-0.65,0,-1.35)
	actors[0].force_update_transform()
	expect(controllers[0].update(camera)==Auto.FULL and full.visible and not proxy.visible,"Approaching actor restores resident fibres")
	crowd.free()
	lab.preview.pivot.show()
	expect(backend._ribbon_node==full_source and backend._ribbon_source_token==token and lab.identity.groom.to_dictionary()==before,"Reference document intact")
	var file := FileAccess.open(output.path_join("crowd-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"rows":rows,"build_ms":build_ms,"source_fibers":source.curves.size(),"checks":checks,"failures":failures,"adapter":RenderingServer.get_video_adapter_name(),"scope":"12 static cloned bodies, shared identical assets, fixed light, one near actor, no gameplay/network or full animation; 60 samples per condition."},"\t"))
		file.close()
	print("Crowd hair LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
