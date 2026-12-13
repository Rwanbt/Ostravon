extends SceneTree
## Autonomous CI fixture: flat regions, a periodic ridge, topology and repeatability.
const ADAPTIVE := preload("res://labs/material_lab/adaptive_relief_mesh.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _run() -> void:
	var image := Image.create_empty(1024,1024,false,Image.FORMAT_L8)
	image.fill(Color(0.5,0.5,0.5))
	var builder := ADAPTIVE.new()
	_expect(builder.build(null,0.018)==null,"Reject absent map")
	_expect(builder.build(image,NAN)==null and builder.build(image,0.018,NAN)==null,"Reject nonfinite input")
	_expect(builder.build(image,0.018,0.01)==null,"Reject out-of-contract tolerance")
	var flat := builder.build(image,0.018) as ArrayMesh
	_expect(flat!=null and flat.surface_get_array_index_len(0)==3072,"Flat tile: locked border only")
	if flat==null:
		quit(1)
		return
	# Ridge crosses the periodic tile boundary, with flat regions either side.
	image.fill_rect(Rect2i(0,0,20,1024),Color.BLACK)
	image.fill_rect(Rect2i(1004,0,20,1024),Color.BLACK)
	var mesh := builder.build(image,0.018) as ArrayMesh
	var repeat := builder.build(image,0.018) as ArrayMesh
	_expect(mesh!=null and repeat!=null,"Adaptive ridge construction")
	if mesh==null or repeat==null:
		quit(1)
		return
	var a := mesh.surface_get_arrays(0)
	var b := repeat.surface_get_arrays(0)
	_expect(a[Mesh.ARRAY_VERTEX]==b[Mesh.ARRAY_VERTEX] and a[Mesh.ARRAY_INDEX]==b[Mesh.ARRAY_INDEX],"Same builder repeat is deterministic")
	var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	_expect(indices.size()>3072 and indices.size()<393216,"Refinement localized to ridge")
	var edges := {}
	var valid := true
	var area := 0.0
	for k in range(0,indices.size(),3):
		var ia := indices[k]
		var ib := indices[k+1]
		var ic := indices[k+2]
		var signed_area := (uv[ib]-uv[ia]).cross(uv[ic]-uv[ia])*0.5
		valid = valid and signed_area>0.0
		area += signed_area
		for e: Vector2i in [Vector2i(ia,ib),Vector2i(ib,ic),Vector2i(ic,ia)]:
			var key := Vector2i(mini(e.x,e.y),maxi(e.x,e.y))
			edges[key]=int(edges.get(key,0))+1
	_expect(valid and is_equal_approx(area,1.0),"Positive winding and full unit tile area")
	var border := 0
	var edge_ok := true
	for e: Vector2i in edges:
		var p := uv[e.x]
		var q := uv[e.y]
		var outer := (p.x==q.x and p.x in [0.0,1.0]) or (p.y==q.y and p.y in [0.0,1.0])
		if outer:
			border += 1
			edge_ok = edge_ok and edges[e]==1 and is_equal_approx(p.distance_to(q),1.0/256)
		else:
			edge_ok = edge_ok and edges[e]==2
	_expect(edge_ok and border==1024,"No T-junctions; fixed boundary")
	var border_error := 0.0
	for i in uv.size():
		if uv[i].x in [0.0,1.0] or uv[i].y in [0.0,1.0]:
			border_error = maxf(border_error,absf(vertices[i].y+0.018*HybridReliefPatch.sample_depth(image,uv[i].x,uv[i].y)))
	_expect(border_error<0.000001,"Boundary matches original uniform sampling")
	_expect(mesh.get_aabb().size.y>0.008,"Ridge is actually displaced")
	print("Adaptive mesh: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
