extends RefCounted
## Phase-independent solar transmission atlas for sculpted atmospheric clouds.
## Two bake passes (depth, then neighbourhood range) into a double buffer; the
## front atlas is published only when it matches the requested sun/coverage.
## See CINEMATIC_LIGHTING_ROADMAP.md C8.5i-C8.6.
const BAKE=preload("res://systems/lighting/cinematic_cloud_solar_atlas_bake.gdshader")
const RANGE=preload("res://systems/lighting/cinematic_cloud_solar_atlas_range.gdshader")
const PAGE:=256
const SLICES:=17
const COLUMNS:=5
const ROWS:=4
const SIZE:=Vector2i(COLUMNS*(PAGE+2),ROWS*(PAGE+2))
## Emitted after a complete two-pass bake becomes the front atlas.
signal published
var _depth:SubViewport
var _depth_material:ShaderMaterial
var _ranges:Array[SubViewport]=[]
var _front:=-1
var _back:=0
var _pass:=0
var _sun:=Vector3.ZERO
var _coverage:=-1.0
var _job_sun:=Vector3.ZERO
var _job_coverage:=-1.0
var _published_sun:=Vector3.ZERO
var _published_coverage:=-1.0
var _dirty:=false
var _updates:=0
var _completed:=0

func start(parent:Node,field:Texture2D,volume:Texture3D,period:float,base:float,thickness:float)->bool:
	if active() or not is_instance_valid(parent) or field==null or volume==null or period<=0.0 or thickness<=0.0: return false
	_depth_material=ShaderMaterial.new()
	_depth_material.shader=BAKE
	for pair in [["cloud_field",field],["cloud_volume",volume],["cloud_period_m",period],["cloud_base_m",base],["cloud_thickness_m",thickness],["cloud_sculpted_volume",true],["cloud_atmospheric_volume",true],["cloud_strength",1.0]]:
		_depth_material.set_shader_parameter(pair[0],pair[1])
	_layout(_depth_material)
	_depth=_viewport(parent,"CinematicCloudSolarDepth",_depth_material)
	for i in 2:
		var material:=ShaderMaterial.new()
		material.shader=RANGE
		material.set_shader_parameter("depth_atlas",_depth.get_texture())
		_layout(material)
		_ranges.append(_viewport(parent,"CinematicCloudSolarAtlas%d"%i,material))
	return true

func _layout(material:ShaderMaterial)->void:
	material.set_shader_parameter("solar_page_resolution",float(PAGE))
	material.set_shader_parameter("solar_slices",float(SLICES))
	material.set_shader_parameter("solar_columns",float(COLUMNS))

func _viewport(parent:Node,label:String,material:ShaderMaterial)->SubViewport:
	var viewport:=SubViewport.new()
	viewport.name=label
	viewport.size=SIZE
	viewport.disable_3d=true
	viewport.use_hdr_2d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	parent.add_child(viewport)
	var rect:=ColorRect.new()
	rect.size=Vector2(SIZE)
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rect.material=material
	viewport.add_child(rect)
	return viewport

func active()->bool:
	return is_instance_valid(_depth) and _ranges.size()==2 and is_instance_valid(_ranges[0]) and is_instance_valid(_ranges[1])

func update(sun:Vector3,coverage:float)->bool:
	if not active() or not sun.is_finite() or sun.is_zero_approx() or not is_finite(coverage) or coverage<0.0 or coverage>1.0: return false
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
	_dirty=true
	_pass=0
	_depth_material.set_shader_parameter("cloud_sun_direction",_job_sun)
	_depth_material.set_shader_parameter("cloud_coverage",_job_coverage)
	_depth.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	if not RenderingServer.frame_post_draw.is_connected(_finish_frame):
		RenderingServer.frame_post_draw.connect(_finish_frame)

# Pass 0 renders depth, pass 1 renders the range into the back buffer on the
# following frame so it reads a completed depth target.
func _finish_frame()->void:
	if not _dirty or not active(): return
	if _pass==0:
		_depth.render_target_update_mode=SubViewport.UPDATE_DISABLED
		_ranges[_back].render_target_update_mode=SubViewport.UPDATE_ALWAYS
		_pass=1
		return
	_ranges[_back].render_target_update_mode=SubViewport.UPDATE_DISABLED
	_front=_back
	_back=1-_front
	_published_sun=_job_sun
	_published_coverage=_job_coverage
	_dirty=false
	_completed+=1
	if not current():
		_begin_job()
	else:
		RenderingServer.frame_post_draw.disconnect(_finish_frame)
	published.emit()

## True when the front atlas matches the latest request. A stale atlas must
## not be sampled: the sky then uses the exact integral.
func current()->bool:
	return _front>=0 and active() and _published_sun.is_equal_approx(_sun) and is_equal_approx(_published_coverage,_coverage)

func texture()->Texture2D:
	return _ranges[_front].get_texture() if _front>=0 and active() else null

func state()->Dictionary:
	return {"ready":_front>=0 and active(),"current":current(),"pending":_dirty,"pass":_pass,"updates":_updates,"completed":_completed,
		"published_coverage":_published_coverage,"page":PAGE,"slices":SLICES,"size":[SIZE.x,SIZE.y],
		# RGBA16F estimate for three targets (depth + two range buffers), not a measured allocation.
		"estimated_bytes":SIZE.x*SIZE.y*8*3}

func stop()->void:
	if RenderingServer.frame_post_draw.is_connected(_finish_frame): RenderingServer.frame_post_draw.disconnect(_finish_frame)
	for viewport in [_depth]+_ranges:
		if is_instance_valid(viewport): viewport.free()
	_depth=null
	_depth_material=null
	_ranges.clear()
	_front=-1
	_back=0
	_pass=0
	_sun=Vector3.ZERO
	_coverage=-1.0
	_published_sun=Vector3.ZERO
	_published_coverage=-1.0
	_dirty=false
	_updates=0
	_completed=0
