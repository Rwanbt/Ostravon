extends SceneTree
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _run() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.6,1.6)
	var flat := plane.get_mesh_arrays()
	var fv: PackedVector3Array = flat[Mesh.ARRAY_VERTEX]
	var ft: PackedFloat32Array = flat[Mesh.ARRAY_TANGENT]
	var fu: PackedVector2Array = flat[Mesh.ARRAY_TEX_UV]
	for i in fv.size():
		_expect(is_equal_approx(fu[i].x,fv[i].x/1.6+0.5) and is_equal_approx(fu[i].y,fv[i].z/1.6+0.5),"PlaneMesh UV frame")
	_expect(ft[0] == 1.0 and ft[3] == 1.0,"Planar tangent frame")
	for id: StringName in [&"brick_red",&"cobble_stone"]:
		var folder := GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
		var revision := ""
		for name: String in GeneratedPlasterPreview.available(folder):
			if name.begins_with("relief_"):
				revision = name
				break
		var review := GeneratedPlasterPreview.new()
		_expect(not revision.is_empty() and review.load_candidate(revision,folder,id) == OK,"Validated candidate")
		if review.relief_depth_image == null:
			quit(1)
			return
		var relief_m: float = GeneratedPlasterPreview.STRUCTURED[str(id)][3]
		_expect(HybridReliefPatch.mesh_from_depth(review.relief_depth_image,relief_m,512) == null,"Bounded mesh size")
		_expect(HybridReliefPatch.mesh_from_depth(review.relief_depth_image,NAN,128) == null,"Reject invalid relief")
		for count: int in [128,256]:
			var patch := HybridReliefPatch.build(review,count)
			_expect(patch != null,"Hybrid patch builds")
			if patch == null:
				quit(1)
				return
			root.add_child(patch)
			var a := patch.geometry_node.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var tangents: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var stride: int = count+1
			_expect(vertices.size() == stride*stride and indices.size() == count*count*6,"Exact mesh budget")
			var error := 0.0
			for i in stride:
				error = maxf(error,absf(vertices[i].y-vertices[count*stride+i].y))
				error = maxf(error,absf(vertices[i*stride].y-vertices[i*stride+count].y))
			_expect(error < 1e-6,"Periodic borders")
			_expect(normals[0].distance_to(Vector3.UP) < 0.00003 and is_equal_approx(tangents[0],1.0) and is_equal_approx(tangents[3],1.0),"Planar normal map frame")
			_expect(uv[0] == Vector2.ZERO and uv[-1] == Vector2.ONE,"Exact tile UVs")
			var bounds := patch.geometry_node.mesh.get_aabb()
			_expect(bounds.size.y > 0.003 and bounds.position.y >= -relief_m-1e-6 and bounds.end.y <= 1e-6,"Actual bounded vertex displacement")
			_expect(patch.native_material.uv1_scale.is_equal_approx(Vector3.ONE) and patch.parallax_material.get_shader_parameter("depth_map")==review.depth,"Matched map scale and depth")
			patch.update_distance(1.0)
			_expect(patch.geometry_node.visible and not patch.flat_node.visible and patch.triangle_count()==2*count*count,"Near: geometry only")
			patch.update_distance(1.6)
			_expect(patch.current_detail == HybridReliefPatch.Detail.GEOMETRY,"Near hysteresis")
			patch.update_distance(2.0)
			_expect(not patch.geometry_node.visible and patch.flat_node.visible and patch.flat_node.material_override==patch.parallax_material,"Mid: POM only")
			patch.update_distance(1.6)
			_expect(patch.current_detail == HybridReliefPatch.Detail.PARALLAX,"Return hysteresis")
			patch.update_distance(13.0)
			_expect(patch.current_detail == HybridReliefPatch.Detail.NORMAL and patch.flat_node.material_override==patch.native_material and patch.triangle_count()==2,"Far: normal map only")
			patch.update_distance(12.0)
			_expect(patch.current_detail == HybridReliefPatch.Detail.NORMAL,"Far hysteresis")
			patch.update_distance(11.0)
			_expect(patch.current_detail == HybridReliefPatch.Detail.PARALLAX,"Return to POM")
			patch.update_distance(NAN)
			_expect(patch.current_detail == HybridReliefPatch.Detail.PARALLAX,"Invalid distance ignored")
			var sum_squared := 0.0
			var max_error := 0.0
			var samples := 0
			for sy in 512:
				for sx in 512:
					var u := (float(sx)+0.5)/512.0
					var v := (float(sy)+0.5)/512.0
					var gx := u*count
					var gy := v*count
					var x := floori(gx)
					var y := floori(gy)
					var fx := gx-x
					var fy := gy-y
					var index := y*stride+x
					var z: float
					if fx+fy <= 1.0:
						z = vertices[index].y*(1.0-fx-fy)+vertices[index+1].y*fx+vertices[index+stride].y*fy
					else:
						z = vertices[index+1].y*(1.0-fy)+vertices[index+stride].y*(1.0-fx)+vertices[index+stride+1].y*(fx+fy-1.0)
					var delta := absf(z+HybridReliefPatch.sample_depth(review.relief_depth_image,u,v)*relief_m)
					sum_squared += delta*delta
					max_error = maxf(max_error,delta)
					samples += 1
			print("ERROR_METRIC ",id," ",count," rms_mm=",sqrt(sum_squared/samples)*1000.0," max_mm=",max_error*1000.0)
			print("METRIC ",id," ",count," vertices=",vertices.size()," triangles=",indices.size()/3," height_range_mm=",bounds.size.y*1000)
			patch.free()
	print("Hybrid relief: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
