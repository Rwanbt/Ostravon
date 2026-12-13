extends SceneTree
const Batch=preload("res://systems/lighting/cinematic_instance_batch.gd")
const Rain=preload("res://systems/lighting/cinematic_rain.gd")
const Splash=preload("res://systems/lighting/cinematic_splash.gd")
var checks:=0
var failures:=0
func _initialize()->void: _run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _run()->void:
	var rain:=Rain.new()
	var splash:=Splash.new()
	var parent:=Node3D.new()
	root.add_child(parent)
	check(rain.start(parent) and splash.start(parent),"Attach")
	check(rain.state().capacity==0 and splash.state().capacity==0,"No startup buffers")
	check(rain.configure(true,0.25,2048,Vector2.ZERO,7.0,0.55,true),"Low budget")
	var mm:MultiMesh=rain._node.multimesh
	check(mm.instance_count==2048 and mm.visible_instance_count==512,"Low capacity and density")
	# Do not read back the rendering buffer in headless Dummy; CPU count is valid.
	check(rain.configure(true,0.8,2048,Vector2.ZERO,7.0,0.55,true) and rain._node.multimesh==mm and mm.instance_count==2048,"Rate edit does not resize")
	check(rain.configure(true,0.8,16384,Vector2.ZERO,7.0,0.55,true) and mm.instance_count==16384,"Grow to high")
	check(rain.configure(true,0.0,2048,Vector2.ZERO,7.0,0.55,true) and mm.instance_count==2048 and not rain.state().active,"Shrink; retain selected capacity at zero intensity")
	check(rain.configure(false,0.8,2048,Vector2.ZERO,7.0,0.55,true) and mm.instance_count==0,"Explicit disable frees buffer")
	check(splash.configure(true,1.0,32,1.0,0.8,Vector2.ZERO,7.0,true,0.0,true,0.0,true) and splash.state().capacity==3072,"Splash budget")
	check(splash.configure(false,1.0,32,1.0,0.8,Vector2.ZERO,7.0,true,0.0,true,0.0,false) and splash.state().capacity==0 and splash.state().height_ready,"Release buffer; retain height cache")
	check(not Batch.resize(mm,-1) and mm.instance_count==0,"Reject negative allocation")
	rain.stop()
	splash.stop()
	check(parent.get_child_count()==0,"Cleanup")
	parent.free()
	print("Instance batch: %d passed, %d failed." % [checks - failures, failures])
	quit(0 if failures==0 else 1)
