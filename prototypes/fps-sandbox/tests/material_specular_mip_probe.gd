extends SceneTree
## Review fixtures: exercise the exact texture and material path, not synthetic timings.
var checks := 0
var failed := 0
func _initialize() -> void:
	_run.call_deferred()
func _expect(condition: bool,label: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",label])
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	lab._structured_review_root = args[0]
	root.add_child(lab)
	await process_frame
	for id: StringName in [&"brick_red",&"cobble_stone"]:
		var index: int=lab._ids.find(id)
		lab._material_select.select(index)
		lab._select_material(index)
		_expect(lab._specular_mips.disabled,"Disabled on production master")
		for selection in [1,2]:
			lab._select_review(selection)
			var review: GeneratedPlasterPreview=lab._review
			if review==null:
				quit(1)
				return
			var base := review.material.orm_texture.get_image()
			var start := Time.get_ticks_usec()
			var filtered := review.specular_filtered_orm()
			var elapsed := (Time.get_ticks_usec()-start)/1000.0
			_expect(filtered!=null and filtered==review.specular_filtered_orm(),"Lazy per-review texture cached")
			if filtered==null:
				quit(1)
				return
			var actual := filtered.get_image()
			var a := base.get_data()
			var b := actual.get_data()
			var base_end := base.get_mipmap_offset(1)
			_expect(a.slice(0,base_end)==b.slice(0,base_end),"Base level identical")
			var invariant := a.size()==b.size()
			var increased := 0
			var max_delta := 0
			var sum_delta := 0
			var levels: Array[Dictionary]=[]
			for level in range(1,base.get_mipmap_count()+1):
				var count:=maxi(1,base.get_width()>>level)
				var offset:=base.get_mipmap_offset(level)
				var changed:=0
				var total:=0
				for i in range(offset,offset+count*count*3,3):
					var delta:=int(b[i+1])-int(a[i+1])
					invariant=invariant and a[i]==b[i] and a[i+2]==b[i+2] and delta>=0 and delta<=39
					changed+=int(delta>0)
					total+=delta
					max_delta=maxi(max_delta,delta)
				increased+=changed
				sum_delta+=total
				levels.append({"level":level,"side":count,"changed_fraction":float(changed)/(count*count),"mean_delta":float(total)/(count*count)/255.0})
			_expect(invariant and increased>0,"Only roughness changes; AO and metal preserved")
			print("METRIC ",JSON.stringify({"id":id,"size":base.get_width(),"ms":elapsed,"changed":increased,"max_delta":max_delta/255.0,"levels":levels}))
			lab._shape_select.select(1)
			lab._select_shape(1)
			lab._variation_select.select(3)
			lab._specular_mips.button_pressed=true
			var pom: Material=lab._candidate._material
			_expect(lab._specular_effective and pom is ShaderMaterial and pom.get_shader_parameter("orm_map")==filtered,"POM uses filtered ORM")
			_expect(pom.get_shader_parameter("depth_map")==review.depth and pom.get_shader_parameter("normal_map")==review.material.normal_texture,"POM depth and normal unchanged")
			lab._normal.value=0.5
			_expect(lab._specular_mips.disabled and not lab._specular_effective,"Disable at other normal scales")
			lab._normal.value=1.0
			lab._wetness.value=0.5
			_expect(lab._specular_mips.disabled and not lab._specular_effective,"Disable wet review")
			lab._wetness.value=0.0
			lab._variation_select.select(0)
			lab._refresh_variant()
			_expect(lab._specular_effective and lab._candidate._material.orm_texture==filtered,"Native review uses same filtered ORM")
			lab._native_filter_select.select(2)
			lab._refresh_variant()
			_expect(not lab._specular_effective and lab._specular_mips.disabled,"No-mip diagnostic bypasses filter")
			lab._native_filter_select.select(0)
			lab._refresh_variant()
			lab._specular_mips.button_pressed=false
			_expect(not lab._specular_effective and lab._candidate._material.orm_texture==review.material.orm_texture,"Disable restores source")
		lab._select_review(0)
		_expect(lab._specular_mips.disabled and not lab._specular_effective,"No production modification")
	lab.queue_free()
	await process_frame
	print("Specular mip integration: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
