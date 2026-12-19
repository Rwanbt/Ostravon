extends RefCounted
## Serializable, strictly bounded local review settings. No player preferences.
const Presets=preload("res://systems/lighting/cinematic_presets.gd")
const VERSION:=14
const SENESCENCE_FIELDS=["vegetation_senescence"]
const DAYLIGHT_FIELDS=["daylight_balance"]
const SPLASH_FIELDS=["splash_visible","splash_quality","splash_strength","splash_animation","splash_phase"]
const MELT_FIELDS=["melt_enabled","melt_retention","melt_drain_time","melt_water"]
const RELIEF_FIELDS=["snow_relief","snow_relief_depth"]
const SNOW_FIELDS=["snow_visible","snow_quality","snow_speed","snow_opacity"]
const COLD_FIELDS=["cold_enabled","cold_simulation","air_temperature","surface_temperature","relative_humidity","snowfall","snow_cover","frost_cover","condensation"]
const VEGETATION_FIELDS=["vegetation","vegetation_animation","vegetation_wet_response","vegetation_wind_response","vegetation_phase"]
const RUNOFF_FIELDS=["runoff","runoff_animation","runoff_strength","runoff_speed","runoff_phase"]
const RIPPLE_FIELDS=["ripples","ripple_animation","ripple_phase","ripple_strength"]
const PUDDLE_FIELDS=["puddles","puddle_retention","puddle_roughness"]
const RAIN_FIELDS=["rain_visible","rain_quality","rain_speed","rain_opacity"]
const CLIMATE_FIELDS=["surface_wetness","rain_simulation","rain_rate","wet_time","dry_time","rain_shelter"]
const OPTIONS={
	"preset":["Ambiance de départ",Presets.NAMES,[0,1,2],0],
	"cloud_shape":["Densité des nuages",["Référence","Détail","Volume 3D","Volume sculpté (exp.)","Volume atmosphérique (exp.)"],[0,1,2,3,4],0],
	"receiver":["Projection sur les matériaux",["Native","Terrain continu","PBR continu"],[0,1,2],0],
	"indirect":["Éclairage indirect",["Désactivé","SSR","SDFGI","SDFGI + SSR","SSIL","SSIL + SSR","Rebonds locaux","Rebonds + SSIL","Lumière spatiale du sas"],[0,1,2,3,4,5,6,7,8],0],
	"exposure_mode":["Exposition caméra",["Fixe / zone","Auto douce","Auto large"],[0,1,2],0],
	"cloud_steps":["Échantillons volumétriques",["8","12","16","24"],[8,12,16,24],16],
	"snow_quality":["Budget flocons",["2 048","8 192","16 384"],[2048,8192,16384],8192],
	"splash_quality":["Budget impacts (cellules)",["256","576","1 024"],[16,24,32],24],
	"rain_quality":["Budget gouttes",["2 048","8 192","16 384"],[2048,8192,16384],8192],
	"projection_strips":["Bandes par cuisson",["1 (référence)","2","4","8"],[1,2,4,8],1],
}
const FLAGS={
	"clouds":["Nuages",true],"cloud_shadows":["Ombres nuageuses",true],"cloud_animation":["Animation du vent",true],
	"cached":["Projection préintégrée",true],"soft_shadows":["Ombres progressives natives (exp.)",false],
	"local_fog":["Brumes locales",true],"daylight_balance":["Irradiance naturelle (exp.)",false],"key_fill":["Modelé lumière / ombre",false],"depth":["Profondeur + SSAO + diffusion",false],
	"grade":["Étalonnage doux",false],"hdr":["Demander HDR écran",false],
	"weather_wetness":["Humidité terrain selon météo (manuel)",false],
	"melt_enabled":["Eau de fonte (sol)",false],"snow_relief":["Relief neigeux (visuel)",false],"snow_visible":["Neige visible (3D)",false],"cold_enabled":["Neige, givre et condensation",false],"cold_simulation":["Évolution thermique simplifiée",false],"vegetation":["Végétation réactive",false],"vegetation_animation":["Animation de la végétation",true],"runoff":["Ruissellement des surfaces",false],"runoff_animation":["Animation du ruissellement",true],"ripples":["Ondulations de pluie",false],"ripple_animation":["Animation des ondulations",true],"puddles":["Flaques (expérimental)",false],"splash_visible":["Éclaboussures 3D",false],"splash_animation":["Animation des impacts",true],"rain_visible":["Pluie visible (3D)",false],"rain_simulation":["Accumulation et séchage",false],"rain_shelter":["Protection par le toit",true],
}
# Label, minimum, maximum, step, default. Weather ranges come from Presets.
const NUMBERS={
	"cloud_time":["Phase de départ (s)",0.0,7200.0,1.0,0.0],"wind_x":["Vent X (m/s)",-20.0,20.0,0.1,7.0],"wind_z":["Vent Z (m/s)",-20.0,20.0,0.1,-3.0],
	"snow_speed":["Chute des flocons (m/s)",0.5,2.5,0.1,1.2],"snow_opacity":["Visibilité des flocons",0.0,1.0,0.05,0.8],
	"splash_strength":["Visibilité des impacts",0.0,1.0,0.01,0.7],"splash_phase":["Phase des impacts (s)",0.0,32.0,0.01,0.0],
	"rain_speed":["Vitesse de chute (m/s)",4.0,12.0,0.25,7.0],"rain_opacity":["Visibilité des gouttes",0.0,1.0,0.05,0.55],
	"surface_wetness":["Humidité des surfaces",0.0,1.0,0.01,0.0],"rain_rate":["Intensité de pluie (relative)",0.0,1.0,0.01,0.0],"wet_time":["Temps de mouillage (s)",5.0,120.0,1.0,15.0],"dry_time":["Temps de séchage (s)",15.0,600.0,1.0,90.0],
	"air_temperature":["Température air (°C)",-30.0,35.0,0.5,12.0],"surface_temperature":["Température surface (°C)",-30.0,45.0,0.5,12.0],"relative_humidity":["Humidité relative",0.01,1.0,0.01,0.65],"snowfall":["Intensité de neige (relative)",0.0,1.0,0.01,0.0],
	"melt_retention":["Fraction de fonte retenue",0.0,1.0,0.01,0.85],"melt_drain_time":["Drainage fonte (s)",15.0,600.0,5.0,180.0],"melt_water":["Réserve eau de fonte",0.0,1.0,0.01,0.0],
	"snow_relief_depth":["Épaisseur maximale neige (m)",0.0,0.12,0.005,0.08],
	"snow_cover":["Couverture neige",0.0,1.0,0.01,0.0],"frost_cover":["Couverture givre",0.0,1.0,0.01,0.0],"condensation":["Condensation",0.0,1.0,0.01,0.0],
	"vegetation_senescence":["Sénescence des feuilles",0.0,1.0,0.01,0.0],
	"vegetation_wet_response":["Réaction des feuilles à l’humidité",0.0,1.0,0.01,0.8],"vegetation_wind_response":["Flexion au vent",0.0,1.0,0.01,0.65],"vegetation_phase":["Phase de végétation (rad)",0.0,TAU,0.01,0.0],
	"runoff_strength":["Intensité du ruissellement",0.0,1.0,0.01,0.65],"runoff_speed":["Vitesse du ruissellement (m/s)",0.05,0.8,0.05,0.25],"runoff_phase":["Phase du ruissellement (m)",0.0,8.0,0.01,0.0],
	"ripple_phase":["Phase des ondulations (s)",0.0,64.0,0.01,0.0],"ripple_strength":["Amplitude des ondulations",0.0,1.0,0.01,0.65],
	"puddle_retention":["Rétention des flaques",0.0,1.0,0.01,0.65],"puddle_roughness":["Rugosité de l’eau",0.035,0.25,0.005,0.075],
	"wetness":["Humidité du sol",0.0,1.0,0.01,0.0],"macro":["Variation macro",0.0,1.0,0.01,0.32],"patch":["Transitions de matières",0.0,1.0,0.01,0.65],
	"breakup":["Anti-répétition",0.0,1.0,0.01,0.80],"breakup_scale":["Échelle anti-répétition (m)",2.0,64.0,0.5,48.0],
	"normal_scale":["Normales (×)",0.0,2.0,0.05,1.0],"roughness_scale":["Rugosité (×)",0.25,1.5,0.05,1.0],"tile_scale":["Répétition des textures (×)",0.25,4.0,0.05,1.0],
}
const WEATHER_NUMBERS={
	"sun_elevation":["Élévation solaire (°)",0.5],"sun_azimuth":["Azimut solaire (°)",1.0],"sun_energy":["Énergie solaire",0.01],"sun_size":["Taille angulaire (°)",0.1],
	"ambient_energy":["Énergie ambiante",0.01],"exposure":["Exposition de base",0.01],"fog_density":["Densité brume (base)",0.0005],"fog_height_density":["Gradient vertical brume",0.002],
	"volumetric_density":["Densité volumétrique (base)",0.00025],"volumetric_anisotropy":["Anisotropie de la brume",0.01],"cloud_coverage":["Couverture nuageuse",0.01],
}
const COLORS={"sun_color":"Teinte solaire","ambient_color":"Teinte ambiante","fog_color":"Teinte de la brume"}
const SECTIONS={
	"Lumière":["preset","sun_elevation","sun_azimuth","sun_energy","sun_size","sun_color","ambient_energy","ambient_color","key_fill","daylight_balance","indirect","exposure","exposure_mode","grade"],
	"Météo":["clouds","cloud_shape","cloud_coverage","cloud_shadows","cloud_animation","cloud_time","wind_x","wind_z","rain_visible","rain_rate","rain_speed","rain_opacity","splash_visible","splash_animation","splash_strength","splash_phase","snow_visible","snowfall","snow_speed","snow_opacity","local_fog","fog_density","fog_height_density","fog_color","volumetric_density","volumetric_anisotropy","depth"],
	"Shader":["receiver","soft_shadows","weather_wetness","wetness","surface_wetness","rain_shelter","rain_simulation","wet_time","dry_time","puddles","puddle_retention","puddle_roughness","ripples","ripple_animation","ripple_phase","ripple_strength","runoff","runoff_animation","runoff_strength","runoff_speed","runoff_phase","vegetation","vegetation_animation","vegetation_senescence","vegetation_wet_response","vegetation_wind_response","vegetation_phase","cold_enabled","cold_simulation","air_temperature","surface_temperature","relative_humidity","snow_cover","snow_relief","snow_relief_depth","melt_enabled","melt_retention","melt_drain_time","melt_water","frost_cover","condensation","macro","patch","breakup","breakup_scale","normal_scale","roughness_scale","tile_scale"],
	"Rendu":["rain_quality","splash_quality","snow_quality","cloud_steps","cached","projection_strips","hdr"],
}

