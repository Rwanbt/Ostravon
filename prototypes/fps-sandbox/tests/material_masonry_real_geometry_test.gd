extends SceneTree

const Masonry := preload("res://systems/materials/architecture/masonry_real_geometry.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _run() -> void:
	var material := ORMMaterial3D.new()
	var wall := Masonry.build(4.8,2.4,material)
	_expect(wall != null,"Wall generated")
	if wall == null:
		quit(1)
		return
	_expect(wall.get_child_count()==2 and wall.get_meta("brick_count")==735,"Two combined meshes, running bond half bricks")
	_expect(not material.vertex_color_use_as_albedo,"Input material unchanged")
	var native: BaseMaterial3D = wall.get_child(0).material_override
	_expect(is_equal_approx(native.albedo_color.r,Masonry.TINT_GAIN) and material.albedo_color==Color.WHITE,
		"Native duplicate restores vertex tint gain without mutating input")
	var opening := Rect2(-0.6,0.8,1.2,0.8)
	var cut := Masonry.build(4.8,2.4,material,null,opening)
	var repeat := Masonry.build(4.8,2.4,material)
	_expect(cut != null and cut.get_meta("brick_count")<wall.get_meta("brick_count"),"Opening removes bricks")
	_expect(Masonry.build(4.81,2.4,material)==null,"Reject off-grid width")
	_expect(Masonry.build(4.8,2.4,material,null,Rect2(-0.63,.8,1.2,.8))==null,"Reject off-grid opening")
	_expect(Masonry.build(4.8,2.4,null)==null,"Reject missing material")
	_expect(Masonry.build(24,12,material)==null,"Reject excessive mesh")
	for node: Node3D in [wall,cut]:
		for child: MeshInstance3D in node.get_children():
			_check_mesh(child,opening if node==cut else Rect2())
	var first: MeshInstance3D = wall.get_child(0)
	var again: MeshInstance3D = repeat.get_child(0)
	_expect(first.mesh.surface_get_arrays(0)==again.mesh.surface_get_arrays(0),"Deterministic geometry/UV/color")
	var brick_bounds := first.mesh.get_aabb()
	var mortar_mesh: MeshInstance3D = wall.get_child(1)
	_expect(absf(mortar_mesh.mesh.get_aabb().end.z + 0.006)<0.00001
		and brick_bounds.end.z <= mortar_mesh.mesh.get_aabb().end.z+.00701,"Shallow mortar recess")
	_check_variation(first,735,4.8,2.4)
	_check_aged(material,opening)
	wall.free()
	cut.free()
	repeat.free()
	print("Masonry real geometry: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)

func _check_aged(material: Material,opening: Rect2) -> void:
	var aged := Masonry.build(4.8,2.4,material,null,opening,0.2,17322,true)
	var again := Masonry.build(4.8,2.4,material,null,opening,0.2,17322,true)
	_expect(aged != null and again != null,"Aged profile generated")
	if aged == null or again == null:
		return
	var bricks: MeshInstance3D = aged.get_child(0)
	var repeat: MeshInstance3D = again.get_child(0)
	var arrays := bricks.mesh.surface_get_arrays(0)
	_expect(arrays==repeat.mesh.surface_get_arrays(0),"Aged mesh deterministic")
	_check_mesh(bricks,opening)
	_check_mesh(aged.get_child(1),opening)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var counts: PackedInt32Array = aged.get_meta("aged_triangle_counts")
	var count: int = aged.get_meta("brick_count")
	var chips := 0
	var valid := counts.size()==count
	var offset := 0
	var min_tint := INF
	var max_tint := -INF
	for triangles: int in counts:
		valid = valid and triangles in [28,36,44]
		chips += int(triangles>28)
		var row := floori(uv[offset].y/Masonry.PITCH_Y)
		var stagger := posmod(row,2)*0.1
		var col := floori((uv[offset].x+stagger)/Masonry.PITCH_X)
		var left := col*Masonry.PITCH_X-stagger
		var right := left+Masonry.PITCH_X
		var tint := colors[offset].r*Masonry.TINT_GAIN
		min_tint = minf(min_tint,tint)
		max_tint = maxf(max_tint,tint)
		valid = valid and absf(tint-Masonry.kiln_tint(row,col,17322))<=0.005
		for j: int in range(offset,offset+triangles*3):
			var x := vertices[j].x+2.4
			var v := 2.4-vertices[j].y
			valid=valid and x>=maxf(0.0,left+0.004)-0.00001
			valid=valid and x<=minf(4.8,right-0.004)+0.00001
			valid=valid and v>=row*Masonry.PITCH_Y+0.004-0.00001
			valid=valid and v<=(row+1)*Masonry.PITCH_Y-0.004+0.00001
		offset += triangles*3
	_expect(valid and offset==vertices.size(),"Aged blocks remain inside protected cells; maximum 44 triangles")
	_expect(chips==aged.get_meta("chipped_count") and chips>count*0.08 and chips<count*0.30,
		"Sparse deterministic corner damage")
	var near := 0.0
	var far := 0.0
	for r: int in 20:
		for c: int in 20:
			var t := Masonry.kiln_tint(r,c,17322)
			near += absf(t-Masonry.kiln_tint(r,c+1,17322))
			far += absf(t-Masonry.kiln_tint(r,c+5,17322))
	_expect(min_tint>=0.835 and max_tint<=1.095 and max_tint-min_tint>0.08
		and near<far*0.75,"Bounded kiln color with spatial correlation")
	print("Aged: %d bricks, %d chipped, %d triangles, tint %.4f–%.4f, near/far %.3f" %
		[count,chips,offset/3,min_tint,max_tint,near/far])
	aged.free()
	again.free()

func _check_mesh(child: MeshInstance3D,opening: Rect2) -> void:
	_expect(child.mesh.get_surface_count()==1,"%s single surface" % child.name)
	var a := child.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var tangents: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
	var winding := true
	var finite := tangents.size()==vertices.size()*4
	var hole := true
	var clay := true
	for i: int in range(0,vertices.size(),3):
		var cross := (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i])
		winding = winding and cross.dot(normals[i]) < -0.000000001
		if opening != Rect2():
			var center := (vertices[i]+vertices[i+1]+vertices[i+2])/3.0
			hole = hole and not opening.grow(-.0001).has_point(Vector2(center.x,center.y))
	if opening != Rect2():
		for v: Vector3 in vertices:
			hole = hole and not opening.grow(-.0001).has_point(Vector2(v.x,v.y))
	for v: float in tangents:
		finite = finite and is_finite(v)
	if child.name=="Bricks":
		for p: Vector2 in uv:
			var row := floori(p.y/Masonry.PITCH_Y)
			var local := Vector2(fposmod(p.x+posmod(row,2)*.1,.2)-.1,fposmod(p.y,.08)-.04)
			clay = clay and absf(local.x)<=Masonry.SAFE_HALF_U+.00001 and absf(local.y)<=Masonry.SAFE_HALF_V+.00001
	_expect(winding and finite,"%s clockwise faces and finite tangents" % child.name)
	_expect(hole,"%s clear through opening" % child.name)
	_expect(clay,"%s UVs stay in solid clay cells" % child.name)

func _check_variation(child: MeshInstance3D,count: int,width: float,height: float) -> void:
	var arrays := child.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var block_vertices := 84
	_expect(vertices.size()==count*block_vertices,"Unchanged 28 triangles per brick")
	var edge_min := INF
	var edge_max := -INF
	var bevel_min := INF
	var bevel_max := -INF
	var tint_min := INF
	var tint_max := -INF
	var valid := true
	for i: int in range(0,vertices.size(),block_vertices):
		var row := floori(uv[i].y/Masonry.PITCH_Y)
		var stagger := posmod(row,2)*0.1
		var col := floori((uv[i].x+stagger)/Masonry.PITCH_X)
		var left := col*Masonry.PITCH_X-stagger
		var right := left+Masonry.PITCH_X
		var min_x := INF
		var max_x := -INF
		var min_v := INF
		var max_v := -INF
		var min_front_x := INF
		var max_front_x := -INF
		for j: int in range(i,i+block_vertices):
			var point := vertices[j]
			var x := point.x+width*0.5
			var v := height-point.y
			min_x=minf(min_x,x)
			max_x=maxf(max_x,x)
			min_v=minf(min_v,v)
			max_v=maxf(max_v,v)
			valid=valid and x>=-0.00001 and x<=width+0.00001
			valid=valid and v>=-0.00001 and v<=height+0.00001
			if j<i+6:
				min_front_x=minf(min_front_x,x)
				max_front_x=maxf(max_front_x,x)
				valid=valid and point.z+Masonry.MORTAR_RECESS>=0.00499 and point.z+Masonry.MORTAR_RECESS<=0.00701
			var c := colors[j]
			var tint := c.r*Masonry.TINT_GAIN
			valid=valid and tint>=0.815 and tint<=1.101 and absf(c.r-c.g)<0.0001 and absf(c.r-c.b)<0.0001
			tint_min=minf(tint_min,tint)
			tint_max=maxf(tint_max,tint)
		# Each cell retains at least 4 mm of protected joint on true
		# boundaries. Window / wall cuts can stop at an interior boundary.
		valid=valid and min_x>=maxf(0.0,left+0.004)-0.00001
		valid=valid and max_x<=minf(width,right-0.004)+0.00001
		valid=valid and min_v>=row*Masonry.PITCH_Y+0.004-0.00001
		valid=valid and max_v<=(row+1)*Masonry.PITCH_Y-0.004+0.00001
		edge_min=minf(edge_min,min_v-row*Masonry.PITCH_Y)
		edge_max=maxf(edge_max,min_v-row*Masonry.PITCH_Y)
		bevel_min=minf(bevel_min,min_front_x-min_x)
		bevel_max=maxf(bevel_max,max_x-max_front_x)
	_expect(valid,"5–7 mm front recess, bounded tint, protected cell corridors")
	_expect(edge_max-edge_min>0.003 and bevel_max-bevel_min>0.002,"Independent millimetric edge and bevel variation")
	_expect(tint_min<0.85 and tint_max>1.07,"Visible per-brick tint variation")
	print("Tint range %.4f–%.4f, edge %.4f–%.4f, bevel %.4f–%.4f" % [tint_min,tint_max,edge_min,edge_max,bevel_min,bevel_max])
