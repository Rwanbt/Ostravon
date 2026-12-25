extends RefCounted
## Original cloud review. The visible volume and direct terrain treatment share
## one linear periodic density field and the same wind phase.
const Field=preload("res://systems/lighting/cinematic_cloud_field.gd")
const Volume=preload("res://systems/lighting/cinematic_cloud_volume.gd")
const CloudProjection=preload("res://systems/lighting/cinematic_cloud_projection.gd")
const MobileSky=preload("res://systems/lighting/cinematic_cloud_sky_mobile.gdshader")
const SkyShader=preload("res://systems/lighting/cinematic_cloud_sky.gdshader")
const NativeShadow=preload("res://systems/lighting/cinematic_cloud_native_shadow.gd")
const TerrainCloud=preload("res://systems/lighting/cinematic_cloud_terrain.gd")
const SolarAtlas=preload("res://systems/lighting/cinematic_cloud_solar_atlas.gd")
const PERIOD:=1600.0
const BASE:=160.0
const THICKNESS:=100.0
const ATM_PERIOD:=9600.0
const ATM_BASE:=720.0
const ATM_THICKNESS:=360.0
const WIND:=Vector2(7.0,-3.0)
const COVERAGE:=[0.43,0.73,0.52]
var active:=false
var native_shadow:=NativeShadow.new()
var _native_enabled:=false
var shadows_enabled:=true
var animation_enabled:=true
var wind:=WIND
var render_steps:=16
var adaptive_sampling_scale:=1.0
var refined_shape:=false
var shape_mode:=0
var _volume_texture:ImageTexture3D
var projection:=CloudProjection.new()
var cached_projection:=true
var soft_projection:=false
## Opt-in solar transmission cache for the atmospheric sculpted mode (4).
var solar_atlas:=SolarAtlas.new()
var solar_atlas_enabled:=false
## Opt-in quarter-resolution visible cloud march (C8.7); same shader otherwise.
var quarter_resolution:=false
var _quarter_shader:Shader
var cinematic_scatter:=false
var _physical:Sky
var _sky:Sky
var _material:ShaderMaterial
var _terrain:MeshInstance3D
var _terrain_original:ShaderMaterial
var _terrain_material:ShaderMaterial
var _field:Image
var _field_hash: String
var _texture:ImageTexture
var _atmospheric_field:Image
var _atmospheric_texture:ImageTexture
var _atmospheric_hash:String
var _env:Environment
var _sun:DirectionalLight3D
var _parent:Node3D
var _time:=0.0
var _interval:=0.0
var _coverage:=0.43
var _phase:=Vector2.ZERO
var _desktop:=true
var _camera_origin:=Vector3.ZERO

func period_m()->float: return ATM_PERIOD if shape_mode==4 else PERIOD
func base_m()->float: return ATM_BASE if shape_mode==4 else BASE
func thickness_m()->float: return ATM_THICKNESS if shape_mode==4 else THICKNESS
func altitude_m()->float: return base_m()+thickness_m()*0.5
func _active_texture()->ImageTexture: return _atmospheric_texture if shape_mode==4 else _texture
func _active_field()->Image: return _atmospheric_field if shape_mode==4 else _field
func _active_hash()->String: return _atmospheric_hash if shape_mode==4 else _field_hash

func start(parent:Node3D,env:Environment,sun:DirectionalLight3D,desktop:bool)->bool:
	if active or not is_instance_valid(parent) or not is_instance_valid(sun) or env==null or env.sky==null:
		return false
	if _texture==null:
		_field=Field.generate(2026)
		if _field==null or _field.is_empty(): return false
		_texture=ImageTexture.create_from_image(_field)
		var hash_ctx:=HashingContext.new()
		hash_ctx.start(HashingContext.HASH_SHA256)
		hash_ctx.update(_field.get_data())
		_field_hash=hash_ctx.finish().hex_encode()
	_env=env
	_sun=sun
	_parent=parent
	_desktop=desktop
	if not desktop:
		refined_shape=false
		shape_mode=0
	_physical=env.sky
	_sky=Sky.new()
	_sky.resource_local_to_scene=true
	_sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL
	_sky.radiance_size=Sky.RADIANCE_SIZE_128 if desktop else Sky.RADIANCE_SIZE_64
	_material=ShaderMaterial.new()
	_material.shader=(_quarter_sky() if quarter_resolution else SkyShader) if desktop else MobileSky
	_apply_sky_geometry()
	if desktop:
		_material.set_shader_parameter("cloud_steps",render_steps)
		_material.set_shader_parameter("cloud_adaptive_sampling_scale",adaptive_sampling_scale)
		_material.set_shader_parameter("cloud_refined_shape",refined_shape)
		_material.set_shader_parameter("cloud_volume_shape",shape_mode>=2)
		_material.set_shader_parameter("cloud_sculpted_volume",shape_mode>=3)
		_material.set_shader_parameter("cloud_cinematic_scatter",cinematic_scatter)
		if _volume_texture!=null: _material.set_shader_parameter("cloud_volume",_volume_texture)
	_material.set_shader_parameter("cloud_camera_origin",_camera_origin)
	_sky.sky_material=_material
	active=true
	_set_phase()
	env.sky=_sky
	return true

