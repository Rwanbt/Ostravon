extends SceneTree
const Vegetation=preload("res://systems/lighting/cinematic_vegetation.gd")
const Receivers=preload("res://systems/lighting/cinematic_cloud_receivers.gd")
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
var checks:=0
var failures:=0
func _initialize()->void: _run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _run()->void:
	var details:=Node3D.new()
	var stage:=Node3D.new()
	root.add_child(details)
	root.add_child(stage)
	var base:=StandardMaterial3D.new()
	base.vertex_color_use_as_albedo=true
	base.cull_mode=BaseMaterial3D.CULL_DISABLED
	base.roughness=0.92
	base.set_meta("leaf_detail",true)
	var node:=MultiMeshInstance3D.new()
	node.name="Grass_test"
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=BoxMesh.new()
	mm.instance_count=2
	mm.set_instance_transform(0,Transform3D.IDENTITY)
	mm.set_instance_transform(1,Transform3D(Basis.IDENTITY,Vector3(2,0,0)))
	node.multimesh=mm
	node.material_override=base
	details.add_child(node)
	var v:=Vegetation.new()
	check(v.attach(details) and v.state().instances==2,"Attach vegetation")
	check(node.multimesh==mm and node.extra_cull_margin>=1.7*1.16*0.25-0.0001,"Preserve geometry and bound tallest wet gust")
	var local:ShaderMaterial=node.material_override
	check(local.get_shader_parameter("organic_detail_lod") in [null,false],"Shader LOD disabled outside explicit laboratory opt-in")
	local.set_shader_parameter("organic_detail_lod",true)
	v.configure(true,false,0.8,Vector2(4,3),0.5,1.2,true,0.7)
	v.publish(null,0.5)
	check(is_equal_approx(float(local.get_shader_parameter("vegetation_moisture")),0.4),"Moisture response")
	check(local.get_shader_parameter("vegetation_wind")==Vector2(2,1.5),"Wind response")
	check(not v.tick(1.0) and v.phase==1.2,"Freeze phase")
	check(local.get_shader_parameter("vegetation_leaf_detail")==1.0,"Authored leaf material enabled")
	check(local.get_shader_parameter("vegetation_leaf_optics")==1.0,"Leaf optics enabled")
	check(is_equal_approx(float(local.get_shader_parameter("vegetation_senescence")),0.7),"Age configured independently of moisture")
	var receiver:=Receivers.new()
	check(receiver.attach(stage,details) and receiver.state().grass==1,"Continuous receiver")
	v.publish(receiver,0.5)
	var variant:ShaderMaterial=node.material_override
	check(variant.get_shader_parameter("organic_detail_lod")==true,"Shader LOD copied to continuous vegetation receiver")
	check(variant!=local and is_equal_approx(float(variant.get_shader_parameter("vegetation_moisture")),0.4),"Share moisture with receiver")
	check(variant.get_shader_parameter("vegetation_leaf_detail")==1.0,"Leaf response shared with PBR receiver")
	check(variant.get_shader_parameter("vegetation_leaf_optics")==1.0,"Leaf optics shared with PBR receiver")
	check(is_equal_approx(float(variant.get_shader_parameter("vegetation_senescence")),0.7),"Age shared with receiver")
	v.configure(true,true,0.8,Vector2(4,3),0.5,TAU-0.1,true)
	v.publish(receiver,1.0)
	check(v.tick(1.0) and v.phase<TAU and is_equal_approx(float(variant.get_shader_parameter("vegetation_phase")),v.phase),"Wrapped animation synchronized")
	v.configure(false,true,1.0,Vector2(20,20),1.0,0.0,true)
	v.publish(receiver,1.0)
	check(not v.tick(1.0) and variant.get_shader_parameter("vegetation_wind")==Vector2.ZERO and variant.get_shader_parameter("vegetation_moisture")==0.0,"Disabled vegetation is inert")
	check(local.get_shader_parameter("vegetation_leaf_detail")==0.0 and variant.get_shader_parameter("vegetation_leaf_detail")==0.0,"Leaf response restored on disable")
	check(local.get_shader_parameter("vegetation_leaf_optics")==0.0 and variant.get_shader_parameter("vegetation_leaf_optics")==0.0,"Leaf optics restored on disable")
	check(local.get_shader_parameter("vegetation_senescence")==0.0 and variant.get_shader_parameter("vegetation_senescence")==0.0,"Age restored on disable")
	receiver.restore()
	v.restore()
	check(node.material_override==base and node.multimesh==mm and node.extra_cull_margin==0.0,"Restore original material and bounds")
	var old:=Profile.defaults()
	for key in Profile.VEGETATION_FIELDS+Profile.COLD_FIELDS+Profile.SNOW_FIELDS+Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: old.erase(key)
	old.runoff=true
	var migrated:=Profile.migrate_v6(old)
	check(not migrated.is_empty() and migrated.runoff and not migrated.vegetation,"Previous profile migration")
	stage.free()
	details.free()
	print("VEGETATION: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
