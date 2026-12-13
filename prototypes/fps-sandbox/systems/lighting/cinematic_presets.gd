extends RefCounted
## Original Ostravon art targets in Godot units. No measured game values.
## Distinct key direction, atmospheric optics, camera response and weather.
const NAMES:=["Après-midi clair","Couvert minéral","Fin de journée"]
const MANUAL_RANGES:={"sun_elevation":Vector2(1,85),"sun_azimuth":Vector2(-180,180),"sun_energy":Vector2(0,3),"sun_size":Vector2(0.1,8),"ambient_energy":Vector2(0,2),"exposure":Vector2(0.25,4),"fog_density":Vector2(0,0.08),"fog_height_density":Vector2(0,0.2),"volumetric_density":Vector2(0,0.025),"volumetric_anisotropy":Vector2(-0.5,0.85),"cloud_coverage":Vector2(0,1)}
const MANUAL_COLORS:=["sun_color","ambient_color","fog_color"]
const PRESETS:=[
	{"sun_elevation":37.0,"sun_azimuth":-42.0,"sun_energy":1.85,"sun_color":Color(1.0,0.96,0.88),"sun_size":1.5,
	"ambient_energy":0.65,"ambient_color":Color(0.82,0.87,0.94),"sky_energy":1.0,"turbidity":2.5,"exposure":1.0,
	"fog_density":0.0025,"fog_color":Color(0.65,0.72,0.78),"fog_height_density":0.05,"fog_aerial_perspective":0.50,
	"volumetric_density":0.008,"volumetric_albedo":Color(0.86,0.88,0.90),"volumetric_anisotropy":0.50,"wetness":0.0,"cloud_coverage":0.43},
	{"sun_elevation":28.0,"sun_azimuth":-35.0,"sun_energy":0.65,"sun_color":Color(0.94,0.96,1.0),"sun_size":5.0,
	"ambient_energy":0.85,"ambient_color":Color(0.79,0.84,0.89),"sky_energy":0.82,"turbidity":4.5,"exposure":1.14,
	"fog_density":0.012,"fog_color":Color(0.61,0.67,0.70),"fog_height_density":0.10,"fog_aerial_perspective":0.72,
	"volumetric_density":0.024,"volumetric_albedo":Color(0.80,0.84,0.87),"volumetric_anisotropy":0.25,"wetness":0.65,"cloud_coverage":0.73},
	{"sun_elevation":12.0,"sun_azimuth":-62.0,"sun_energy":1.65,"sun_color":Color(1.0,0.81,0.61),"sun_size":2.4,
	"ambient_energy":0.55,"ambient_color":Color(0.66,0.76,0.88),"sky_energy":0.85,"turbidity":3.7,"exposure":1.10,
	"fog_density":0.006,"fog_color":Color(0.70,0.72,0.76),"fog_height_density":0.08,"fog_aerial_perspective":0.65,
	"volumetric_density":0.015,"volumetric_albedo":Color(0.87,0.87,0.86),"volumetric_anisotropy":0.58,"wetness":0.1,"cloud_coverage":0.52},
]

static func profile(index:int)->Dictionary:
	if index<0 or index>=PRESETS.size(): return {}
	return PRESETS[index].duplicate(true)

static func with_overrides(index:int,overrides:Dictionary)->Dictionary:
	var result:=profile(index)
	if result.is_empty(): return {}
	for key in overrides:
		var value:Variant=overrides[key]
		if MANUAL_RANGES.has(key):
			var bounds:Vector2=MANUAL_RANGES[key]
			if not (value is float or value is int) or not is_finite(float(value)) or float(value)<bounds.x-0.00000001 or float(value)>bounds.y+0.00000001: return {}
			result[key]=clampf(float(value),bounds.x,bounds.y)
		elif key in MANUAL_COLORS and value is Color:
			if not Vector3(value.r,value.g,value.b).is_finite() or minf(value.r,minf(value.g,value.b))<0.0 or maxf(value.r,maxf(value.g,value.b))>1.0 or value.a!=1.0: return {}
			result[key]=value
		else: return {}
	return result

static func blend(a:Dictionary,b:Dictionary,t:float)->Dictionary:
	if not is_finite(t) or a.size()!=PRESETS[0].size() or b.size()!=PRESETS[0].size():
		return {}
	var out:Dictionary={}
	for k in PRESETS[0]:
		if not a.has(k) or not b.has(k): return {}
		if a[k] is Color and b[k] is Color:
			out[k]=a[k].lerp(b[k],clampf(t,0.0,1.0))
		elif (a[k] is float or a[k] is int) and (b[k] is float or b[k] is int) and is_finite(float(a[k])) and is_finite(float(b[k])):
			out[k]=lerpf(float(a[k]),float(b[k]),clampf(t,0.0,1.0))
		else: return {}
	return out
