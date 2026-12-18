extends SceneTree
const LOD=preload("res://systems/lighting/cinematic_vegetation_shadow_lod.gd")
const Details=preload("res://labs/material_lab/cinematic_landscape_details.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	failures+=int(not ok)
	print(("PASS " if ok else "FAIL ")+label)
func _initialize()->void: _run.call_deferred()
func _run()->void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var fine:=Details._meadow_mesh(0,true)
	var low:=Details._meadow_mesh(0,false)
	var mat:=StandardMaterial3D.new()
	var colors:Array[Color]=[Color.WHITE]
	for i in [0,80,100,120]:
		var transforms:Array[Transform3D]=[Transform3D(Basis.IDENTITY,Vector3(i,0,0))]
		Details._instances(stage,"Grass_%d"%i,fine,mat,transforms,colors,low,i!=100)
	var near:MultiMeshInstance3D=stage.get_child(0)
	var far:MultiMeshInstance3D=stage.get_child(1)
	var shrub:MultiMeshInstance3D=stage.get_child(2)
	var off:MultiMeshInstance3D=stage.get_child(3)
	far.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	off.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lod:=LOD.new()
	check(lod.attach(stage) and lod.state().eligible_batches==2,"Only marked small grass with original shadows")
	check(lod.update(Vector3.ZERO,Vector3.UP)==0 and not lod.state().enabled,"Disabled reference unchanged")
	lod.set_enabled(true)
	check(lod.update(Vector3.ZERO,Vector3.UP)==1,"Only distant batch reduced")
	check(near.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON and shrub.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON and far.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Near grass and shrubs retained")
	check(far.visible and far.multimesh.mesh==fine and far.material_override==mat,"Visible geometry unchanged")
	check(lod.update(Vector3(20,0,0),Vector3.UP)==0,"Hysteresis retains distant reduction")
	check(lod.update(Vector3(30,0,0),Vector3.UP)==1 and far.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED,"Promotion restores original shadow mode")
	lod.update(Vector3.ZERO,Vector3.UP)
	check(lod.tick(0.01,Vector3.ZERO,Vector3(1,0.2,0).normalized())==1,"Low sun restores immediately")
	check(lod.tick(0.1,Vector3.ZERO,Vector3.UP)==0 and lod.tick(0.1,Vector3.ZERO,Vector3.UP)==1,"Bounded update cadence")
	check(lod.update(Vector3.INF,Vector3.UP)==0,"Invalid camera inert")
	lod.set_enabled(false)
	check(far.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED and off.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Exact original modes restored")
	var steep:=AABB(Vector3(75,0,0),Vector3(1,20,1))
	check(not LOD.wants_reduced(false,steep,Vector3.ZERO,Vector3(1,0.5,0).normalized()),"Conservative height margin")
	lod.restore()
	check(lod.state().eligible_batches==0,"Release clears entries")
	stage.free()
	print("Vegetation shadow LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
