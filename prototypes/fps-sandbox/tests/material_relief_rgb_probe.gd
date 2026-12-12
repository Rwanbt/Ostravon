extends SceneTree
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	lab._structured_review_root = args[0]
	root.add_child(lab)
	await process_frame
	for id: StringName in [&"brick_red",&"cobble_stone"]:
		var folder := args[0].path_join(str(id))
		var names := GeneratedPlasterPreview.available(folder)
		_expect(names.size() == 2,"Two independent source relief resolutions")
		var sizes: Array[int] = []
		for name: String in names:
			var review := GeneratedPlasterPreview.new()
			_expect(review.load_candidate(name,folder,id)==OK,"RGB + relief loads")
			if review.material == null:
				continue
			_expect(review.is_relief_study and review.source_sha.length()==64 and review.candidate_manifest_sha.length()==64,"Both provenance identities retained")
			_expect(review.depth.get_size()==Vector2(review.runtime_size,review.runtime_size),"Actual depth raster")
			_expect(review.material.uv1_scale.is_equal_approx(Vector3.ONE/1.6),"Metric scale preserved")
			var material := MaterialVisuals.variant(review.material,2.0,1.0) as ORMMaterial3D
			var pom := review.parallax(material,1.0,1.0,24,0.0,0.14,0.1)
			_expect(pom!=null and pom.get_shader_parameter("depth_map")==review.depth,"POM uses matching candidate depth")
			_expect(review.variation(material,2,0.0,0.14)==null,"No stochastic grid distortion")
			sizes.append(review.runtime_size)
			_expect(review.load_candidate(name,folder,&"plaster_aged")!=OK and review.material==null and review.source_sha.is_empty(),"Wrong ID clears state")
		sizes.sort()
		_expect(sizes==[1024,2048],"Native 1K and 2K accepted")
		var index: int=lab._ids.find(id)
		lab._material_select.select(index)
		lab._select_material(index)
		var master: BaseMaterial3D=lab._production_master
		for selection in [1,2]:
			lab._select_review(selection)
			_expect(lab._review!=null and not lab._review.source_sha.is_empty() and lab._reference_master==master,"A/B source review selected")
			_expect(lab._candidate_title.text.begins_with("B / RGB + RELIEF"),"Explicit source and geometry title")
		lab._select_review(0)
		_expect(lab._master==master and lab._review==null,"Return to canonical master")
	lab.queue_free()
	await process_frame
	print("Relief RGB review: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
