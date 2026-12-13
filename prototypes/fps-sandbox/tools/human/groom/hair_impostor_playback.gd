extends Node3D
## Experimental rigid, fixed-light playback. Add under the same body-local
## transform used by the full source; update with camera direction in that
## space (from hair center, not from body origin). One quad only.
const SHADER = preload("res://tools/human/groom/hair_impostor_playback.gdshader")
const MAX_SOURCES: int = 98304
const MAX_FILE_BYTES: int = 4*1024*1024
const STRAIGHT_ALPHA: int = 0
const PREMULTIPLIED_LINEAR_ALPHA: int = 1
const VIEW_COUNT: int = 13
const GUTTER: int = 2
const COLS: int = 4
const Capture = preload("res://tools/human/groom/capture_hair_impostor.gd")
var source_signature: String = ""
var source_ids := PackedInt32Array()
var source_radius_m: float = 0.0
var source_visual_scale: float = 1.0
var hair_center: Vector3
var diameter_m: float
var proxy_bounds: AABB
var proxy_is_estimated: bool = true
var active_view: int = -1
var _views: Array[Dictionary] = []
var _atlas_size: Vector2i
var _quad: MeshInstance3D
var _material: ShaderMaterial

static func build(directory: String, head_proxy: AABB = AABB(), alpha_mode: int = STRAIGHT_ALPHA, expected_signature: String = "") -> Node3D:
	var manifest_path: String = directory.path_join("hair-impostor-manifest.json")
	var atlas_path: String = directory.path_join("hair-impostor-atlas.png")
	var file := FileAccess.open(manifest_path,FileAccess.READ)
	if file==null or file.get_length()>MAX_FILE_BYTES:
		return null
	var manifest: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not manifest is Dictionary:
		return null
	if not _version_valid(manifest,expected_signature):
		return null
	if manifest.has("manifest_version"):
		atlas_path = directory.path_join(manifest.atlas_file)
	var png := FileAccess.open(atlas_path,FileAccess.READ)
	if png==null or png.get_length()>32*1024*1024:
		return null
	var bytes: PackedByteArray = png.get_buffer(png.get_length())
	png.close()
	if manifest.has("manifest_version") and Capture._sha256(bytes)!=manifest.atlas_sha256:
		return null
	# Check IHDR dimensions before PNG decompression.
	if bytes.size()<24 or bytes.decode_u32(0)!=0x474e5089:
		return null
	var width: int = (int(bytes[16])<<24)|(int(bytes[17])<<16)|(int(bytes[18])<<8)|int(bytes[19])
	var height: int = (int(bytes[20])<<24)|(int(bytes[21])<<16)|(int(bytes[22])<<8)|int(bytes[23])
	if width<1 or width>2064 or height<1 or height>2064:
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes)!=OK:
		return null
	return build_from_data(manifest,img,head_proxy,alpha_mode,expected_signature)

static func build_from_data(manifest: Dictionary, img: Image, head_proxy: AABB = AABB(), alpha_mode: int = STRAIGHT_ALPHA, expected_signature: String = "") -> Node3D:
	var parsed: Dictionary = validate_manifest(manifest,img,expected_signature)
	if parsed.is_empty() or alpha_mode not in [STRAIGHT_ALPHA,PREMULTIPLIED_LINEAR_ALPHA]:
		return null
	var center: Vector3 = parsed.center
	var diameter: float = parsed.diameter
	var estimated: bool = head_proxy==AABB()
	if estimated:
		# No source depth: a deliberately explicit, rigid shell approximation.
		var radii: Vector3 = Vector3(0.30,0.40,0.30)*diameter
		head_proxy = AABB(center-radii,radii*2.0)
	if not _valid_proxy(head_proxy,center,diameter):
		return null
	var texture: ImageTexture = ImageTexture.create_from_image(img)
	if texture==null:
		return null
	var instance = load("res://tools/human/groom/hair_impostor_playback.gd").new()
	instance.name = "ExperimentalHairImpostor"
	instance.source_ids = parsed.ids
	instance.source_signature = str(manifest.get("source_signature",""))
	instance.source_radius_m = parsed.radius
	instance.source_visual_scale = parsed.visual_scale
	instance.hair_center = center
	instance.diameter_m = diameter
	instance.proxy_bounds = head_proxy
	instance.proxy_is_estimated = estimated
	instance._views = parsed.views
	instance._atlas_size = img.get_size()
	instance._setup(texture,alpha_mode)
	return instance

## Legacy unsigned captures remain readable only when no expected signature
## is supplied. Strict Studio callers must supply the current source hash.
static func validate_signature(manifest: Dictionary, expected_signature: String) -> bool:
	return Capture._is_sha256(expected_signature) and _version_valid(manifest,expected_signature)

