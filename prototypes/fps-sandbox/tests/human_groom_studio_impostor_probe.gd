extends "res://tests/human_groom_gpu_ribbon_studio_probe.gd"
const Auto = preload("res://tools/human/groom/hair_impostor_lod.gd")
const Capture = preload("res://tools/human/groom/capture_hair_impostor.gd")
const Playback = preload("res://tools/human/groom/hair_impostor_playback.gd")

func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var full: Node3D = backend._ribbon_node
	var bounds: AABB = backend._ribbon_metrics.bounds
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var target: Vector3 = lab.preview.target
	lab._impostor_directory = output.path_join("atlas")
	v.scaling_3d_scale = 1.0
	v.use_taa = false
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	var started: int = Time.get_ticks_usec()
	await lab._bake_impostor()
	var bake_ms: float = (Time.get_ticks_usec()-started)/1000.0
	if not expect(is_instance_valid(lab._impostor_node) and lab._impostor_controller!=null,"Studio bake and load"):
		printerr("Status: ",lab.status.text)
		quit(1)
		return
	expect(lab._impostor_node.source_ids.size()==source.curves.size(),"All source IDs preserved")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lab._impostor_directory.path_join("hair-impostor-manifest.json")))
	var sig: String = Capture.source_signature(source,lab._impostor_appearance_key())
	expect(Playback.validate_signature(manifest,sig) and manifest.body_occlusion,"Signed occluded manifest")
	var auto: Auto = lab._impostor_controller
	var sizes: Array[Dictionary] = []
	for distance: float in [0.43,3.8,2.1,0.95,3.8,0.43]:
		lab.preview.frame(target,distance,true)
		lab.preview.camera.force_update_transform()
		lab._tick_impostor()
		var m: Dictionary = auto.metrics()
		sizes.append({"distance":distance,"px":m.projected_diameter_px,"level":m.level,"switches":m.switches})
		expect(full.visible != lab._impostor_node.visible,"Mutually exclusive representations")
		expect(backend._ribbon_source_token==token and backend._ribbon_node==full,"No source or renderer reconstruction")
		await _image_for("lod-%02d"%sizes.size())
	expect(sizes[0].level==Auto.FULL and sizes[1].level==Auto.IMPOSTOR and sizes[2].level==Auto.IMPOSTOR and sizes[3].level==Auto.FULL and sizes[4].level==Auto.IMPOSTOR and sizes[5].level==Auto.FULL,"Actual camera hysteresis")
	lab._drop_impostor()
	expect(full.visible and lab._impostor_controller==null,"Manual disable restores full")
	started = Time.get_ticks_usec()
	lab._load_impostor()
	var load_ms: float = (Time.get_ticks_usec()-started)/1000.0
	expect(lab._impostor_controller!=null,"Persisted atlas reload")
	lab.preview.frame(target,3.8,true)
	lab._tick_impostor()
	expect(not full.visible,"Reloaded atlas displays")
	var saved_color: Color = backend.advanced_hair_material.get_shader_parameter("color")
	lab._update_hair_settings({"color":Color("#a47532")})
	expect(lab._impostor_controller==null and full.visible,"Material change invalidates active atlas")
	lab._load_impostor()
	expect(lab._impostor_controller==null and full.visible,"Stale saved atlas rejected")
	lab._update_hair_settings({"color":saved_color})
	lab._load_impostor()
	expect(lab._impostor_controller!=null,"Restored exact appearance reloads atlas")
	lab._drop_impostor()
	expect(lab.identity.groom.to_dictionary()==before and backend._scalp_preview.source_data(token).curves==source.curves,"Author and source untouched")
	var report: Dictionary = {"sources":source.curves.size(),"bake_ms":bake_ms,"load_ms":load_ms,"atlas_bytes":manifest.raw_bytes,"sizes":sizes,"checks":checks,"failures":failures}
	var file := FileAccess.open(output.path_join("studio-impostor-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify(report,"\t"))
		file.close()
	print("Studio impostor integration: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
