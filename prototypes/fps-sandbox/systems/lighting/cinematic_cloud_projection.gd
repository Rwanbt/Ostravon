extends RefCounted
## A phase-independent optical opacity tile. Rebuild only for sun/coverage changes.
const SHADER=preload("res://systems/lighting/cinematic_cloud_projection.gdshader")
const SIZE:=512
## Emitted only after the front texture and matching sun/coverage are published.
signal published
var _viewports:Array[SubViewport]=[]
var _materials:Array[ShaderMaterial]=[]
var _rects:Array[ColorRect]=[]
var _front:=-1
var _back:=0
var _published_sun:=Vector3.ZERO
var _published_coverage:=-1.0
var _sun:=Vector3.ZERO
var _coverage:=-1.0
var _job_sun:=Vector3.ZERO
var _job_coverage:=-1.0
var _strips:=1
var _job_strips:=1
var _strip:=0
var _jobs:=0
var _dirty:=false
var _ready:=false
var _updates:=0
var _completed:=0
var _sculpted:=false
var _atmospheric:=false
var _period:=0.0
var _base:=0.0
var _thickness:=0.0

func start(parent:Node,field:Texture2D,volume:Texture3D,period:float,base:float,thickness:float,sculpted:bool=false,atmospheric:bool=false)->bool:
	if active() or not is_instance_valid(parent) or field==null or volume==null or period<=0.0 or thickness<=0.0: return false
	_sculpted=sculpted
	_atmospheric=atmospheric
	_period=period
	_base=base
	_thickness=thickness
	for i in 2:
		var viewport:=SubViewport.new()
		viewport.name="CinematicCloudOpticalProjection%d"%i
		viewport.size=Vector2i(SIZE,SIZE)
		viewport.disable_3d=true
		viewport.use_hdr_2d=true
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		parent.add_child(viewport)
		var rect:=ColorRect.new()
		rect.size=Vector2(SIZE,SIZE)
		rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var material:=ShaderMaterial.new()
		material.shader=SHADER
		for pair in [["cloud_field",field],["cloud_volume",volume],["cloud_period_m",period],["cloud_base_m",base],["cloud_thickness_m",thickness],["cloud_sculpted_volume",sculpted],["cloud_atmospheric_volume",atmospheric]]:
			material.set_shader_parameter(pair[0],pair[1])
		rect.material=material
		viewport.add_child(rect)
		_viewports.append(viewport)
		_materials.append(material)
		_rects.append(rect)
	return true

## The first bake remains immediate. Later bakes spread over 1/2/4/8 frames.
func set_strips(count:int)->bool:
	if count not in [1,2,4,8] or _dirty: return false
	_strips=count
	return true

func active()->bool:
	return _viewports.size()==2 and is_instance_valid(_viewports[0]) and is_instance_valid(_viewports[1])

func update(sun:Vector3,coverage:float)->bool:
	if not active() or not sun.is_finite() or not is_finite(coverage) or coverage<0.0 or coverage>1.0 or sun.is_zero_approx(): return false
	sun=sun.normalized()
	if sun.is_equal_approx(_sun) and is_equal_approx(coverage,_coverage): return true
	_sun=sun
	_coverage=coverage
	_updates+=1
	if not _dirty: _begin_job()
	return true

func _begin_job()->void:
	_job_sun=_sun
	_job_coverage=_coverage
	_job_strips=_strips if _ready else 1
	_strip=0
	_jobs+=1
	_dirty=true
	_materials[_back].set_shader_parameter("cloud_sun_direction",_job_sun)
	_materials[_back].set_shader_parameter("cloud_coverage",_job_coverage)
	_prepare_strip()
	if not RenderingServer.frame_post_draw.is_connected(_finish_frame):
		RenderingServer.frame_post_draw.connect(_finish_frame)

func _prepare_strip()->void:
	var height:=SIZE/float(_job_strips)
	_rects[_back].position=Vector2(0.0,_strip*height)
	_rects[_back].size=Vector2(SIZE,height)
	_materials[_back].set_shader_parameter("cloud_strip",Vector2(float(_strip)/_job_strips,1.0/_job_strips))
	_viewports[_back].render_target_clear_mode=SubViewport.CLEAR_MODE_ALWAYS if _strip==0 else SubViewport.CLEAR_MODE_NEVER
	_viewports[_back].render_target_update_mode=SubViewport.UPDATE_ALWAYS

func _finish_frame()->void:
	if _dirty and active():
		_strip+=1
		if _strip<_job_strips:
			_prepare_strip()
			return
		_viewports[_back].render_target_update_mode=SubViewport.UPDATE_DISABLED
		_front=_back
		_back=1-_front
		_published_sun=_job_sun
		_published_coverage=_job_coverage
		_dirty=false
		_ready=true
		_completed+=1
		# Finish a coherent snapshot, then consume the latest queued request.
		if not _sun.is_equal_approx(_published_sun) or not is_equal_approx(_coverage,_published_coverage):
			_begin_job()
		else:
			RenderingServer.frame_post_draw.disconnect(_finish_frame)
		published.emit()

func texture()->Texture2D:
	return _viewports[_front].get_texture() if _ready and active() else null

func published_sun()->Vector3:
	return _published_sun

func state()->Dictionary:
	return {"sculpted":_sculpted,"atmospheric":_atmospheric,"period":_period,"base":_base,"thickness":_thickness,"ready":_ready and active(),"pending":_dirty,"updates":_updates,"completed":_completed,"jobs":_jobs,"strips":_strips,"strip":_strip,"published_coverage":_published_coverage,"size":SIZE}

func stop()->void:
	if RenderingServer.frame_post_draw.is_connected(_finish_frame): RenderingServer.frame_post_draw.disconnect(_finish_frame)
	for viewport in _viewports:
		if is_instance_valid(viewport): viewport.free()
	_viewports.clear()
	_materials.clear()
	_rects.clear()
	_sculpted=false
	_atmospheric=false
	_period=0.0
	_base=0.0
	_thickness=0.0
	_front=-1
	_back=0
	_published_sun=Vector3.ZERO
	_published_coverage=-1.0
	_ready=false
	_dirty=false
	_sun=Vector3.ZERO
	_coverage=-1.0
	_updates=0
	_completed=0
	_jobs=0
	_strip=0