## Called immediately before the director reapplies native physical sky settings.
func restore_physical()->void:
	if active and _env!=null:
		_env.sky=_physical

## Called after native profile application, reusing the same cloud material.
func reapply(_profile:Dictionary)->void:
	if not active: return
	if _env.sky!=_sky: _physical=_env.sky
	_env.sky=_sky
	var sun_dir:=_sun.global_basis.z.normalized()
	_material.set_shader_parameter("cloud_sun_direction",sun_dir)
	_material.set_shader_parameter("sky_energy",1.25)
	_material.set_shader_parameter("cloud_coverage",_coverage)
	_material.set_shader_parameter("cloud_strength",1.0)
	_update_terrain()

func set_coverage(value:float)->bool:
	if not is_finite(value) or value<0.0 or value>1.0: return false
	_coverage=value
	if active:
		_material.set_shader_parameter("cloud_coverage",value)
		_update_terrain()
	return true

func set_time(seconds:float)->bool:
	if not is_finite(seconds) or seconds<0.0: return false
	_time=seconds
	_set_phase()
	return true

func set_wind(value:Vector2)->bool:
	if not value.is_finite() or absf(value.x)>20.0 or absf(value.y)>20.0: return false
	wind=value
	_set_phase()
	return true

func set_render_steps(value:int)->bool:
	if value not in [8,12,16,24]: return false
	render_steps=value
	if active and _desktop: _material.set_shader_parameter("cloud_steps",value)
	return true

func set_adaptive_sampling_scale(value:float)->bool:
	if not is_finite(value) or value<1.0/3.0-0.000001 or value>1.0: return false
	adaptive_sampling_scale=value
	if active and _desktop: _material.set_shader_parameter("cloud_adaptive_sampling_scale",value)
	return true

func tick(delta:float,camera_position:Vector3=Vector3.ZERO)->void:
	if not active or not is_finite(delta) or delta<0.0 or not camera_position.is_finite(): return
	if shape_mode>=2 and cached_projection:
		_sync_projection()
	if solar_atlas_enabled:
		_sync_solar_atlas()
	if animation_enabled: _time+=delta
	_interval+=delta
	# Bound radiance invalidation instead of coupling it to every camera frame.
	if _interval>=0.25:
		_interval=0.0
		if _native_enabled:
			native_shadow.recenter(Vector2(camera_position.x,camera_position.z))
		if _camera_origin.distance_to(camera_position)>0.75:
			_camera_origin=camera_position
			_material.set_shader_parameter("cloud_camera_origin",_camera_origin)
		if animation_enabled: _set_phase()

func _set_phase()->void:
	_phase=Field.wind_phase(wind,_time,period_m())
	if active:
		_material.set_shader_parameter("cloud_phase",_phase)
		_update_terrain()

func set_shadows(enabled:bool)->void:
	shadows_enabled=enabled
	_update_terrain()

func set_refined_shape(enabled:bool)->bool:
	return set_shape_mode(1 if enabled else 0)

func _ensure_atmospheric()->bool:
	if _atmospheric_texture!=null: return true
	if _field==null: _field=Field.generate(2026)
	_atmospheric_field=Field.atmospheric_field(_field)
	if _atmospheric_field==null: return false
	_atmospheric_texture=ImageTexture.create_from_image(_atmospheric_field)
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(_atmospheric_field.get_data())
	_atmospheric_hash=ctx.finish().hex_encode()
	return _atmospheric_texture!=null

func _apply_sky_geometry()->void:
	_material.set_shader_parameter("cloud_field",_active_texture())
	_material.set_shader_parameter("cloud_period_m",period_m())
	_material.set_shader_parameter("cloud_base_m",base_m())
	_material.set_shader_parameter("cloud_thickness_m",thickness_m())
	if _desktop: _material.set_shader_parameter("cloud_atmospheric_volume",shape_mode==4)

