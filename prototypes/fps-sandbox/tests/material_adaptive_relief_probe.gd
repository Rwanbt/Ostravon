extends SceneTree
const ADAPTIVE := preload("res://labs/material_lab/adaptive_relief_mesh.gd")
const SAMPLES := 512
var failed := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _metrics(mesh: ArrayMesh,image: Image,relief: float) -> Dictionary:
	var a := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var edges := {}
	var raster := PackedFloat32Array()
	raster.resize(SAMPLES*SAMPLES)
	raster.fill(NAN)
	var overlap_error := 0.0
	var invalid := 0
	for k in range(0,indices.size(),3):
		var ia := indices[k]
		var ib := indices[k+1]
		var ic := indices[k+2]
		for pair: Vector2i in [Vector2i(ia,ib),Vector2i(ib,ic),Vector2i(ic,ia)]:
			var key := Vector2i(mini(pair.x,pair.y),maxi(pair.x,pair.y))
			edges[key] = int(edges.get(key,0))+1
		var p := uvs[ia]*SAMPLES
		var q := uvs[ib]*SAMPLES
		var r := uvs[ic]*SAMPLES
		var det := (q-p).cross(r-p)
		if det <= 0.0:
			invalid += 1
			continue
		for y in range(maxi(0,ceili(minf(p.y,minf(q.y,r.y))-0.5)),mini(SAMPLES-1,floori(maxf(p.y,maxf(q.y,r.y))-0.5))+1):
			for x in range(maxi(0,ceili(minf(p.x,minf(q.x,r.x))-0.5)),mini(SAMPLES-1,floori(maxf(p.x,maxf(q.x,r.x))-0.5))+1):
				var s := Vector2(x+0.5,y+0.5)-p
				var b := s.cross(r-p)/det
				var c := (q-p).cross(s)/det
				var t := 1.0-b-c
				if minf(t,minf(b,c)) < -0.000001:
					continue
				var h := vertices[ia].y*t+vertices[ib].y*b+vertices[ic].y*c
				var index := y*SAMPLES+x
				if is_finite(raster[index]):
					overlap_error = maxf(overlap_error,absf(raster[index]-h))
				raster[index] = h
	var boundary := 0
	for edge: Vector2i in edges:
		var p := uvs[edge.x]
		var q := uvs[edge.y]
		var outer := (p.x==q.x and p.x in [0.0,1.0]) or (p.y==q.y and p.y in [0.0,1.0])
		if outer:
			boundary += 1
			if edges[edge]!=1 or not is_equal_approx(p.distance_to(q),1.0/256.0):
				invalid += 1
		elif edges[edge]!=2:
			invalid += 1
	var sum_sq := 0.0
	var maximum := 0.0
	var missing := 0
	for y in SAMPLES:
		for x in SAMPLES:
			var h := raster[y*SAMPLES+x]
			if not is_finite(h):
				missing += 1
				continue
			var target := -relief*HybridReliefPatch.sample_depth(image,(x+0.5)/SAMPLES,(y+0.5)/SAMPLES)
			var error := absf(h-target)
			sum_sq += error*error
			maximum = maxf(maximum,error)
	return {"triangles":indices.size()/3,"vertices":vertices.size(),"rms_mm":sqrt(sum_sq/maxi(1,SAMPLES*SAMPLES-missing))*1000,
		"max_mm":maximum*1000,"missing":missing,"bad_edges_or_winding":invalid,"boundary_edges":boundary,"overlap_error_m":overlap_error}

func _run() -> void:
	for id: StringName in [&"brick_red",&"cobble_stone"]:
		var folder := GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
		var revision := ""
		for name: String in GeneratedPlasterPreview.available(folder):
			if name.begins_with("relief_"):
				revision = name
				break
		var review := GeneratedPlasterPreview.new()
		if revision.is_empty() or review.load_candidate(revision,folder,id)!=OK:
			push_error("Missing verified relief study")
			quit(1)
			return
		var image := review.relief_depth_image
		var relief: float = GeneratedPlasterPreview.STRUCTURED[str(id)][3]
		for tolerance: float in [0.0003,0.0006,0.0012]:
			var start := Time.get_ticks_msec()
			var mesh := ADAPTIVE.new().build(image,relief,tolerance) as ArrayMesh
			if mesh == null:
				_expect(false,"Adaptive construction")
				continue
			var elapsed := Time.get_ticks_msec()-start
			var m := _metrics(mesh,image,relief)
			m["id"] = id
			m["tolerance_mm"] = tolerance*1000
			m["build_ms"] = elapsed
			print("METRIC ",JSON.stringify(m))
			_expect(m["missing"]==0 and m["bad_edges_or_winding"]==0 and m["boundary_edges"]==1024 and m["overlap_error_m"]<0.000001,"Watertight interior and full periodic boundary")
			_expect(m["triangles"]<131072,"Reduction against uniform 256")
	var image := Image.create_empty(1024,1024,false,Image.FORMAT_L8)
	image.fill(Color(0.5,0.5,0.5))
	var mesh := ADAPTIVE.new().build(image,0.018) as ArrayMesh
	_expect(mesh!=null and mesh.surface_get_array_index_len(0)==3072,"Flat tile collapses to locked boundary fan")
	print("Adaptive relief: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
