extends "res://systems/lighting/cinematic_rain.gd"
## Shares the precipitation batch, camera-local volume and lighting with rain.
const SNOW_SHADER=preload("res://systems/lighting/cinematic_snow.gdshader")
func _precipitation_shader()->Shader: return SNOW_SHADER
func _precipitation_name()->String: return "CinematicSnow"
func _speed_bounds()->Vector2: return Vector2(0.5,2.5)

func tick(delta:float,position:Vector3)->void:
	super.tick(delta,position)
	# All snow velocity multipliers are quarters; 64 m is a seamless wrap
	# for the 16 m vertical volume and the flutter period.
	if _fall>=64.0:
		_fall=fposmod(_fall,64.0)
		_material.set_shader_parameter("rain_fall",_fall)