func set_shape_mode(mode:int)->bool:
	if mode<0 or mode>4 or (mode>0 and not _desktop): return false
	# The original field is created on start. A preselected mode can be
	# initialized at first start without requiring the scene to be active.
	if mode==4 and not _ensure_atmospheric(): return false
	if mode>=2 and _volume_texture==null:
		var texture:=ImageTexture3D.new()
		if texture.create(Image.FORMAT_R8,Volume.SIZE,Volume.SIZE,Volume.SIZE,false,Volume.generate())!=OK: return false
		_volume_texture=texture
	if active and _native_enabled:
		var texture:=_atmospheric_texture if mode==4 else _texture
		var period:=ATM_PERIOD if mode==4 else PERIOD
		var altitude:=ATM_BASE+ATM_THICKNESS*0.5 if mode==4 else BASE+THICKNESS*0.5
		if not native_shadow.set_geometry(texture,period,altitude): return false
	shape_mode=mode
	refined_shape=mode>0
	if active and _desktop:
		_material.set_shader_parameter("cloud_refined_shape",refined_shape)
		_material.set_shader_parameter("cloud_volume_shape",mode>=2)
		_material.set_shader_parameter("cloud_sculpted_volume",mode>=3)
		_apply_sky_geometry()
		if mode>=2: _material.set_shader_parameter("cloud_volume",_volume_texture)
		_sync_volume_shadow()
	_set_phase()
	return true

func _sync_volume_shadow()->void:
	if _native_enabled:
		native_shadow.set_volume(_volume_texture if shape_mode>=2 else null,base_m(),thickness_m(),shape_mode>=3,shape_mode==4)
	_sync_projection()
	_sync_solar_atlas()

func set_cached_projection(enabled:bool)->void:
	cached_projection=enabled
	_sync_projection()

func set_soft_projection(enabled:bool)->void:
	soft_projection=enabled
	native_shadow.set_soft_projection(enabled)

func set_cinematic_scatter(enabled:bool)->void:
	cinematic_scatter=enabled and _desktop
	if active and _desktop: _material.set_shader_parameter("cloud_cinematic_scatter",cinematic_scatter)

func _sync_projection()->void:
	if not active: return
	if shape_mode>=2 and cached_projection and _desktop and _volume_texture!=null:
		# A published opacity tile from another density model is invalid.
		# Drop it before changing the bake; native shadows use the new live
		# density until the matching tile is published.
		if projection.active() and (projection.state().sculpted!=(shape_mode>=3) or projection.state().atmospheric!=(shape_mode==4)):
			if _native_enabled: native_shadow.set_projection(null)
			if _terrain_material!=null: _terrain_material.set_shader_parameter("cloud_projection",null)
			projection.stop()
		if not projection.active():
			if not projection.published.is_connected(_publish_projection): projection.published.connect(_publish_projection)
			projection.start(_parent,_active_texture(),_volume_texture,period_m(),base_m(),thickness_m(),shape_mode>=3,shape_mode==4)
		projection.update(_sun.global_basis.z.normalized(),_coverage)
	else:
		if _native_enabled: native_shadow.set_projection(null)
		if _terrain_material!=null: _terrain_material.set_shader_parameter("cloud_projection",null)
		projection.stop()
	_publish_projection()

## Publish coherent bake immediately, even when the director is frozen.
## No rebake, no simulation advance, and no render readback.
func _publish_projection()->void:
	if not active: return
	var map:=projection.texture()
	if _native_enabled: native_shadow.set_projection(map,projection.published_sun())
	if _terrain_material!=null:
		for pair in [["cloud_cached_projection",map!=null],["cloud_projection",map],["cloud_projection_sun",projection.published_sun()],["cloud_base_m",base_m()]]:
			if _terrain_material.get_shader_parameter(pair[0])!=pair[1]:
				_terrain_material.set_shader_parameter(pair[0],pair[1])

func set_quarter_resolution(enabled:bool)->bool:
	if enabled and active and not _desktop: return false
	quarter_resolution=enabled
	if active and _desktop: _material.shader=_quarter_sky() if enabled else SkyShader
	return true

# Derived from the production sky so both variants can never diverge; only the
# render pass selection changes. See CINEMATIC_LIGHTING_ROADMAP.md C8.7.
func _quarter_sky()->Shader:
	if _quarter_shader==null:
		_quarter_shader=Shader.new()
		_quarter_shader.code=SkyShader.code.replace("use_half_res_pass","use_quarter_res_pass").replace("AT_HALF_RES_PASS","AT_QUARTER_RES_PASS").replace("HALF_RES_COLOR","QUARTER_RES_COLOR")
	return _quarter_shader

func set_solar_atlas(enabled:bool)->bool:
	if enabled and not _desktop: return false
	solar_atlas_enabled=enabled
	_sync_solar_atlas()
	return true

