extends RefCounted
## Opt-in desktop review lighting. No changes to global project settings.
## Captures a local reflection environment; indirect screen-space light
## is explicitly experimental and not a substitute for full GI.
static func apply(sun: DirectionalLight3D, profile: int) -> bool:
	if sun==null or profile not in [0,1,2]:
		return false
	var parent:=sun.get_parent()
	if parent==null:
		return false
	var world: WorldEnvironment
	for node in parent.get_children():
		if node is WorldEnvironment:
			world=node
			break
	if world==null or world.environment==null:
		return false
	if not sun.has_meta("review_original_environment"):
		sun.set_meta("review_original_environment",world.environment)
		sun.set_meta("review_original_rotation",sun.rotation_degrees)
		sun.set_meta("review_original_energy",sun.light_energy)
		sun.set_meta("review_original_color",sun.light_color)
		sun.set_meta("review_original_angular",sun.light_angular_distance)
	var prior:=parent.get_node_or_null("RealismReflectionProbe")
	if prior!=null:
		parent.remove_child(prior)
		prior.free()
	world.environment=sun.get_meta("review_original_environment")
	sun.rotation_degrees=sun.get_meta("review_original_rotation")
	sun.light_energy=sun.get_meta("review_original_energy")
	sun.light_color=sun.get_meta("review_original_color")
	sun.light_angular_distance=sun.get_meta("review_original_angular")
	if profile==0:
		return true
	var env:=world.environment.duplicate(false) as Environment
	var sky:=Sky.new()
	var atmosphere:=PhysicalSkyMaterial.new()
	atmosphere.turbidity=3.0
	atmosphere.rayleigh_coefficient=2.0
	atmosphere.mie_coefficient=0.005
	atmosphere.energy_multiplier=1.2
	sky.sky_material=atmosphere
	env.sky=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color(0.75,0.82,0.94) if profile==1 else Color(0.68,0.76,0.88)
	env.ambient_light_energy=0.72 if profile==1 else 0.63
	env.ambient_light_sky_contribution=0.35
	env.reflected_light_source=2 # Environment enum: Sky.
	env.ssao_intensity=0.55
	env.ssil_enabled=true
	env.ssil_radius=1.5
	env.ssil_intensity=0.7
	world.environment=env
	sun.rotation_degrees=Vector3(-32,-32,0) if profile==1 else Vector3(-17,-62,0)
	sun.light_color=Color(1.0,0.97,0.91) if profile==1 else Color(1.0,0.90,0.77)
	sun.light_energy=1.65 if profile==1 else 1.55
	sun.light_angular_distance=1.4
	var reflection:=ReflectionProbe.new()
	reflection.name="RealismReflectionProbe"
	reflection.size=Vector3(14,8,12)
	reflection.position=Vector3(0.7,2.1,2.1)
	reflection.intensity=0.9
	reflection.blend_distance=1.5
	reflection.max_distance=28.0
	reflection.enable_shadows=true
	# On-demand static probe; replacing it when mode changes refreshes capture.
	parent.add_child(reflection)
	return true