static func defaults(preset:int=0)->Dictionary:
	var weather:=Presets.profile(preset)
	if weather.is_empty(): return {}
	var result:Dictionary={}
	for key in OPTIONS: result[key]=OPTIONS[key][3]
	for key in FLAGS: result[key]=FLAGS[key][1]
	for key in NUMBERS: result[key]=NUMBERS[key][4]
	for key in WEATHER_NUMBERS: result[key]=weather[key]
	for key in COLORS:
		var color:Color=weather[key]
		result[key]=[color.r,color.g,color.b]
	result.preset=preset
	return result

static func weather_overrides(data:Dictionary)->Dictionary:
	var result:Dictionary={}
	for key in WEATHER_NUMBERS: result[key]=data[key]
	for key in COLORS:
		var rgb:Array=data[key]
		result[key]=Color(rgb[0],rgb[1],rgb[2])
	return result

static func normalized(data:Variant)->Dictionary:
	if not data is Dictionary or data.size()!=defaults().size(): return {}
	var result:Dictionary={}
	for key in defaults():
		if not data.has(key): return {}
		var value:Variant=data[key]
		if OPTIONS.has(key):
			if not _number(value) or float(value)!=floorf(float(value)) or int(value) not in OPTIONS[key][2]: return {}
			result[key]=int(value)
		elif FLAGS.has(key):
			if not value is bool: return {}
			result[key]=value
		elif COLORS.has(key):
			if not value is Array or value.size()!=3: return {}
			for channel in value:
				if not _number(channel) or float(channel)<0.0 or float(channel)>1.0: return {}
			result[key]=value.duplicate()
		else:
			var bounds:Vector2=Presets.MANUAL_RANGES[key] if WEATHER_NUMBERS.has(key) else Vector2(NUMBERS[key][1],NUMBERS[key][2])
			if not _number(value) or float(value)<bounds.x-0.00000001 or float(value)>bounds.y+0.00000001: return {}
			result[key]=clampf(float(value),bounds.x,bounds.y)
	return result if not Presets.with_overrides(result.preset,weather_overrides(result)).is_empty() else {}