func _sync_solar_atlas()->void:
	if not active: return
	if solar_atlas_enabled and _desktop and shape_mode==4 and _volume_texture!=null:
		if not solar_atlas.active():
			if not solar_atlas.published.is_connected(_publish_solar_atlas): solar_atlas.published.connect(_publish_solar_atlas)
			solar_atlas.start(_parent,_active_texture(),_volume_texture,period_m(),base_m(),thickness_m())
		solar_atlas.update(_sun.global_basis.z.normalized(),_coverage)
	else:
		solar_atlas.stop()
	_publish_solar_atlas()

## The sky samples the atlas only while it matches the current sun and
## coverage; otherwise it keeps the exact integral (no stale lighting).
func _publish_solar_atlas()->void:
	if not active or not _desktop: return
	var use:=solar_atlas.current()
	var map:=solar_atlas.texture() if use else null
	for pair in [["cloud_solar_atlas_enabled",use],["solar_atlas",map],["solar_atlas_size",Vector2(SolarAtlas.SIZE)],["solar_page_resolution",float(SolarAtlas.PAGE)],["solar_slices",float(SolarAtlas.SLICES)],["solar_columns",float(SolarAtlas.COLUMNS)]]:
		if _material.get_shader_parameter(pair[0])!=pair[1]:
			_material.set_shader_parameter(pair[0],pair[1])

func attach_native(terrain_height:Callable,center:Vector2)->bool:
	if not active: return false
	if _native_enabled: return true
	_restore_terrain()
	if not native_shadow.start(_parent,_active_texture(),period_m(),altitude_m(),terrain_height,center,3,1<<19):
		return false
	_native_enabled=true
	_sync_volume_shadow()
	_update_terrain()
	return true

func attach_terrain(mesh:MeshInstance3D)->bool:
	if not active or not is_instance_valid(mesh): return false
	if _native_enabled:
		native_shadow.stop()
		_native_enabled=false
	if _terrain==mesh and _terrain_material!=null: return true
	_restore_terrain()
	var base:=mesh.material_override as ShaderMaterial
	var variant:=TerrainCloud.create(base,_active_texture())
	if variant==null: return false
	_terrain=mesh
	_terrain_original=base
	_terrain_material=variant
	_update_terrain()
	mesh.material_override=variant
	return true

func _update_terrain()->void:
	if _native_enabled and active:
		native_shadow.update(_sun.global_basis.z.normalized(),_coverage,_phase,shadows_enabled)
	_sync_projection()
	_sync_solar_atlas()
	if _terrain_material==null or not active: return
	_terrain_material.set_shader_parameter("cloud_field",_active_texture())
	_terrain_material.set_shader_parameter("cloud_period_m",period_m())
	_terrain_material.set_shader_parameter("cloud_altitude_m",altitude_m())
	_terrain_material.set_shader_parameter("cloud_sun_direction",_sun.global_basis.z.normalized())
	_terrain_material.set_shader_parameter("cloud_coverage",_coverage)
	_terrain_material.set_shader_parameter("cloud_phase",_phase)
	_terrain_material.set_shader_parameter("cloud_shadow_strength",0.85 if shadows_enabled else 0.0)

func _restore_terrain()->void:
	if is_instance_valid(_terrain) and _terrain.material_override==_terrain_material:
		_terrain.material_override=_terrain_original
	_terrain=null
	_terrain_original=null
	_terrain_material=null

func state()->Dictionary:
	return {"active":active,"shadows":shadows_enabled,"animation":animation_enabled,
		"refined_shape":refined_shape,
		"shape_mode":shape_mode,
		"projection":projection.state(),
		"solar_atlas_enabled":solar_atlas_enabled,"quarter_resolution":quarter_resolution,"solar_atlas":solar_atlas.state(),
		"time":_time,"phase":_phase,"coverage":_coverage,"altitude":altitude_m(),"period":period_m(),"base":base_m(),"thickness":thickness_m(),
		"field_sha256":_active_hash(),"native":native_shadow.state()}

func projected_density(p:Vector3)->float:
	if not active: return 0.0
	return Field.sample_shadow(_active_field(),p,_sun.global_basis.z.normalized(),altitude_m(),period_m(),_phase)

func stop()->void:
	if not active: return
	restore_physical()
	native_shadow.stop()
	if projection.published.is_connected(_publish_projection): projection.published.disconnect(_publish_projection)
	projection.stop()
	if solar_atlas.published.is_connected(_publish_solar_atlas): solar_atlas.published.disconnect(_publish_solar_atlas)
	solar_atlas.stop()
	_native_enabled=false
	_restore_terrain()
	_material=null
	_sky=null
	_physical=null
	_env=null
	_sun=null
	_parent=null
	active=false
