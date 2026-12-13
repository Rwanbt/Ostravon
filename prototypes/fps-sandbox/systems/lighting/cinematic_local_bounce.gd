extends RefCounted
## Authored diffuse bounce proxies, driven by incident solar/sky light.
## The collision envelopes are used only for static solar visibility, not GI.
const Collision=preload("res://labs/material_lab/industrial_playable_collision.gd")
const PATCHES=[
	{"at":Vector3(-1.6,0.22,3.8),"aim":Vector3(0.2,0.65,-0.75),"albedo":Color(0.56,0.50,0.43),"gain":0.64,"range":6.8},
	{"at":Vector3(1.7,0.22,2.7),"aim":Vector3(-0.2,0.68,-0.70),"albedo":Color(0.53,0.50,0.46),"gain":0.58,"range":6.0},
	{"at":Vector3(0.0,0.24,0.55),"aim":Vector3(0.0,0.85,-0.52),"albedo":Color(0.58,0.56,0.51),"gain":0.44,"range":4.6},
]
var _stage:Node3D
var _group:Node3D
var _lights:Array[SpotLight3D]=[]
var _visibility_boxes:Array[AABB]=[]
var _elapsed:=0.0
var _samples:Array[Dictionary]=[]

func active()->bool:
	return is_instance_valid(_group)

func start(stage:Node3D,desktop:bool)->bool:
	if active() or not desktop or not is_instance_valid(stage) or not stage.is_inside_tree() or stage.has_node("CinematicLocalBounce"): return false
	for spec in Collision.specifications():
		if spec.kind not in ["ground","walkway","boundary"]: _visibility_boxes.append(spec.bounds)
	_stage=stage
	_group=Node3D.new()
	_group.name="CinematicLocalBounce"
	stage.add_child(_group)
	for patch in PATCHES:
		var light:=SpotLight3D.new()
		light.name="DiffusePatch"
		light.position=patch.at
		light.light_energy=0.0
		light.light_specular=0.0
		light.light_volumetric_fog_energy=0.0
		light.spot_range=patch.range
		light.spot_angle=76.0
		light.spot_angle_attenuation=0.8
		light.shadow_enabled=true
		light.shadow_caster_mask&=~(1<<19)
		light.shadow_blur=1.5
		light.shadow_bias=0.035
		light.shadow_normal_bias=0.06
		_group.add_child(light,true)
		light.look_at_from_position(light.global_position,light.global_position+stage.global_basis*Vector3(patch.aim),Vector3.UP)
		_lights.append(light)
	_elapsed=1.0
	return true

static func visibility(origin:Vector3,direction:Vector3,boxes:Array[AABB])->float:
	if direction.y<=0.05: return 0.0
	for bounds in boxes:
		if bounds.intersects_ray(origin,direction)!=null: return 0.0
	return 1.0

## Pure bounded irradiance approximation. Colors are artist-selected patch
## reflectances; the energy values are engine units, not measured radiometry.
static func response(sun_color:Color,sky_color:Color,albedo:Color,sun_energy:float,sky_energy:float,elevation:float,visible:float,transmission:float,gain:float)->Dictionary:
	var direct:=clampf(sun_energy,0.0,3.0)*clampf(elevation,0.0,1.0)*clampf(visible,0.0,1.0)*clampf(transmission,0.0,1.0)
	var diffuse:=clampf(sky_energy,0.0,1.5)*0.20
	var reflected:=Color((sun_color.r*direct+sky_color.r*diffuse)*albedo.r,(sun_color.g*direct+sky_color.g*diffuse)*albedo.g,(sun_color.b*direct+sky_color.b*diffuse)*albedo.b)
	var peak:=maxf(reflected.r,maxf(reflected.g,reflected.b))
	return {"energy":clampf(peak*gain,0.0,0.52),"color":Color(reflected.r/maxf(peak,0.00001),reflected.g/maxf(peak,0.00001),reflected.b/maxf(peak,0.00001)),"direct":direct,"diffuse":diffuse}

func tick(delta:float,sun:DirectionalLight3D,env:Environment,clouds:RefCounted)->void:
	if not active() or not is_instance_valid(sun) or env==null or not is_finite(delta) or delta<0.0: return
	_elapsed+=delta
	if _elapsed<0.1: return
	var dt:=_elapsed
	_elapsed=0.0
	var direction:=sun.global_basis.z.normalized()
	var local_direction:=(_stage.global_basis.inverse()*direction).normalized()
	_samples.clear()
	for i in PATCHES.size():
		var patch:Dictionary=PATCHES[i]
		var visible:=0.0
		var transmission:=0.0
		for offset in [Vector3(-0.55,0,0),Vector3.ZERO,Vector3(0.55,0,0)]:
			var at:Vector3=patch.at+offset
			visible+=visibility(at,local_direction,_visibility_boxes)/3.0
			var opacity:=0.0
			if clouds!=null and clouds.active and clouds.shadows_enabled:
				var density:float=clouds.projected_density(_stage.to_global(at))
				opacity=smoothstep(0.0,0.25,density-(1.0-float(clouds.state().coverage)))
			transmission+=(1.0-0.85*opacity)/3.0
		var target:=response(sun.light_color,env.ambient_light_color,patch.albedo,sun.light_energy,env.ambient_light_energy,direction.y,visible,transmission,patch.gain)
		var weight:=1.0-exp(-dt*5.0)
		var light:=_lights[i]
		light.light_color=light.light_color.lerp(target.color,weight)
		light.light_energy=lerpf(light.light_energy,target.energy,weight)
		_samples.append({"visible":visible,"transmission":transmission,"target":target.energy,"energy":light.light_energy})

func state()->Dictionary:
	return {"active":active(),"lights":_lights.size(),"patches":_samples.duplicate(true)}

func restore()->void:
	if active(): _group.free()
	_group=null
	_stage=null
	_lights.clear()
	_visibility_boxes.clear()
	_samples.clear()
