extends RefCounted
## Bounded local rain volume, rendered by one MultiMesh batch. No collision or
## gameplay authority. Roof intersection matches the static laboratory canopy.
const InstanceBatch=preload("res://systems/lighting/cinematic_instance_batch.gd")
const SHADER=preload("res://systems/lighting/cinematic_rain.gdshader")
const MAX_DROPS:=16384
const QUALITIES:=[2048,8192,16384]
const EXTENT:=Vector3(28,16,28)
var _node:MultiMeshInstance3D
var _material:ShaderMaterial
var _time:=0.0
var _travel:=Vector2.ZERO
var _fall:=0.0
var _rate:=0.0
var _quality:=8192
var _wind:=Vector2.ZERO
var _speed:=7.0
var _opacity:=0.55
var _shelter:=true
var _enabled:=false
var _light:=Vector3(-1,-1,-1)

func _precipitation_shader()->Shader: return SHADER
func _precipitation_name()->String: return "CinematicRain"
func _speed_bounds()->Vector2: return Vector2(4.0,12.0)

func start(parent:Node3D)->bool:
	if is_instance_valid(_node) or not is_instance_valid(parent): return false
	_node=MultiMeshInstance3D.new()
	_node.name=_precipitation_name()
	_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	var mesh:=MultiMesh.new()
	mesh.transform_format=MultiMesh.TRANSFORM_3D
	mesh.mesh=quad
	mesh.visible_instance_count=0
	_node.multimesh=mesh
	# The vertex shader generates positions in view space; use a broad bound
	# only for this local lab draw, with shadows and GI explicitly disabled.
	_node.custom_aabb=AABB(Vector3(-900,-100,-900),Vector3(1800,300,1800))
	_material=ShaderMaterial.new()
	_material.shader=_precipitation_shader()
	_material.set_shader_parameter("rain_extent",EXTENT)
	_node.material_override=_material
	parent.add_child(_node)
	_node.hide()
	return true

func configure(enabled:bool,rate:float,quality:int,wind:Vector2,speed:float,opacity:float,shelter:bool)->bool:
	if not is_instance_valid(_node) or not is_finite(rate) or rate<0.0 or rate>1.0 or quality not in QUALITIES or not wind.is_finite() or not is_finite(speed) or speed<_speed_bounds().x or speed>_speed_bounds().y or not is_finite(opacity) or opacity<0.0 or opacity>1.0: return false
	_enabled=enabled
	_rate=rate
	_quality=quality
	_wind=wind
	_speed=speed
	_opacity=opacity
	_shelter=shelter
	InstanceBatch.resize(_node.multimesh,quality if enabled else 0)
	_node.multimesh.visible_instance_count=roundi(rate*quality) if enabled else 0
	_node.visible=enabled and _node.multimesh.visible_instance_count>0
	_material.set_shader_parameter("rain_wind",wind)
	_material.set_shader_parameter("rain_speed",speed)
	_material.set_shader_parameter("rain_opacity",opacity)
	_material.set_shader_parameter("rain_shelter",shelter)
	return true

func tick(delta:float,position:Vector3)->void:
	if not is_instance_valid(_node) or not _node.visible or not is_finite(delta) or delta<0.0 or not position.is_finite(): return
	_time+=delta
	_travel=(_travel+_wind*delta).posmod(EXTENT.x)
	_fall+=_speed*delta
	_material.set_shader_parameter("rain_travel",_travel)
	_material.set_shader_parameter("rain_fall",_fall)
	_material.set_shader_parameter("rain_origin",position-Vector3(EXTENT.x*0.5,5.0,EXTENT.z*0.5))

## Bounded approximation of diffuse sky and direct sunlight scattering.
## The inputs are Godot lighting units, not radiometric measurements.
func set_light(sun:DirectionalLight3D,env:Environment)->void:
	if not is_instance_valid(_node) or not is_instance_valid(sun) or env==null: return
	var sky:=env.ambient_light_color.srgb_to_linear()
	var key:=sun.light_color.srgb_to_linear()
	var value:=Vector3(sky.r,sky.g,sky.b)*clampf(env.ambient_light_energy,0.0,2.0)*0.75+Vector3(key.r,key.g,key.b)*clampf(sun.light_energy,0.0,3.0)*0.24
	value=value.clamp(Vector3.ZERO,Vector3.ONE*1.4)
	if value.is_equal_approx(_light): return
	_light=value
	_material.set_shader_parameter("rain_light",value)

static func roof_blocks(point:Vector3,velocity:Vector3)->bool:
	if point.y>=4.18 or velocity.y>=0.0: return false
	var upstream:=point-velocity*((4.18-point.y)/(-velocity.y))
	return absf(upstream.x)<5.0 and absf(upstream.z+0.3)<2.2

func state()->Dictionary:
	return {"active":is_instance_valid(_node) and _node.visible,"count":_node.multimesh.visible_instance_count if is_instance_valid(_node) else 0,"capacity":_node.multimesh.instance_count if is_instance_valid(_node) else 0,"quality":_quality,"rate":_rate,"wind":_wind,"speed":_speed,"shelter":_shelter,"time":_time}

func stop()->void:
	if is_instance_valid(_node): _node.free()
	_node=null
	_material=null
	_time=0.0
	_travel=Vector2.ZERO
	_fall=0.0
	_light=Vector3(-1,-1,-1)
