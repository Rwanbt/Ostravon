extends RefCounted
## Local statistical impact field. One draw, no per-frame CPU collision queries.
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const InstanceBatch=preload("res://systems/lighting/cinematic_instance_batch.gd")
const SHADER=preload("res://systems/lighting/cinematic_splash.gdshader")
const GRIDS:=[16,24,32]
const PARTICLES_PER_EVENT:=3
const PERIOD:=32.0
const RADIUS:=8.0
var _node:MultiMeshInstance3D
var _material:ShaderMaterial
var _grid:=24
var _rate:=0.0
var _enabled:=false
var _animated:=true
var _phase:=0.0
var _height_map:ImageTexture

static func ground_height(p:Vector2)->float:
	# Exact near-grid triangle interpolation (same diagonal as build_mesh).
	var cell:=p.floor()
	var f:=p-cell
	var b:=Terrain.height_at(cell.x+1,cell.y)
	var d:=Terrain.height_at(cell.x,cell.y+1)
	if f.x+f.y<=1.0:
		return Terrain.height_at(cell.x,cell.y)*(1.0-f.x-f.y)+b*f.x+d*f.y
	return Terrain.height_at(cell.x+1,cell.y+1)*(f.x+f.y-1.0)+b*(1.0-f.y)+d*(1.0-f.x)

func start(parent:Node3D)->bool:
	if is_instance_valid(_node) or not is_instance_valid(parent): return false
	_node=MultiMeshInstance3D.new()
	_node.name="CinematicSplash"
	_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=quad
	mm.visible_instance_count=0
	_node.multimesh=mm
	_node.custom_aabb=AABB(Vector3(-52,-10,-52),Vector3(104,100,104))
	_material=ShaderMaterial.new()
	_material.shader=SHADER
	_node.material_override=_material
	parent.add_child(_node)
	_node.hide()
	return true

func configure(enabled:bool,rate:float,grid:int,wetness:float,strength:float,wind:Vector2,speed:float,shelter:bool,snow:float,animated:bool,phase:float,restore_phase:bool)->bool:
	if not is_instance_valid(_node) or grid not in GRIDS or not wind.is_finite() or not is_finite(speed) or speed<4.0 or speed>12.0: return false
	for value in [rate,wetness,strength,snow]:
		if not is_finite(value) or value<0.0 or value>1.0: return false
	if not is_finite(phase): return false
	_enabled=enabled
	_rate=rate
	_grid=grid
	_animated=animated
	if restore_phase: _phase=fposmod(phase,PERIOD)
	var active:=enabled and rate>0.0 and strength>0.0
	if active and _height_map==null:
		var image:=Image.create_empty(101,101,false,Image.FORMAT_RF)
		for z in 101:
			for x in 101: image.set_pixel(x,z,Color(Terrain.height_at(x-50,z-50),0,0))
		_height_map=ImageTexture.create_from_image(image)
		_material.set_shader_parameter("impact_heights",_height_map)
	InstanceBatch.resize(_node.multimesh,grid*grid*PARTICLES_PER_EVENT if enabled else 0)
	_node.multimesh.visible_instance_count=grid*grid*PARTICLES_PER_EVENT if active else 0
	_node.visible=active
	for pair in [["impact_grid",grid],["impact_rate",rate],["impact_wetness",wetness],["impact_strength",strength],["impact_wind",wind],["impact_speed",speed],["impact_shelter",shelter],["impact_snow",snow],["impact_phase",_phase]]:
		_material.set_shader_parameter(pair[0],pair[1])
	return true

func set_surface(wetness:float,snow:float)->void:
	if _material==null: return
	_material.set_shader_parameter("impact_wetness",clampf(wetness,0.0,1.0))
	_material.set_shader_parameter("impact_snow",clampf(snow,0.0,1.0))

func set_light(sun:DirectionalLight3D,env:Environment)->void:
	if _material==null or env==null: return
	var sky:=env.ambient_light_color.srgb_to_linear()
	var key:=sun.light_color.srgb_to_linear()
	var light:=Vector3(sky.r,sky.g,sky.b)*clampf(env.ambient_light_energy,0.0,2.0)*0.75+Vector3(key.r,key.g,key.b)*clampf(sun.light_energy,0.0,3.0)*0.24
	_material.set_shader_parameter("impact_light",light.clamp(Vector3.ZERO,Vector3.ONE*1.4))

func tick(delta:float,position:Vector3)->void:
	if not is_instance_valid(_node) or not _node.visible or not is_finite(delta) or delta<0.0 or not position.is_finite(): return
	if _animated: _phase=fposmod(_phase+delta,PERIOD)
	_material.set_shader_parameter("impact_phase",_phase)
	_material.set_shader_parameter("impact_center",position)

func state()->Dictionary:
	return {"active":is_instance_valid(_node) and _node.visible,"slots":_node.multimesh.visible_instance_count if is_instance_valid(_node) else 0,"capacity":_node.multimesh.instance_count if is_instance_valid(_node) else 0,"grid":_grid,"phase":_phase,"height_ready":_height_map!=null}

func stop()->void:
	if is_instance_valid(_node): _node.free()
	_node=null
	_material=null
	_height_map=null
	_phase=0.0