static func _version_valid(manifest: Dictionary, expected_signature: String) -> bool:
	if not manifest.has("manifest_version"):
		return expected_signature.is_empty() and not manifest.has("source_signature") and not manifest.has("atlas_file")
	if manifest.manifest_version!=Capture.MANIFEST_VERSION or not Capture._is_sha256(manifest.get("source_signature")) or not Capture._is_sha256(manifest.get("atlas_sha256")):
		return false
	if manifest.get("atlas_file")!="hair-impostor-"+manifest.atlas_sha256+".png":
		return false
	return expected_signature.is_empty() or manifest.source_signature==expected_signature

static func validate_manifest(manifest: Dictionary, img: Image, expected_signature: String = "") -> Dictionary:
	if not _version_valid(manifest,expected_signature):
		return {}
	if img==null or img.is_empty() or img.get_format()!=Image.FORMAT_RGBA8 or not _number(manifest.get("tile_size"),128,512) or not _number(manifest.get("diameter_m"),0.004,3.3) or not _number(manifest.get("radius_m"),0.00001,0.00015) or not _number(manifest.get("visual_scale"),1.0,4.0):
		return {}
	var tile: int = int(manifest.tile_size)
	if tile!=manifest.tile_size:
		return {}
	var stride: int = tile+2*GUTTER
	var size := Vector2i(COLS,COLS)*stride
	if img.get_size()!=size or not _int_array_matches(manifest.get("atlas_size"),[size.x,size.y]):
		return {}
	var center: Variant = _vec(manifest.get("center"))
	if center==null or center.abs()[center.abs().max_axis_index()]>10.0:
		return {}
	var raw_ids: Variant = manifest.get("source_ids")
	if not raw_ids is Array or raw_ids.is_empty() or raw_ids.size()>MAX_SOURCES or manifest.get("source_count")!=raw_ids.size():
		return {}
	var ids := PackedInt32Array()
	var previous: int = -1
	for value: Variant in raw_ids:
		if not _number(value,0,MAX_SOURCES-1) or value!=int(value) or int(value)<=previous:
			return {}
		previous = int(value)
		ids.append(previous)
	var raw_views: Variant = manifest.get("views")
	if not raw_views is Array or raw_views.size()!=VIEW_COUNT:
		return {}
	var views: Array[Dictionary] = []
	for i: int in VIEW_COUNT:
		var row: Variant = raw_views[i]
		if not row is Dictionary or row.get("index")!=i:
			return {}
		var direction: Variant = _vec(row.get("direction"))
		var right: Variant = _vec(row.get("right"))
		var up: Variant = _vec(row.get("up"))
		if direction==null or right==null or up==null:
			return {}
		var basis := Basis(right,up,direction)
		if not basis.is_equal_approx(basis.orthonormalized()) or absf(basis.determinant()-1.0)>0.0001:
			return {}
		var rect := Rect2i(Vector2i(i%COLS,i/COLS)*stride+Vector2i.ONE*GUTTER,Vector2i.ONE*tile)
		if not _int_array_matches(row.get("rect"),[rect.position.x,rect.position.y,tile,tile]):
			return {}
		views.append({"index":i,"basis":basis,"direction":direction,"rect":rect})
	return {"center":center,"diameter":float(manifest.diameter_m),"radius":float(manifest.radius_m),
		"visual_scale":float(manifest.visual_scale),"ids":ids,"views":views}

