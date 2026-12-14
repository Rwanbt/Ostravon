extends SceneTree
const Details=preload("res://labs/material_lab/cinematic_landscape_details.gd")
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const Vegetation=preload("res://systems/lighting/cinematic_vegetation.gd")
var checks:=0
var failures:=0
var signatures:Dictionary={}
var repeated:Dictionary={}
var grounded:=true
var clear:=true
var samples:=0
var max_error:=0.0
var validated_meshes:Dictionary={}
var geometry_valid:=true
var uv_valid:=true
var far_samples:=0
var wood_vertices:=[0,0]
func inspect(label:String,transforms:Array[Transform3D],colors:Array[Color],mesh:ArrayMesh,repeat:bool)->void:
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([transforms,colors,mesh.surface_get_arrays(0)]))
	if repeat:
		repeated[label]=digest.finish().hex_encode()
		return
	signatures[label]=digest.finish().hex_encode()
	if not label.begins_with("Grass_"): return
	if not validated_meshes.has(mesh):
		validated_meshes[mesh]=true
		var arrays:=mesh.surface_get_arrays(0)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var optics:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
		uv_valid=uv_valid and optics.size()==vertices.size()
		for k in optics.size():
			var o:=optics[k]
			uv_valid=uv_valid and o.is_finite() and o.x>=0 and o.x<=1 and o.y>=0 and o.y<=1 and (uv[k].y<0 if o==Vector2.ZERO else uv[k].y>=0)
			if o.x==0 and o.y>=0.5:
				wood_vertices[1 if o.y>=0.75 else 0]+=1
				uv_valid=uv_valid and o.y in [0.5,1.0]
		uv_valid=uv_valid and uv.size()==vertices.size()
		for coordinate in uv:
			uv_valid=uv_valid and coordinate.is_finite() and (coordinate==Vector2(-1,-1) or (coordinate.x>=0 and coordinate.x<=1 and coordinate.y>=0 and coordinate.y<=1))
		geometry_valid=geometry_valid and vertices.size()==normals.size() and vertices.size()%3==0
		for i in range(0,vertices.size(),3):
			geometry_valid=geometry_valid and (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).length_squared()>1.0e-18
			for j in range(i,i+3):
				geometry_valid=geometry_valid and vertices[j].is_finite() and normals[j].is_finite() and normals[j].length_squared()>0.9

	for i in range(0,transforms.size(),13):
		var p:=transforms[i].origin
		var error:=absf(p.y+0.025-Terrain.surface_height_at(p.x,p.z))
		max_error=maxf(max_error,error)
		grounded=grounded and error<0.0002
		clear=clear and (absf(p.x)>10.0 or absf(p.z)>13.0)
		samples+=1
		if label.begins_with("Grass_Far_"):
			far_samples+=1
			clear=clear and (p.x < -104 or p.x > 104 or p.z < -120 or p.z > 72)
func _initialize()->void: _run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	failures+=int(not ok)
	print(("PASS " if ok else "FAIL ")+label)
