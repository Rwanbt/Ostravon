extends RefCounted
## Original art-directed daylight balance, in Godot units, not photometry.
## Spatial cloud attenuation is handled by the existing receiver, never twice.
static func evaluate(profile:Dictionary)->Dictionary:
	var coverage:=clampf(float(profile.cloud_coverage),0.0,1.0)
	var clear:=1.0-smoothstep(0.35,0.82,coverage)
	var low_sun:=1.0-smoothstep(8.0,36.0,float(profile.sun_elevation))
	var ambient:Color=profile.ambient_color
	var sun:Color=profile.sun_color
	return {"sun_energy":clampf(float(profile.sun_energy)*lerpf(1.0,1.18,clear),0.0,3.0),
		"sun_color":sun.lerp(Color(1.0,0.89,0.76),0.12*clear*low_sun),
		"ambient_energy":clampf(float(profile.ambient_energy)*lerpf(1.0,0.86,clear),0.0,2.0),
		"ambient_color":ambient.lerp(Color(0.78,0.85,0.94),0.12*clear),
		"sky_contribution":lerpf(0.78,0.96,clear)}