static func _number(value: Variant, lo: float, hi: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value>=lo and value<=hi

static func _int_array_matches(value: Variant, expected: Array) -> bool:
	if not value is Array or value.size()!=expected.size():
		return false
	for i: int in expected.size():
		if not _number(value[i],expected[i],expected[i]):
			return false
	return true

static func _vec(value: Variant) -> Variant:
	if not value is Array or value.size()!=3:
		return null
	for n: Variant in value:
		if not _number(n,-100.0,100.0):
			return null
	return Vector3(value[0],value[1],value[2])

static func _valid_proxy(bounds: AABB, center: Vector3, diameter: float) -> bool:
	return bounds.position.is_finite() and bounds.size.is_finite() and bounds.size.x>=0.002 and bounds.size.y>=0.002 and bounds.size.z>=0.002 and bounds.size.length()<=diameter*2.0 and bounds.get_center().distance_to(center)<=diameter

func _setup(texture: ImageTexture, alpha_mode: int) -> void:
	_quad = MeshInstance3D.new()
	_quad.name = "HairAtlasQuad"
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE*diameter_m
	_quad.mesh = mesh
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Include the virtual shell in culling bounds, not only the flat quad.
	_quad.custom_aabb = AABB(-Vector3.ONE*diameter_m*2.0,Vector3.ONE*diameter_m*4.0)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("hair_atlas",texture)
	_material.set_shader_parameter("alpha_mode",alpha_mode)
	_material.set_shader_parameter("hair_center",hair_center)
	_material.set_shader_parameter("diameter_m",diameter_m)
	_material.set_shader_parameter("proxy_center",proxy_bounds.get_center())
	_material.set_shader_parameter("proxy_radii",proxy_bounds.size*0.5)
	_quad.material_override = _material
	add_child(_quad)
	update_view(Vector3.BACK)

## Clone the validated immutable atlas data, with a separate material/view
## state per character. No PNG decode or texture upload for repeated actors.
func instantiate_shared() -> Node3D:
	if _material==null:
		return null
	var texture: ImageTexture = _material.get_shader_parameter("hair_atlas")
	if texture==null:
		return null
	var instance = load("res://tools/human/groom/hair_impostor_playback.gd").new()
	instance.name = "SharedHairImpostor"
	instance.source_ids = source_ids
	instance.source_signature = source_signature
	instance.source_radius_m = source_radius_m
	instance.source_visual_scale = source_visual_scale
	instance.hair_center = hair_center
	instance.diameter_m = diameter_m
	instance.proxy_bounds = proxy_bounds
	instance.proxy_is_estimated = proxy_is_estimated
	instance._views = _views
	instance._atlas_size = _atlas_size
	instance._setup(texture,int(_material.get_shader_parameter("alpha_mode")))
	instance.set_depth_proxy_enabled(_material.get_shader_parameter("depth_proxy_enabled") != false)
	return instance

## The atlas samples the upper hemisphere only. Refuse unsupported angles
## in automatic mode, rather than stretching an unrelated view.
func supports_view(direction: Vector3) -> bool:
	if not direction.is_finite() or direction.length_squared()<0.000001:
		return false
	var unit: Vector3 = direction.normalized()
	if unit.y < -0.15:
		return false
	for view: Dictionary in _views:
		if unit.dot(view.direction)>=cos(deg_to_rad(35.0)):
			return true
	return false

## Uses nearest captured direction but rotates the quad to face the actual
## camera direction, preserving the selected view's projected up vector.
func update_view(camera_local_direction: Vector3) -> int:
	if not camera_local_direction.is_finite() or camera_local_direction.length_squared()<0.000001 or _views.is_empty():
		return -1
	var direction: Vector3 = camera_local_direction.normalized()
	var best: float = -INF
	var selected: int = -1
	for view: Dictionary in _views:
		var score: float = direction.dot(view.direction)
		if score>best:
			best = score
			selected = view.index
	var captured: Basis = _views[selected].basis
	var up: Vector3 = captured.y
	if absf(up.dot(direction))>0.999:
		up = captured.x
	var basis := Basis.looking_at(-direction,up)
	_quad.transform = Transform3D(basis,hair_center)
	_material.set_shader_parameter("view_right",basis.x)
	_material.set_shader_parameter("view_up",basis.y)
	_material.set_shader_parameter("view_direction",basis.z)
	if selected!=active_view:
		var rect: Rect2i = _views[selected].rect
		var size := Vector2(_atlas_size)
		var origin: Vector2 = (Vector2(rect.position)+Vector2(0.5,0.5))/size
		var span: Vector2 = (Vector2(rect.size)-Vector2.ONE)/size
		_material.set_shader_parameter("atlas_rect",Vector4(origin.x,origin.y,span.x,span.y))
		active_view = selected
	return selected

func set_depth_proxy_enabled(enabled: bool) -> void:
	if _material!=null:
		_material.set_shader_parameter("depth_proxy_enabled",enabled)

## CPU mirror of the shader's signed front intersection; 0 outside shell.
static func depth_offset(point: Vector3, direction: Vector3, bounds: AABB) -> float:
	var radii: Vector3 = bounds.size*0.5
	if not point.is_finite() or not direction.is_finite() or direction.length_squared()<0.000001 or not bounds.position.is_finite() or not radii.is_finite() or radii.x<=0.0 or radii.y<=0.0 or radii.z<=0.0:
		return 0.0
	var origin: Vector3 = (point-bounds.get_center())/radii
	var ray: Vector3 = direction.normalized()/radii
	var a: float = ray.dot(ray)
	var b: float = origin.dot(ray)
	var c: float = origin.dot(origin)-1.0
	var discriminant: float = b*b-a*c
	return (-b+sqrt(discriminant))/a if discriminant>=0.0 else 0.0
