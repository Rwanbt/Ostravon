extends SceneTree
## Deterministic synthetic depth fixture, no local review candidates required.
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
	image.fill(Color(0.25,0.25,0.25))
	image.set_pixel(0,0,Color.WHITE)
	image.set_pixel(1023,0,Color.BLACK)
	image.set_pixel(0,1023,Color.BLACK)
	image.set_pixel(1023,1023,Color.WHITE)
	_expect(is_equal_approx(HybridReliefPatch.sample_depth(image,0.0,0.0),0.5),"Texel-centred periodic bilinear corner")
	_expect(is_equal_approx(HybridReliefPatch.sample_depth(image,1.0,1.0),0.5),"Identical periodic corner")
	_expect(is_equal_approx(HybridReliefPatch.sample_depth(image,-1.0,2.0),0.5),"Signed periodic coordinates")
	_expect(is_equal_approx(HybridReliefPatch.sample_depth(image,0.5/1024,0.5/1024),1.0),"Exact pixel-centre value")
	_expect(HybridReliefPatch.mesh_from_depth(null,0.018,128)==null,"Reject missing image")
	_expect(HybridReliefPatch.mesh_from_depth(image,0.0,128)==null,"Reject invalid relief")
	_expect(HybridReliefPatch.mesh_from_depth(image,0.018,512)==null,"Reject out-of-budget mesh")
	var mesh := HybridReliefPatch.mesh_from_depth(image,0.018,128)
	_expect(mesh!=null,"Synthetic tile builds without local assets")
	if mesh==null:
		quit(1)
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	_expect(vertices.size()==16641 and indices.size()==98304,"Bounded vertex and index counts")
	_expect(uvs[0]==Vector2.ZERO and uvs[-1]==Vector2.ONE,"Exact tile extent in UV")
	_expect(absf(vertices[0].y+0.009)<0.000001,"Metric negative displacement from top datum")
	var seam := 0.0
	for i in 129:
		seam=maxf(seam,absf(vertices[i].y-vertices[128*129+i].y))
		seam=maxf(seam,absf(vertices[i*129].y-vertices[i*129+128].y))
	_expect(seam<0.000001,"Exact periodic boundary heights")
	var a:=vertices[indices[0]]
	var b:=vertices[indices[1]]
	var c:=vertices[indices[2]]
	_expect((b-a).cross(c-a).y<0.0,"Clockwise winding facing positive Y in Godot")
	_expect(mesh.get_aabb().size.y>0.0,"Real geometry bounds differ from a flat plane")
	print("Hybrid mesh: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
