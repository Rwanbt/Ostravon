extends SceneTree
const Layer=preload("res://systems/lighting/cinematic_cloud_layer.gd")
const Lighting=preload("res://systems/lighting/cinematic_lighting.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _initialize()->void:
	_run.call_deferred()
func _run()->void:
	var parent:=Node3D.new()
	root.add_child(parent)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	var original:=Sky.new()
	original.sky_material=ProceduralSkyMaterial.new()
	env.sky=original
	world.environment=env
	parent.add_child(world)
	var sun:=DirectionalLight3D.new()
	parent.add_child(sun)
	var d:=Lighting.new()
	d.landscape_scale=true
	check(d.start(world,sun,0,true),"Director active")
	var physical:=world.environment.sky
	check(d.set_clouds(parent,true),"Cloud start")
	var c:=d.clouds
	var sky:=world.environment.sky
	var mesh:=MeshInstance3D.new()
	mesh.mesh=PlaneMesh.new()
	var base:=ShaderMaterial.new()
	base.shader=preload("res://systems/materials/terrain/terrain_textured.gdshader")
	base.set_shader_parameter("macro_strength",0.32)
	mesh.material_override=base
	parent.add_child(mesh)
	check(sky!=physical and sky.sky_material is ShaderMaterial,"Separate cloud sky")
	check(c.attach_terrain(mesh),"Terrain adapter attached")
	var variant:=mesh.material_override as ShaderMaterial
	check(variant!=base and variant.shader!=base.shader,"Native terrain shader preserved")
	check(is_equal_approx(variant.get_shader_parameter("macro_strength"),0.32),"Base parameters preserved")
	check(c._material.get_shader_parameter("cloud_field")==variant.get_shader_parameter("cloud_field"),"One shared texture")
	var footprint:String=c.state().field_sha256
	check(c.set_refined_shape(true) and c._material.get_shader_parameter("cloud_refined_shape"),"Refined shape selectable")
	check(c.state().field_sha256==footprint and world.environment.sky==sky and mesh.material_override==variant,"Shared resources unaffected")
	check(c.set_refined_shape(false) and not c._material.get_shader_parameter("cloud_refined_shape"),"Reference shape restored")
	check(c.set_shape_mode(2) and c.state().shape_mode==2,"Volume mode available")
	var volume:ImageTexture3D=c._volume_texture
	check(volume!=null and c._material.get_shader_parameter("cloud_volume")==volume,"Volume bound to sky")
	check(not c.set_shape_mode(5) and c.state().shape_mode==2,"Invalid mode rejected atomically")
	check(c.set_shape_mode(3) and c.state().shape_mode==3 and c._material.get_shader_parameter("cloud_sculpted_volume"),"Sculpted mode available")
	check(c._volume_texture==volume and c.state().field_sha256==footprint and c.projection.state().sculpted,"Sculpted projection shares original resources")
	check(c.set_time(40.0),"Fix wind time before atmospheric switch")
	var old_phase:Vector2=c.state().phase
	check(c.set_shape_mode(4) and c.state().base==c.ATM_BASE and c.state().period==c.ATM_PERIOD,"Atmospheric geometry selected")
	check(c.state().phase.is_equal_approx(Layer.Field.wind_phase(c.wind,40.0,c.ATM_PERIOD)),"Wind remains measured in metres per second")
	check(c.projection.state().atmospheric and c.projection.state().period==c.ATM_PERIOD and c.projection.state().base==c.ATM_BASE,"Matching atmospheric bake")
	check(c._material.get_shader_parameter("cloud_field")==variant.get_shader_parameter("cloud_field") and variant.get_shader_parameter("cloud_period_m")==c.ATM_PERIOD,"Terrain and sky share atmospheric tile")
	check(c.state().field_sha256!=footprint and c._volume_texture==volume,"New weather tile reuses volume")
	check(c.set_shape_mode(3) and c.state().phase==old_phase and c.state().field_sha256==footprint and not c.projection.state().atmospheric,"Sculpted geometry and phase restored")
	check(c.set_shape_mode(2) and not c._material.get_shader_parameter("cloud_sculpted_volume") and not c.projection.state().sculpted,"Legacy density and projection restored")
	check(c.set_shape_mode(0) and c.set_shape_mode(2) and c._volume_texture==volume,"Volume reused")
	check(c.set_shape_mode(0) and c.state().field_sha256==footprint,"Volume reference restored")
	check(c.set_time(0.0) and c.state().phase==Vector2.ZERO,"Origin phase")
	check(c.set_time(40.0) and c.state().phase!=Vector2.ZERO,"Wind phase")
	check(c._material.get_shader_parameter("cloud_phase")==variant.get_shader_parameter("cloud_phase"),"Synchronized phase")
	check(not c.set_time(-1.0) and not c.set_coverage(NAN),"Invalid input rejected")
	c.set_shadows(false)
	check(variant.get_shader_parameter("cloud_shadow_strength")==0.0 and world.environment.sky==sky,"Independent shadow control")
	c.set_shadows(true)
	check(is_equal_approx(variant.get_shader_parameter("cloud_shadow_strength"),0.85),"Shadow restore")
	c.animation_enabled=false
	var t:float=c.state().time
	d.tick(1.0,Vector3.ZERO)
	check(c.state().time==t,"Freeze")
	c.animation_enabled=true
	d.tick(0.5,Vector3.ZERO)
	check(is_equal_approx(c.state().time,t+0.5),"Advect")
	check(d.select(1,2.0) and d.tick(1.0,Vector3.ZERO),"Preset transition")
	check(world.environment.sky==sky and is_equal_approx(c.state().coverage,0.58),"Sky reused, coverage interpolated")
	check(d.tick(1.0,Vector3.ZERO) and is_equal_approx(c.state().coverage,0.73),"Coverage target")
	check(d.set_clouds(parent,false) and world.environment.sky==physical,"Physical sky restored")
	check(mesh.material_override==base,"Native terrain restored")
	check(d.set_clouds(parent,true) and c.state().field_sha256.length()==64,"Field retained")
	d.stop()
	check(world.environment==env and env.sky==original and mesh.material_override==base,"Full restoration")
	parent.free()
	print("CINEMATIC CLOUD LAYER "," ",checks-failures," passed, ",failures," failed")
	quit(1 if failures>0 else 0)
