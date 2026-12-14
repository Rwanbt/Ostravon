extends SceneTree
const LOD=preload("res://systems/lighting/cinematic_vegetation_lod.gd")
const Details=preload("res://labs/material_lab/cinematic_landscape_details.gd")
var checks:=0
var failures:=0
func _initialize()->void: _run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	failures+=int(not ok)
	print(("PASS " if ok else "FAIL ")+label)
func _run()->void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var fine:=Details._meadow_mesh(0,true)
	var low:=Details._meadow_mesh(0,false)
	var mat:=StandardMaterial3D.new()
	var transforms:Array[Transform3D]=[Transform3D(Basis.IDENTITY,Vector3.ZERO)]
	var colors:Array[Color]=[Color.WHITE]
	for i in 20:
		Details._instances(stage,"Grass_%d"%i,fine,mat,transforms,colors,low)
	Details._instances(stage,"Grass_Far_0",low,mat,transforms,colors)
	var lod:=LOD.new()
	check(lod.attach(stage) and lod.state().eligible_batches==20,"Only eligible high-detail batches registered")
	var baseline:int=lod.state().reference_triangles
	var node:MultiMeshInstance3D=stage.get_child(0)
	var mm:=node.multimesh
	var bounds:=mm.custom_aabb
	check(bounds.encloses(fine.get_aabb()) and bounds.encloses(low.get_aabb()),"Union bounds enclose both mesh levels")
	check(LOD.triangles(low)<LOD.triangles(fine),"Lower triangle count")
	check(LOD.distance_squared(AABB(Vector3.ZERO,Vector3.ONE),Vector3(3,0.5,0.5))==4.0,"Distance to actual batch extent")
	check(not LOD.wants_reduced(false,40.0*40.0) and LOD.wants_reduced(true,40.0*40.0),"Hysteresis in 32–44m band")
	check(lod.update(Vector3.ZERO)==0 and lod.state().active_triangles==baseline,"Near geometry retained")
	check(lod.tick(0.1,Vector3(100,0,0))==0 and lod.tick(0.1,Vector3(100,0,0))==16,"Update cadence and switch budget")
	check(lod.state().reduced_batches==16 and lod.state().active_triangles<baseline,"Budgeted reduction")
	check(lod.update(Vector3(100,0,0))==4 and lod.state().reduced_batches==20,"Far reduction converges")
	check(node.multimesh==mm and mm.mesh==low and mm.instance_count==1 and mm.custom_aabb==bounds and node.material_override==mat,"Shared buffer identity, bounds and material unchanged")
	check(lod.update(Vector3(40,0,0))==0 and lod.state().reduced_batches==20,"No reverse switch inside band")
	check(lod.update(Vector3.ZERO)==16 and lod.update(Vector3.ZERO)==4 and lod.state().active_triangles==baseline,"Return to fine detail")
	check(lod.update(Vector3(INF,0,0))==0 and lod.tick(-1,Vector3.ZERO)==0,"Invalid inputs inert")
	lod.update(Vector3(100,0,0),100)
	lod.set_enabled(false)
	check(lod.state().reduced_batches==0 and lod.state().active_triangles==baseline and mm.mesh==fine and lod.update(Vector3(100,0,0))==0,"Disable restores exact reference")
	lod.set_enabled(true)
	lod.update(Vector3(100,0,0),100)
	lod.restore()
	check(mm.mesh==fine and lod.state().eligible_batches==0,"Release restores resources")
	stage.free()
	print("Vegetation LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
