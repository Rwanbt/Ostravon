extends SceneTree
const FIELD := preload("res://labs/material_lab/relief_budget_field.gd")
const CACHE := preload("res://labs/material_lab/relief_mesh_cache.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _load(id: StringName) -> GeneratedPlasterPreview:
	var root_path := GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
	for name: String in GeneratedPlasterPreview.available(root_path):
		if name.begins_with("relief_"):
			var result := GeneratedPlasterPreview.new()
			if result.load_candidate(name,root_path,id)==OK:
				return result
	return null

func _run() -> void:
	var stone := _load(&"cobble_stone")
	var brick := _load(&"brick_red")
	if stone==null or brick==null:
		quit(1)
		return
	var field := FIELD.new()
	root.add_child(field)
	_expect(not field.configure(stone,9),"Reject unbounded field")
	_expect(field.configure(stone,6,0,300000),"36 tiles configured")
	_expect(field.cache.stats()["builds"]==1 and field.cache.stats()["leases"]==0,"One mesh precomputed; idle lease")
	var peak := 0
	var peak_active := 0
	var valid := true
	var detached := true
	var shared := true
	var continuous_border := true
	var max_border_error := 0.0
	var count := 0
	for i in 121:
		var camera := Vector3(-5.0+10.0*i/120.0,1.0,0.23*sin(i*0.1))
		field.update_camera(camera,0.016)
		peak=maxi(peak,field.submitted_triangles)
		peak_active=maxi(peak_active,field.active_count)
		valid=valid and field.submitted_triangles<=field.budget
		var recomputed:=0
		for patch: HybridReliefPatch in field.patches:
			recomputed+=patch.triangle_count()
			if patch.geometry_node.visible:
				shared=shared and patch.geometry_node.mesh==field.active_mesh
			else:
				detached=detached and patch.geometry_node.mesh==null
			shared=shared and patch.progressive_material==field.patches[0].progressive_material
		valid=valid and recomputed==field.submitted_triangles
		var far: float=field.far_radius
		for y in 6:
			for x in 5:
				var a: HybridReliefPatch=field.patches[y*6+x]
				var b: HybridReliefPatch=field.patches[y*6+x+1]
				for j in 17:
					var z: float=(j/16.0-0.5)*1.6
					var p:=a.to_global(Vector3(0.8,0,z))
					var q:=b.to_global(Vector3(-0.8,0,z))
					var wa:=0.0
					var wb:=0.0
					if far>0.0001:
						wa=1.0-smoothstep(far*1.4/2.2,far,p.distance_to(camera))
						wb=1.0-smoothstep(far*1.4/2.2,far,q.distance_to(camera))
					max_border_error=maxf(max_border_error,absf(wa-wb)*0.018)
					continuous_border=continuous_border and (a.geometry_node.visible or wa<0.000001) and (b.geometry_node.visible or wb<0.000001)
					count+=1
	_expect(valid,"Hard triangle cap throughout camera traversal")
	_expect(peak_active>0 and shared,"Admitted tiles share one actual mesh and shader")
	_expect(detached,"Flat tiles release their geometry references")
	_expect(continuous_border and max_border_error<0.000001,"Common morph field matches shared borders")
	_expect(field.cache.stats()["builds"]==1,"No duplicate mesh builds during traversal")
	print("METRIC ",JSON.stringify({"samples":121,"border_samples":count,"max_border_error_m":max_border_error,"tiles":36,"budget":field.budget,"peak_triangles":peak,"peak_active":peak_active,"mesh_triangles":field.mesh_triangles,"cache":field.cache.stats()}))
	field.set_budget(72)
	_expect(field.submitted_triangles==72 and field.active_count==0 and field.active_mesh==null,"Immediate hard budget decrease")
	_expect(field.cache.stats()["leases"]==0,"No active lease at flat-only budget")
	field.set_budget(300000)
	field.update_camera(Vector3.UP,0.25)
	_expect(field.active_count==0 and field.submitted_triangles==72,"Symmetric four-way tie respects three-slot limit")
	for i in 3:
		field.update_camera(Vector3(0.35,1.0,0.2),0.25)
	_expect(field.active_count>0 and field.cache.stats()["builds"]==1,"Warm cache reused after budget increase")
	field.update_camera(Vector3(100,100,100),0.016)
	_expect(field.active_count==0 and field.cache.stats()["leases"]==0,"Distant field releases lease")
	field.cache.trim_idle()
	_expect(field.cache.stats()["entries"]==0 and field.cache.accounted_bytes()==0,"Idle trim drops cache ownership")
	for i in 3:
		field.update_camera(Vector3(0.35,1.0,0.2),0.25)
	_expect(field.cache.stats()["builds"]==2,"Re-entry rebuild only after eviction")
	field.clear_field()
	_expect(field.patches.is_empty() and field.cache.stats()["leases"]==0,"Clear detaches all field references")
	var cache := CACHE.new()
	var a := cache.acquire(stone,0)
	var b := cache.acquire(brick,0)
	_expect(a!=null and b!=null and cache.stats()["entries"]==2,"Two independent revision entries")
	_expect(cache.acquire(stone,256)==null,"No eviction of leased entries")
	cache.release(cache.key_for(stone,0))
	var c := cache.acquire(stone,256)
	_expect(c!=null and cache.stats()["evictions"]==1 and cache.stats()["entries"]==2,"Idle LRU eviction")
	_expect(cache.accounted_bytes()<=CACHE.MAX_BYTES,"Accounted payload cap")
	cache.release(cache.key_for(brick,0))
	cache.release(cache.key_for(stone,256))
	cache.trim_idle()
	_expect(cache.stats()["entries"]==0,"Cache cleanup")
	field.free()
	print("Relief budget: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
