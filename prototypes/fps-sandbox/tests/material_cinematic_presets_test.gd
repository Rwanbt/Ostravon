extends SceneTree
const P=preload("res://systems/lighting/cinematic_presets.gd")
func _initialize()->void:
	var a:=P.profile(0)
	var b:=P.profile(2)
	assert(P.profile(-1).is_empty() and P.profile(3).is_empty())
	assert(P.blend(a,b,0)==a and P.blend(a,b,1)==b)
	var m:=P.blend(a,b,0.5)
	assert(is_equal_approx(m.sun_elevation,24.5))
	assert(m.sun_color.is_equal_approx(a.sun_color.lerp(b.sun_color,0.5)))
	assert(P.blend(a,{},0.5).is_empty() and P.blend(a,b,NAN).is_empty())
	a.sun_energy=0.0
	assert(P.profile(0).sun_energy>0.0)
	print("CINEMATIC PRESETS: 6 passed, 0 failed")
	quit()
