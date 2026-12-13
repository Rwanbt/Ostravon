extends RefCounted
## Explicit local review budgets. Never change project renderer or user settings.
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const NAMES=["Économique","Équilibré","Cinématique"]
const DESKTOP_ONLY={"cloud_shape":0,"receiver":0,"indirect":0,"exposure_mode":0,"depth":false,"local_fog":false,"hdr":false,"soft_shadows":false,"cached":false}

static func supported(renderer:String)->bool:
	return renderer in ["forward_plus","mobile","gl_compatibility"]

static func adapt(data:Dictionary,renderer:String)->Dictionary:
	var result:=Profile.normalized(data)
	if result.is_empty() or not supported(renderer): return {}
	if renderer!="forward_plus":
		for key in DESKTOP_ONLY: result[key]=DESKTOP_ONLY[key]
		result.cloud_steps=8 # Stored desktop setting; Mobile uses a single optical layer.
		result.projection_strips=1
		# Compatibility uses native physical sky; custom sky and shadow
		# projection are not qualified on this backend.
		if renderer=="gl_compatibility":
			result.clouds=false
			result.cloud_shadows=false
	return result

static func changes(requested:Dictionary,effective:Dictionary)->Array[String]:
	var result:Array[String]=[]
	for key in effective:
		if requested.get(key)!=effective[key]: result.append(key)
	return result

static func preset(data:Dictionary,tier:int,renderer:String)->Dictionary:
	if tier<0 or tier>=NAMES.size(): return {}
	var result:=Profile.normalized(data)
	if result.is_empty(): return {}
	# Only quality knobs; do not activate or deactivate climate phenomena.
	result.cloud_steps=[8,16,24][tier]
	result.rain_quality=[2048,8192,16384][tier]
	result.snow_quality=[2048,8192,16384][tier]
	result.splash_quality=[16,24,32][tier]
	result.projection_strips=[4,2,1][tier]
	# A tier must be reproducible even after applying another tier.
	result.cloud_shape=[0,1,2][tier]
	result.receiver=[0,0,2][tier]
	result.indirect=[0,4,7][tier]
	result.depth=tier==2
	result.local_fog=tier==2
	result.cached=true
	result.soft_shadows=false
	return adapt(result,renderer)
