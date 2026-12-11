extends SceneTree
## Real candidate and actual meshes: compatible adaptive/256 border,
## full geometry->flat endpoint and no shared material mutation.
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,message: String) -> void:
	checks+=1
	failed+=int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _edge(patch: HybridReliefPatch,right: bool) -> Dictionary:
	var a := patch.geometry_node.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var result := {}
	for i in uv.size():
		if uv[i].x==(1.0 if right else 0.0):
			result[roundi(uv[i].y*256)]=vertices[i]
	return result

func _run() -> void:
	for id: StringName in [&"brick_red",&"cobble_stone"]:
		var folder:=GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
		var revision:=""
		for name: String in GeneratedPlasterPreview.available(folder):
			if name.begins_with("relief_"):
				revision=name
				break
		var review:=GeneratedPlasterPreview.new()
		if revision.is_empty() or review.load_candidate(revision,folder,id)!=OK:
			quit(1)
			return
		var a:=HybridReliefPatch.build(review,256)
		var b:=HybridReliefPatch.build(review,0)
		if a==null or b==null:
			quit(1)
			return
		root.add_child(a)
		root.add_child(b)
		b.position.x=1.6
		var left_edge:=_edge(a,true)
		var right_edge:=_edge(b,false)
		_expect(left_edge.size()==257 and right_edge.size()==257,"Matching complete boundary")
		var error:=0.0
		var flat_error:=0.0
		var mixed_seen:=false
		for cam: Vector3 in [Vector3(0,1,0),Vector3(0.8,1.8,0),Vector3(0.8,2.2,0),Vector3(3.0,1.3,0)]:
			a.update_progressive(cam)
			b.update_progressive(cam)
			mixed_seen=mixed_seen or a.geometry_node.visible!=b.geometry_node.visible
			for i in 257:
				var p: Vector3=left_edge[i]
				var q: Vector3=right_edge[i]
				var wp:=a.to_global(Vector3(p.x,0,p.z))
				var wq:=b.to_global(Vector3(q.x,0,q.z))
				p.y*=HybridReliefPatch.morph_weight(wp.distance_to(cam))
				q.y*=HybridReliefPatch.morph_weight(wq.distance_to(cam))
				error=maxf(error,a.to_global(p).distance_to(b.to_global(q)))
				if not a.geometry_node.visible:
					flat_error=maxf(flat_error,absf(p.y))
				if not b.geometry_node.visible:
					flat_error=maxf(flat_error,absf(q.y))
		_expect(mixed_seen and error<0.000001 and flat_error<0.000001,"Adjacent morphed boundary matches even when one tile is flat")
		_expect(a.progressive_material!=b.progressive_material,"Independent camera parameters")
		a.update_progressive(Vector3(0,2.199,0))
		_expect(a.geometry_node.visible and not a.flat_node.visible,"Mesh retained until complete flatten")
		a.update_progressive(Vector3(0,2.2,0))
		_expect(not a.geometry_node.visible and a.flat_node.visible and a.triangle_count()==2,"Exactly flat topology replacement")
		_expect(a.flat_node.material_override==a.progressive_material and a.geometry_node.material_override==a.progressive_material,"Same shader on both representations")
		_expect(a.parallax_material.shader==MaterialVisuals.PARALLAX_SHADER,"Original POM unmodified")
		a.update_progressive(Vector3(0,13,0))
		_expect(a.current_detail==HybridReliefPatch.Detail.NORMAL and a.triangle_count()==2,"Far state, same progressive shader")
		a.update_progressive(Vector3(NAN,0,0))
		_expect(a.current_detail==HybridReliefPatch.Detail.NORMAL,"Invalid camera ignored")
		a.set_detail(HybridReliefPatch.Detail.GEOMETRY)
		_expect(not a.progressive_active and a.geometry_node.material_override==a.native_material,"Forced mode restores native")
		print("SEAM ",id," max_world_error_m=",error," flat_edge_error_m=",flat_error)
		a.free()
		b.free()
	print("Progressive integration: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
