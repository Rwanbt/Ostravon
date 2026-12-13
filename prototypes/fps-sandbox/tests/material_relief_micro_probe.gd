extends SceneTree
## Candidate loader and matching POM depth; fixture inputs are explicit.
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _select(folder: String,id: StringName,size: int,prefix: String) -> GeneratedPlasterPreview:
	for name: String in GeneratedPlasterPreview.available(folder):
		if not name.begins_with(prefix):
			continue
		var review := GeneratedPlasterPreview.new()
		if review.load_candidate(name,folder,id)==OK and review.runtime_size==size:
			return review
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(1)
		return
	for id: StringName in [&"brick_red",&"cobble_stone"]:
		var left := args[0].path_join(str(id))
		var right := args[1].path_join(str(id))
		for size: int in [1024,2048]:
			var a := _select(left,id,size,"reliefrgb_")
			var b := _select(right,id,size,"reliefmicro_")
			_expect(a!=null and b!=null,"Two verified review revisions")
			if a==null or b==null:
				quit(1)
				return
			_expect(not a.has_microdetail and b.has_microdetail and b.is_relief_study,"Explicit microdetail contract")
			_expect(a.source_sha==b.source_sha and a.candidate_manifest_sha!=b.candidate_manifest_sha,"Same source, distinct revision")
			_expect(a.relief_depth_image.get_data()==b.relief_depth_image.get_data(),"Exact depth pixels and mipmaps")
			_expect(a.material.albedo_texture.get_image().get_data()==b.material.albedo_texture.get_image().get_data(),"Identical albedo")
			_expect(a.material.orm_texture.get_image().get_data()==b.material.orm_texture.get_image().get_data(),"Identical ORM")
			_expect(a.material.normal_texture.get_image().get_data()!=b.material.normal_texture.get_image().get_data(),"Actual revised normals")
			var pom := b.parallax(b.material,1.0,1.0,24,0.0,0.0,0.0)
			_expect(pom!=null and pom.get_shader_parameter("normal_map")==b.material.normal_texture and pom.get_shader_parameter("depth_map")==b.depth,"Same POM shader and matching textures")
			_expect(b.load_candidate(b.revision,right,&"plaster_aged")!=OK and b.material==null and not b.has_microdetail,"Wrong material clears state")
	print("Micro-normal integration: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
