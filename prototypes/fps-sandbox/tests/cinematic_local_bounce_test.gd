extends SceneTree
const Bounce=preload("res://systems/lighting/cinematic_local_bounce.gd")
var checks:=0
var failures:=0
func _initialize()->void:
	_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _run()->void:
	var boxes:Array[AABB]=[AABB(Vector3(-2,2,-2),Vector3(4,0.2,4))]
	check(Bounce.visibility(Vector3.ZERO,Vector3.UP,boxes)==0.0,"Roof occludes direct sun")
	check(Bounce.visibility(Vector3(4,0,0),Vector3.UP,boxes)==1.0,"Uncovered patch")
	check(Bounce.visibility(Vector3.ZERO,Vector3.DOWN,boxes)==0.0,"Below horizon")
	var a:=Bounce.response(Color(1,0.9,0.7),Color(0.7,0.8,1),Color(0.6,0.5,0.4),1.8,0.65,0.6,1,1,0.7)
	var b:=Bounce.response(Color(1,0.9,0.7),Color(0.7,0.8,1),Color(0.6,0.5,0.4),1.8,0.65,0.6,0,1,0.7)
	var c:=Bounce.response(Color(1,0.9,0.7),Color(0.7,0.8,1),Color(0.6,0.5,0.4),1.8,0.65,0.6,1,0.15,0.7)
	check(a.energy>c.energy and c.energy>b.energy and b.energy>0.0,"Bounded direct and diffuse response")
	check(a.color.r>a.color.b and a.energy<=0.52,"Warm surface reflection and energy cap")
	var stage:=Node3D.new()
	root.add_child(stage)
	var sun:=DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees=Vector3(-37,-42,0)
	var env:=Environment.new()
	var bounce:=Bounce.new()
	check(not bounce.start(stage,false),"Mobile rejection")
	check(bounce.start(stage,true) and not bounce.start(stage,true),"Exclusive attachment")
	bounce.tick(0.1,sun,env,null)
	check(bounce.state().lights==3 and bounce.state().patches.size()==3,"Three sampled patches")
	var bounded:=true
	for light in bounce._lights:
		bounded=bounded and light.light_energy>=0.0 and light.light_energy<=0.52 and light.light_specular==0.0 and light.shadow_enabled and (light.shadow_caster_mask&(1<<19))==0
	check(bounded,"Diffuse-only lights with geometry shadows")
	check(sun.rotation_degrees.is_equal_approx(Vector3(-37,-42,0)),"Sun untouched")
	bounce.restore()
	check(not bounce.active() and stage.get_child_count()==0,"Exact local removal")
	check(bounce.start(stage,true),"Reattach")
	bounce.restore()
	stage.free()
	sun.free()
	print("LOCAL BOUNCE "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)
