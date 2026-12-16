extends SceneTree
const Partition=preload("res://systems/lighting/cinematic_cloud_shadow_overlap.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	failures+=int(not ok)
	print(("PASS " if ok else "FAIL ")+label)
func _initialize()->void:
	var r:=Rect2(0,0,10,10)
	var pieces:=Partition.subtract(r,Rect2(2,3,4,5))
	var area:=0.0
	for p in pieces: area+=p.get_area()
	check(pieces.size()==4 and is_equal_approx(area,80.0),"Rectangle subtraction area")
	check(Partition.subtract(r,Rect2(20,20,1,1))==[r] and Partition.subtract(r,r).is_empty(),"Disjoint and fully covered")
	var positions:Array[Vector3]=[]
	for z in range(-3,4):
		for x in range(-3,4): positions.append(Vector3(x*24.0,10.0+sin(x*1.1)*5.0+cos(z*0.8)*7.0,z*24.0))
	for sun:Vector3 in [Vector3.UP,Vector3(0.7,1,0.3),Vector3(-1,0.25,0.4)]:
		var result:=Partition.partition(positions,32.0,sun)
		check(result.size()==positions.size(),"Bounded partition")
		if result.size()!=positions.size(): continue
		var reduced_area:=0.0
		var originals:Array[Rect2]=[]
		var clipped:Array[Rect2]=[]
		var slope:=Vector2(sun.x,sun.z)/sun.y
		var contained:=true
		for i in positions.size():
			var pos:=positions[i]
			var centre:=Vector2(pos.x,pos.z)-slope*pos.y
			var original:=Rect2(centre-Vector2.ONE*16.0,Vector2.ONE*32.0)
			originals.append(original)
			for piece:Rect2 in result[i]:
				reduced_area+=piece.get_area()
				var world:=Rect2(piece.position+centre,piece.size)
				clipped.append(world)
				contained=contained and original.grow(0.001).encloses(world)
		check(contained and reduced_area<positions.size()*1024.0*0.85,"Area reduced, pieces within original footprint")
		# Dense sample of light-space occupancy; verify the highest covering
		# original caster remains represented, not merely the union.
		var exact:=true
		for z in range(-190,190,2):
			for x in range(-190,190,2):
				var q:=Vector2(x+0.371,z+0.519)
				var top:=-INF
				var top_clipped:=-INF
				for i in positions.size():
					if not originals[i].has_point(q): continue
					top=maxf(top,positions[i].y)
					var local:=q-originals[i].get_center()
					for piece:Rect2 in result[i]:
						if piece.has_point(local): top_clipped=maxf(top_clipped,positions[i].y)
				exact=exact and top==top_clipped
		check(exact,"Highest caster preserved over dense ray-grid sample")
		print("OVERLAP area ratio=",reduced_area/(positions.size()*1024.0))
	check(Partition.partition(positions,32.0,Vector3.DOWN).is_empty() and Partition.partition(positions,0.0,Vector3.UP).is_empty(),"Invalid inputs rejected")
	print("Cloud shadow overlap: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
