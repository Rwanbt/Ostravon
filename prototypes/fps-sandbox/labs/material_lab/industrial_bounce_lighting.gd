extends RefCounted
## Desktop-only opt-in SDFGI/SSR comparison. Reference environment remains untouched.
## Keep one world and one environment, no repeatedly recreated reflection probes.
static func apply(sun:DirectionalLight3D, enabled:bool)->bool:
	if not is_instance_valid(sun) or sun.get_parent()==null:
		return false
	var world:WorldEnvironment
	for child in sun.get_parent().get_children():
		if child is WorldEnvironment:
			world=child
			break
	if world==null or world.environment==null:
		return false
	if not sun.has_meta("industrial_reference_env"):
		sun.set_meta("industrial_reference_env",world.environment)
	var reference:Environment=sun.get_meta("industrial_reference_env")
	if not enabled:
		world.environment=reference
		return true
	if RenderingServer.get_current_rendering_method()!="forward_plus":
		return false
	var env:Environment=reference.duplicate(false)
	env.sdfgi_enabled=true
	env.sdfgi_cascades=3
	env.sdfgi_min_cell_size=0.15
	env.sdfgi_use_occlusion=true
	env.sdfgi_read_sky_light=true
	env.sdfgi_bounce_feedback=0.35
	env.sdfgi_energy=0.85
	env.ssr_enabled=true
	env.ssr_max_steps=64
	env.ssr_depth_tolerance=0.12
	# Lower uniform fill when GI provides spatially varying bounce light.
	env.ambient_light_energy=0.50
	env.ssao_intensity=0.45
	world.environment=env
	return true