func _run()->void:
	var a:=Node3D.new()
	var b:=Node3D.new()
	var rock:=ORMMaterial3D.new()
	var started:=Time.get_ticks_msec()
	var success:=Details.populate(a,rock,inspect.bind(false))
	var elapsed:=Time.get_ticks_msec()-started
	check(success,"Bounded procedural dressing")
	check(Details.populate(b,rock,inspect.bind(true)),"Second deterministic dressing")
	var counts:Array=a.get_meta("species_counts")
	var grass_count:int=a.get_meta("grass_count")
	check(counts.size()==4 and counts.min()>0 and grass_count>=20000,"Four vegetation morphologies and dense cover")
	var exact:=a.get_child_count()==b.get_child_count() and signatures==repeated and signatures.size()==a.get_child_count()
	var mesh_valid:=true
	var material:Material
	for j in a.get_child_count():
		var node:MultiMeshInstance3D=a.get_child(j)
		var other:MultiMeshInstance3D=b.get_child(j)
		exact=exact and node.name==other.name and node.multimesh.instance_count==other.multimesh.instance_count
		if not String(node.name).begins_with("Grass_"): continue
		if material==null: material=node.material_override
		mesh_valid=mesh_valid and material==node.material_override
	check(exact,"Deterministic source geometry, colors and transforms before GPU upload")
	var field:Image=a.get_meta("litter_field")
	var field2:Image=b.get_meta("litter_field")
	var sources:Vector2i=a.get_meta("litter_sources")
	check(field.get_size()==Vector2i(512,512) and field.has_mipmaps() and field.get_data()==field2.get_data(),"Deterministic mipmapped actual-source litter map")
	check(sources.x>=43431 and sources.x<=grass_count and sources.y==649,"Litter map derived from actual placed sources")
	var clear_field:=true
	for y in range(243,269):
		for x in range(246,266):
			var pixel:=field.get_pixel(x,y)
			clear_field=clear_field and pixel.r==0.0 and pixel.g==0.0
	check(clear_field,"No litter on walking pad")
	var covered:=0
	for y in range(0,512,4):
		for x in range(0,512,4):
			var pixel:=field.get_pixel(x,y)
			covered+=int(pixel.r>0.1 or pixel.g>0.1)
	check(covered>500 and covered<12000,"Bounded spatial litter cover")
	print("LITTER sources=",sources," sampled_covered=",covered)
	check(grounded and clear,"Ground contact and clear pad")
	check(mesh_valid,"One shared weather-compatible vegetation material")
	check(a.get_meta("grass_triangles")<=Details.GRASS_TRIANGLE_LIMIT,"Bounded full geometry")
	check(geometry_valid and validated_meshes.size()==9,"Nine finite nondegenerate plant meshes")
	check(uv_valid,"Finite leaf, woody branch UVs and stem sentinel")
	check(wood_vertices.min()>0,"Living bark and exposed dry twig geometry")
	check(a.get_meta("near_grass_count")==43431 and a.get_meta("far_count")>=1000 and a.get_meta("far_count")<=Details.FAR_LIMIT and far_samples>100,"Preserved near cover and bounded distant colonies")
	check(Details.uses_refined_dressing("forward_plus") and not Details.uses_refined_dressing("mobile") and not Details.uses_refined_dressing("gl_compatibility"),"Reduced backends retain legacy dressing")
	var adapter:=Vegetation.new()
	check(adapter.attach(a) and adapter.state().instances==grass_count,"All species attached to weather adapter")
	adapter.configure(true,false,0.8,Vector2.ZERO,0.0,0.0,true)
	adapter.publish(null,0.0)
	var botanical:ShaderMaterial=adapter._published[0]
	var texture:Texture2D=botanical.get_shader_parameter("botanical_data")
	check(texture!=null and texture.get_size()==Vector2(1024,512) and botanical.get_shader_parameter("vegetation_botanical")==1.0,"Shared botanical data atlas enabled")
	check(botanical.get_shader_parameter("vegetation_wood")==1.0,"Wood detail enabled")
	var image:Image=texture.get_image() if texture!=null else null
	var distinct:Dictionary={}
	if image!=null and not image.is_empty():
		for family in 4:
			var tile:=image.get_region(Rect2i(family*256,0,256,512))
			distinct[hash(tile.get_data())]=true
	check(image!=null and image.has_mipmaps() and distinct.size()==4,"Distinct four mipmapped atlas tiles")
	adapter.configure(false,false,0.0,Vector2.ZERO,0.0,0.0,true)
	adapter.publish(null,0.0)
	check(botanical.get_shader_parameter("vegetation_botanical")==0.0,"Botanical detail reversible")
	check(botanical.get_shader_parameter("vegetation_wood")==0.0,"Wood detail reversible")
	adapter.restore()
	print("DRESSING counts=",counts," grass=",grass_count," rocks=",a.get_meta("rock_count")," batches=",a.get_child_count()," triangles=",a.get_meta("grass_triangles")," build_ms=",elapsed," far=",a.get_meta("far_count")," far_triangles=",a.get_meta("far_triangles")," wood_vertices=",wood_vertices," samples=",samples," max_error=",max_error)
	a.free()
	b.free()
	print("Landscape dressing: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
