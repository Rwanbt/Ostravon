extends SceneTree

const Bounce = preload("res://systems/lighting/cinematic_bounce_balance.gd")
const Indirect = preload("res://systems/lighting/cinematic_indirect.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _snapshot(env: Environment) -> Dictionary:
	var result := {}
	for property: Dictionary in env.get_property_list():
		var key: String = property.name
		if key.begins_with("ssil_") or key.begins_with("ssr_") or key.begins_with("sdfgi_"):
			result[key] = env.get(key)
	return result

func _run() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.8, 0.9)
	env.ambient_light_energy = 0.73
	env.ambient_light_sky_contribution = 0.42
	env.tonemap_exposure = 1.25
	env.ssao_intensity = 0.65
	env.ssil_radius = 3.25
	env.ssil_intensity = 0.8
	env.ssil_sharpness = 0.7
	env.ssil_normal_rejection = 0.6
	env.ssr_max_steps = 27
	env.ssr_depth_tolerance = 0.21
	env.sdfgi_energy = 0.81
	world.environment = env
	var baseline := _snapshot(env)
	var other := Environment.new()
	var other_baseline := _snapshot(other)
	var control := Bounce.new()
	check(not control.active() and control.restore(), "inactive restore")
	check(not control.apply(null) and not control.apply(env, false, false), "invalid and mobile rejected")
	check(_snapshot(env) == baseline, "invalid requests preserve baseline")
	var gi := Indirect.new()
	check(gi.apply(env, Indirect.Mode.SDFGI), "existing indirect profile works")
	var gi_active := _snapshot(env)
	check(not control.apply(env) and _snapshot(env) == gi_active, "active SDFGI rejected without mutation")
	check(gi.restore() and _snapshot(env) == baseline, "existing indirect restored")
	check(control.apply(env) and control.active(), "SSIL only apply")
	check(env.ssil_enabled and not env.ssr_enabled and not env.sdfgi_enabled, "SSIL isolation")
	check(is_equal_approx(env.ssil_radius, 2.0) and is_equal_approx(env.ssil_intensity, 0.35), "bounded gain and radius")
	check(is_equal_approx(env.ssil_sharpness, 0.85) and is_equal_approx(env.ssil_normal_rejection, 1.0), "verified rejection settings")
	check(not control.apply(other, true) and _snapshot(other) == other_baseline, "second environment rejected")
	check(control.apply(env, true) and env.ssr_enabled and env.ssil_enabled, "optional SSR")
	check(env.ssr_max_steps == 48 and is_equal_approx(env.ssr_depth_tolerance, 0.15), "same SSR comparison settings")
	var combined := _snapshot(env)
	check(control.apply(env, true) and _snapshot(env) == combined, "idempotent apply")
	check(control.apply(env) and not env.ssr_enabled and env.ssr_max_steps == baseline.ssr_max_steps, "return to SSIL alone")
	check(world.environment == env and env.sky == sky and env.background_mode == Environment.BG_SKY, "same environment and sky")
	check(env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR and env.ambient_light_color == Color(0.7, 0.8, 0.9), "ambient source and color untouched")
	check(is_equal_approx(env.ambient_light_energy, 0.73) and is_equal_approx(env.ambient_light_sky_contribution, 0.42), "ambient gain untouched")
	check(is_equal_approx(env.tonemap_exposure, 1.25) and is_equal_approx(env.ssao_intensity, 0.65), "exposure and SSAO untouched")
	env.tonemap_exposure = 1.6
	check(control.restore() and _snapshot(env) == baseline and not control.active(), "all effect properties restored exactly")
	check(is_equal_approx(env.tonemap_exposure, 1.6) and world.environment == env, "live director change preserved")
	env.ssil_enabled = true
	env.ssr_enabled = true
	var enabled_baseline := _snapshot(env)
	check(control.apply(env) and not env.ssr_enabled, "enabled baseline comparison")
	check(control.restore() and _snapshot(env) == enabled_baseline, "enabled baseline restored")
	check(control.apply(other, true) and control.restore() and _snapshot(other) == other_baseline, "reusable")
	world.free()
	print("CINEMATIC BOUNCE BALANCE "," ",checks-failures," passed, ",failures," failed")
	quit(1 if failures > 0 else 0)
