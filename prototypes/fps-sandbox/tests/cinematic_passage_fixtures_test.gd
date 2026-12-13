extends SceneTree
const Fixtures=preload("res://systems/lighting/cinematic_passage_fixtures.gd")
const Bounce=preload("res://systems/lighting/cinematic_local_bounce.gd")
var checks:=0
var failures:=0
func _initialize()->void: _run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _run()->void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var f:=Fixtures.new()
	check(not f.start(stage,true) and stage.get_child_count()==0,"Missing fixtures rejected atomically")
	var lamps:Array[OmniLight3D]=[]
	for x in [-2.035,2.035]:
		var lamp:=OmniLight3D.new()
		lamp.position=Vector3(x,3.45,0)
		lamp.light_energy=0.4
		stage.add_child(lamp)
		lamps.append(lamp)
	check(not f.start(stage,false),"Reduced renderer rejected")
	check(f.start(stage,true) and not f.start(stage,true),"Exclusive attachment")
	check(f._group.get_child_count()==4 and is_equal_approx(lamps[0].light_energy,0.12),"Four segments and retained spill")
	var valid:=true
	for light:SpotLight3D in f._group.get_children():
		valid=valid and light.shadow_enabled and light.global_basis.z.is_equal_approx(Vector3.UP) and (light.shadow_caster_mask&(1<<19))==0
	check(valid,"Downlights with native shadows and cloud exclusion")
	f.restore()
	check(not f.active() and stage.get_child_count()==2 and is_equal_approx(lamps[0].light_energy,0.4) and is_equal_approx(lamps[1].light_energy,0.4),"Exact restoration")
	var boxes:Array[AABB]=[]
	check(Bounce.sky_visibility(Vector3.ZERO,boxes)==1.0,"Open sky")
	boxes.append(AABB(Vector3(-100,1,-100),Vector3(200,1,200)))
	check(Bounce.sky_visibility(Vector3.ZERO,boxes)==0.0,"Fully covered sky")
	boxes=[AABB(Vector3(-2,1,-2),Vector3(4,1,4))]
	var partial:=Bounce.sky_visibility(Vector3.ZERO,boxes)
	check(partial>0.0 and partial<1.0,"Partial sky view")
	stage.free()
	print("Passage fixtures: %d passed, %d failed." % [checks - failures, failures])
	quit(0 if failures==0 else 1)
