extends SceneTree
const Atmosphere := preload("res://systems/lighting/cinematic_atmosphere.gd")
var checks:=0
var failed:=0
func _initialize() -> void:
	_run.call_deferred()
func _expect(condition: bool,label: String) -> void:
	checks+=1
	failed+=int(not condition)
	print(("PASS " if condition else "FAIL ")+label)

func _run() -> void:
	var env:=Environment.new()
	var old:=Sky.new()
	var old_material:=PhysicalSkyMaterial.new()
	old.sky_material=old_material
	env.sky=old
	env.ssao_enabled=true
	var data: Dictionary={"exposure":1.15,"rayleigh_coefficient":2.4,"mie_coefficient":0.008,
		"turbidity":4.0,"sky_energy":1.2,"fog_enabled":true,"fog_density":0.005,
		"fog_height":1.8,"fog_height_density":0.025,"volumetric_enabled":true,"volumetric_density":0.006}
	_expect(Atmosphere.apply_environment(env,data,true),"Desktop physical profile")
	var sky:=env.sky
	var physical:=sky.sky_material as PhysicalSkyMaterial
	_expect(sky!=old and physical!=old_material and old_material.turbidity==10.0,"Unowned shared sky not mutated")
	_expect(env.background_mode==Environment.BG_SKY and env.tonemap_mode==Environment.TONE_MAPPER_AGX
		and is_equal_approx(env.tonemap_exposure,1.15),"Physical sky and AgX exposure")
	_expect(is_equal_approx(physical.rayleigh_coefficient,2.4) and is_equal_approx(physical.mie_coefficient,0.008)
		and is_equal_approx(physical.turbidity,4.0) and is_equal_approx(physical.energy_multiplier,1.2),"Scattering controls")
	_expect(env.fog_enabled and env.fog_mode==Environment.FOG_MODE_EXPONENTIAL
		and is_equal_approx(env.fog_density,0.005) and is_equal_approx(env.fog_height,1.8)
		and is_equal_approx(env.fog_height_density,0.025),"Distance and height fog controls")
	_expect(env.volumetric_fog_enabled and is_equal_approx(env.volumetric_fog_density,0.006)
		and env.volumetric_fog_emission_energy==0.0,"Bounded non-emissive global haze")
	_expect(env.ssao_enabled and sky.process_mode==Sky.PROCESS_MODE_INCREMENTAL
		and sky.radiance_size==Sky.RADIANCE_SIZE_128,"Preserve unrelated environment effects")
	_expect(Atmosphere.apply_environment(env,data,true) and env.sky==sky and env.sky.sky_material==physical,"Reuse owned sky/material")
	var other:=env.duplicate(false) as Environment
	_expect(Atmosphere.apply_environment(other,{"turbidity":8.0},true) and other.sky!=sky
		and is_equal_approx(physical.turbidity,4.0),"Duplicated environment gets independent sky")
	for invalid: Dictionary in [{"exposure":NAN},{"fog_density":0.1},{"volumetric_density":0.03},
		{"fog_enabled":1},{"mie_color":Color(2,0,0)},{"turbidity":INF},{"typo":1},
		{"fog_depth_begin":50.0,"fog_depth_end":30.0},{"fog_mode":"depth","fog_height_density":0.01},
		{"fog_mode":"unknown"},{"sun_disk_scale":0.0},{"exposure":true}]:
		_expect(not Atmosphere.apply_environment(env,invalid,true) and env.sky==sky
			and is_equal_approx(env.tonemap_exposure,1.15),"Reject invalid without mutation "+str(invalid))
	_expect(Atmosphere.apply_environment(env,data,false),"Mobile profile")
	_expect(not env.volumetric_fog_enabled and env.volumetric_fog_density==0.0
		and env.fog_enabled and is_equal_approx(env.fog_density,0.005)
		and is_equal_approx(env.fog_height_density,0.025),"Mobile retains authored regular fog only")
	_expect(env.sky==sky and sky.radiance_size==Sky.RADIANCE_SIZE_64,"Mobile smaller cached sky")
	_expect(Atmosphere.apply_environment(env,{"volumetric_enabled":true,"volumetric_density":0.02},false)
		and not env.volumetric_fog_enabled and env.fog_enabled and is_equal_approx(env.fog_density,0.015),
		"Mobile bounded fallback for volumetric-only profile")
	_expect(Atmosphere.apply_environment(env,{"fog_enabled":true,"fog_mode":"depth","fog_depth_begin":3.0,
		"fog_depth_end":65.0,"fog_depth_curve":1.5},false)
		and env.fog_mode==Environment.FOG_MODE_DEPTH and env.fog_height_density==0.0
		and is_equal_approx(env.fog_depth_begin,3.0) and is_equal_approx(env.fog_depth_end,65.0),
		"Explicit depth fog mode")
	_expect(Atmosphere.apply_environment(env,{},true) and not env.fog_enabled
		and not env.volumetric_fog_enabled and env.sky==sky,"Defaults clear fog without allocation")
	_expect(not Atmosphere.apply_environment(null,{},true),"Null environment rejected")
	print("CINEMATIC ATMOSPHERE %d passed, %d failed" % [checks-failed,failed])
	quit(0 if failed==0 else 1)
