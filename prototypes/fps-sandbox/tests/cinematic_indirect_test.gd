extends SceneTree

const Indirect = preload("res://systems/lighting/cinematic_indirect.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	_run.call_deferred()

func _snapshot(env: Environment) -> Dictionary:
	var result := {}
	for property: Dictionary in env.get_property_list():
		var key: String = property.name
		if key.begins_with("ssr_") or key.begins_with("sdfgi_"):
			result[key] = env.get(key)
	return result

func _run() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.tonemap_exposure = 1.3
	env.ambient_light_color = Color(0.7, 0.8, 0.9)
	env.ambient_light_energy = 0.72
	env.ambient_light_sky_contribution = 0.36
	env.fog_density = 0.003
	env.ssr_max_steps = 27
	env.ssr_depth_tolerance = 0.22
	env.ssr_fade_in = 0.3
	env.ssr_fade_out = 1.5
	env.sdfgi_cascades = 3
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_energy = 0.91
	env.sdfgi_bounce_feedback = 0.43
	env.sdfgi_use_occlusion = false
	env.sdfgi_read_sky_light = false
	world.environment = env
	var initial := _snapshot(env)
	var other := Environment.new()
	var other_initial := _snapshot(other)
	var control := Indirect.new()
	check(control.active_mode() == Indirect.Mode.OFF, "default inactive")
	check(not control.apply(env, Indirect.Mode.SSR, false), "mobile rejected")
	check(not control.apply(null, Indirect.Mode.SSR), "null rejected")
	check(not control.apply(env, -1) and not control.apply(env, 4), "invalid modes rejected")
	check(_snapshot(env) == initial, "rejections preserve baseline")
	check(control.apply(env, Indirect.Mode.SSR), "SSR apply")
	check(env.ssr_enabled and not env.sdfgi_enabled, "SSR isolation")
	check(env.ssr_max_steps == 48 and env.sdfgi_min_cell_size == initial.sdfgi_min_cell_size, "SSR bounded and GI unchanged")
	check(not control.apply(other, Indirect.Mode.SDFGI), "environment replacement rejected")
	check(_snapshot(other) == other_initial, "second environment untouched")
	check(control.apply(env, Indirect.Mode.SDFGI), "switch to SDFGI")
	check(env.sdfgi_enabled and not env.ssr_enabled, "SDFGI isolation")
	check(env.sdfgi_cascades == 4 and is_equal_approx(env.sdfgi_min_cell_size, 0.5), "landscape bounds")
	check(env.ssr_max_steps == initial.ssr_max_steps and env.ssr_depth_tolerance == initial.ssr_depth_tolerance, "SSR baseline while inactive")
	check(control.apply(env, Indirect.Mode.COMBINED), "combined apply")
	check(env.sdfgi_enabled and env.ssr_enabled, "combined active")
	var combined := _snapshot(env)
	check(control.apply(env, Indirect.Mode.COMBINED) and _snapshot(env) == combined, "idempotent combined")
	check(not control.apply(env, Indirect.Mode.SSR, false) and _snapshot(env) == combined, "unsupported switch leaves state")
	check(world.environment == env and env.sky == sky, "environment and sky identity")
	check(is_equal_approx(env.tonemap_exposure, 1.3) and is_equal_approx(env.ambient_light_energy, 0.72), "exposure and ambient energy untouched")
	check(env.ambient_light_color == Color(0.7, 0.8, 0.9) and is_equal_approx(env.ambient_light_sky_contribution, 0.36), "ambient color and sky unchanged")
	check(is_equal_approx(env.fog_density, 0.003) and env.background_mode == Environment.BG_SKY, "fog and background unchanged")
	# Director may change unrelated properties while the comparison is active.
	env.tonemap_exposure = 1.75
	env.ambient_light_energy = 0.9
	check(control.apply(env, Indirect.Mode.OFF), "OFF restores")
	check(_snapshot(env) == initial, "all effect properties exactly restored")
	check(world.environment == env and env.sky == sky and is_equal_approx(env.tonemap_exposure, 1.75)
		and is_equal_approx(env.ambient_light_energy, 0.9), "restore preserves live director changes")
	check(control.active_mode() == Indirect.Mode.OFF and control.restore(), "repeat restore")
	env.ssr_enabled = true
	env.sdfgi_enabled = true
	var enabled_baseline := _snapshot(env)
	check(control.apply(env, Indirect.Mode.SSR) and not env.sdfgi_enabled, "enabled baseline comparison")
	check(control.restore() and _snapshot(env) == enabled_baseline, "enabled baseline exactly restored")
	check(control.apply(other, Indirect.Mode.COMBINED) and control.restore(), "reusable with another environment")
	check(_snapshot(other) == other_initial, "second baseline restored")
	world.free()
	print("CINEMATIC INDIRECT "," ",checks-failures," passed, ",failures," failed")
	quit(1 if failures > 0 else 0)