static func _number(value:Variant)->bool:
	return (value is float or value is int) and is_finite(float(value))

## Strict migration: old versions may omit only fields introduced later.
static func _migrate(data:Variant,added:Array)->Dictionary:
	if not data is Dictionary or data.size()!=defaults().size()-added.size(): return {}
	var result:Dictionary=data.duplicate(true)
	var base:=defaults()
	for key in added:
		if result.has(key): return {}
		result[key]=base[key]
	return normalized(result)

static func migrate_v1(data:Variant)->Dictionary:
	return _migrate(data,CLIMATE_FIELDS+RAIN_FIELDS+PUDDLE_FIELDS+RIPPLE_FIELDS+RUNOFF_FIELDS+VEGETATION_FIELDS+COLD_FIELDS+SNOW_FIELDS+RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v2(data:Variant)->Dictionary:
	return _migrate(data,RAIN_FIELDS+PUDDLE_FIELDS+RIPPLE_FIELDS+RUNOFF_FIELDS+VEGETATION_FIELDS+COLD_FIELDS+SNOW_FIELDS+RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v3(data:Variant)->Dictionary:
	return _migrate(data,PUDDLE_FIELDS+RIPPLE_FIELDS+RUNOFF_FIELDS+VEGETATION_FIELDS+COLD_FIELDS+SNOW_FIELDS+RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v4(data:Variant)->Dictionary:
	return _migrate(data,RIPPLE_FIELDS+RUNOFF_FIELDS+VEGETATION_FIELDS+COLD_FIELDS+SNOW_FIELDS+RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v5(data:Variant)->Dictionary:
	return _migrate(data,RUNOFF_FIELDS+VEGETATION_FIELDS+COLD_FIELDS+SNOW_FIELDS+RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v6(data:Variant)->Dictionary:
	return _migrate(data,VEGETATION_FIELDS+COLD_FIELDS+SNOW_FIELDS+RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v7(data:Variant)->Dictionary:
	return _migrate(data,COLD_FIELDS+SNOW_FIELDS+RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v8(data:Variant)->Dictionary:
	return _migrate(data,SNOW_FIELDS+RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v9(data:Variant)->Dictionary:
	return _migrate(data,RELIEF_FIELDS+MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v10(data:Variant)->Dictionary:
	return _migrate(data,MELT_FIELDS+SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v11(data:Variant)->Dictionary:
	return _migrate(data,SPLASH_FIELDS+DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v12(data:Variant)->Dictionary:
	return _migrate(data,DAYLIGHT_FIELDS+SENESCENCE_FIELDS)

static func migrate_v13(data:Variant)->Dictionary:
	return _migrate(data,SENESCENCE_FIELDS)
