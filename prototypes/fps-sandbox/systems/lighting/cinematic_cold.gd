extends RefCounted
## Bounded optical cover states, not a mass or heat-transfer simulation.
const Melt=preload("res://systems/lighting/cinematic_melt.gd")
const Climate=preload("res://systems/lighting/cinematic_climate.gd")
var cover:=Vector3.ZERO # snow, frost, condensation
var _published:Dictionary={}

static func dew_point(air:float,humidity:float)->float:
	# Magnus approximation over the laboratory's limited temperature range.
	var gamma:=log(clampf(humidity,0.01,1.0))+17.62*air/(243.12+air)
	return 243.12*gamma/(17.62-gamma)

static func targets(air:float,surface:float,humidity:float,snowfall:float)->Vector3:
	var dew:=dew_point(air,humidity)
	var cold:=1.0-smoothstep(-1.0,1.5,surface)
	var deposition:=smoothstep(0.0,3.0,dew-surface)
	return Vector3(snowfall*cold*(1.0-smoothstep(-1.0,2.0,air)),deposition*cold,deposition*(1.0-cold))

func seed(value:Vector3)->void:
	cover=value.clamp(Vector3.ZERO,Vector3.ONE)

func tick(delta:float,air:float,surface:float,humidity:float,snowfall:float)->void:
	if not is_finite(delta) or delta<=0.0: return
	var target:=targets(air,surface,humidity,snowfall)
	# Existing snow persists in freezing conditions after snowfall ends.
	if surface<=0.0: target.x=maxf(target.x,cover.x)
	cover.x=Climate.integrate(cover.x,target.x,40.0 if target.x>cover.x else Melt.THAW_SECONDS,delta)
	cover.y=Climate.integrate(cover.y,target.y,25.0 if target.y>cover.y else 60.0,delta)
	cover.z=Climate.integrate(cover.z,target.z,12.0 if target.z>cover.z else 30.0,delta)

func publish(materials:Array,enabled:bool,shelter:bool)->void:
	var value:=cover if enabled else Vector3.ZERO
	var current:Dictionary={}
	for material in materials:
		if not material is ShaderMaterial or current.has(material): continue
		current[material]=[value,shelter]
		if _published.get(material,[])==current[material]: continue
		material.set_shader_parameter("cold_cover",value)
		material.set_shader_parameter("cold_shelter",shelter)
	_published=current

func restore()->void:
	for material in _published: material.set_shader_parameter("cold_cover",Vector3.ZERO)
	_published.clear()
