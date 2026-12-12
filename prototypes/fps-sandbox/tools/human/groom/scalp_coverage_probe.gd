extends RefCounted
## Diagnostic-only projected coverage on the neutral body. A blue anatomical
## mask is rendered before hair, then green fibres against the same surface.
## This is a pixel-majority proxy at a fixed camera/MSAA, not a physical density.
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")

static func material() -> ShaderMaterial:
	var shader := Shader.new()
	var angles: PackedStringArray = []
	var heights: PackedStringArray = []
	for v: float in Mask.ANGLES:
		angles.append("%.6f"%v)
	for v: float in Mask.HEIGHTS:
		heights.append("%.6f"%v)
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;
varying vec3 body_position;
const float angles[13] = {ANGLES};
const float heights[13] = {HEIGHTS};
void vertex() { body_position = VERTEX; }
void fragment() {
	vec3 p = body_position;
	float azimuth = degrees(atan(abs(p.x),p.z-CENTER));
	float u = clamp(azimuth/15.0,0.0,12.0);
	int i = min(int(floor(u)),11);
	float t = smoothstep(0.0,1.0,clamp((azimuth-angles[i])/15.0,0.0,1.0));
	float boundary = mix(heights[i],heights[i+1],t);
	float margin = min(p.y-boundary,0.075-abs(p.x));
	bool face = p.y>1.43 && p.y<1.61 && p.z>0.065 && abs(p.x)<0.075;
	ALBEDO = margin>=0.0 ? vec3(0.0,0.0,1.0) : (face ? vec3(1.0,0.0,0.0) : vec3(0.0));
}
""".replace("ANGLES",",".join(angles)).replace("HEIGHTS",",".join(heights)).replace("CENTER","%.6f"%Mask.CENTER_Z)
	var result := ShaderMaterial.new()
	result.shader = shader
	return result

static func fiber_material() -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	result.albedo_color = Color.GREEN
	return result


## Same scalp region and camera as material(), but red encodes the root
## backing blend and blue the remaining skin. Green is still geometry.
## No pigment, illumination or detail modulation enters this diagnostic.
static func root_material(coverage: Texture2D, strength: float) -> ShaderMaterial:
	if coverage==null or not is_finite(strength) or strength<0.0 or strength>1.0:
		return null
	var result: ShaderMaterial = material()
	result.shader.code = result.shader.code.replace("varying vec3 body_position;","varying vec3 body_position;\nuniform sampler2D root_coverage : filter_linear, repeat_disable;\nuniform float root_strength = 0.0;").replace("margin>=0.0 ? vec3(0.0,0.0,1.0)","margin>=0.0 ? mix(vec3(0.0,0.0,1.0),vec3(1.0,0.0,0.0),clamp(texture(root_coverage,UV).r*root_strength,0.0,0.88))")
	result.set_shader_parameter("root_coverage",coverage)
	result.set_shader_parameter("root_strength",strength)
	return result


## Classify mutually exclusive pixel-majority proxies on the bare scalp ROI.
## Fiber classification always uses the independent fiber-only render;
## a red backing is never counted as a real strand. Mixed pixels are explicit.
static func measure_layers(fibers: Image, layered: Image, mask: Dictionary) -> Dictionary:
	if fibers==null or layered==null or mask.is_empty() or fibers.get_size()!=mask.get("size") or layered.get_size()!=mask.get("size") or mask.scalp.is_empty():
		return {}
	var f: Image = fibers.duplicate()
	var l: Image = layered.duplicate()
	f.convert(Image.FORMAT_RGBA8)
	l.convert(Image.FORMAT_RGBA8)
	var fp: PackedByteArray = f.get_data()
	var lp: PackedByteArray = l.get_data()
	var geometry: int = 0
	var backing: int = 0
	var skin: int = 0
	var mixed: int = 0
	for index: int in mask.scalp:
		if index<0 or index+2>=fp.size():
			return {}
		if _dominant(fp,index,1,100,30):
			geometry += 1
		elif _dominant(lp,index,0,100,30):
			backing += 1
		elif _dominant(lp,index,2,100,30):
			skin += 1
		else:
			mixed += 1
	var total: int = mask.scalp.size()
	return {"scalp_pixels":total,"fiber_pixels":geometry,"backing_pixels":backing,"skin_pixels":skin,"mixed_pixels":mixed,
		"fiber_fraction":float(geometry)/total,"backing_fraction":float(backing)/total,
		"skin_fraction":float(skin)/total,"mixed_fraction":float(mixed)/total}


static func _dominant(pixels: PackedByteArray, index: int, channel: int, threshold: int, difference: int) -> bool:
	var value: int = pixels[index+channel]
	return value>threshold and value>pixels[index+(channel+1)%3]+difference and value>pixels[index+(channel+2)%3]+difference


static func mask_pixels(image: Image) -> Dictionary:
	if image==null or image.is_empty():
		return {}
	var copy: Image = image.duplicate()
	copy.convert(Image.FORMAT_RGBA8)
	var pixels: PackedByteArray = copy.get_data()
	var scalp := PackedInt32Array()
	var face := PackedInt32Array()
	for i: int in range(0,pixels.size(),4):
		if pixels[i+2]>140 and pixels[i+2]>pixels[i]+60 and pixels[i+2]>pixels[i+1]+60:
			scalp.append(i)
		elif pixels[i]>140 and pixels[i]>pixels[i+1]+60 and pixels[i]>pixels[i+2]+60:
			face.append(i)
	return {"size":copy.get_size(),"scalp":scalp,"face":face}

static func measure(image: Image, mask: Dictionary) -> Dictionary:
	if image==null or mask.is_empty() or image.get_size()!=mask["size"] or mask.scalp.is_empty():
		return {}
	var copy: Image = image.duplicate()
	copy.convert(Image.FORMAT_RGBA8)
	var pixels: PackedByteArray = copy.get_data()
	var scalp: int = _green(pixels,mask.scalp)
	var face: int = _green(pixels,mask.face)
	return {"scalp_pixels":mask.scalp.size(),"covered_scalp_pixels":scalp,
		"scalp_coverage":float(scalp)/mask.scalp.size(),"face_pixels":mask.face.size(),
		"covered_face_pixels":face,"face_coverage":float(face)/mask.face.size() if not mask.face.is_empty() else 0.0}

static func _green(pixels: PackedByteArray, indices: PackedInt32Array) -> int:
	var count: int = 0
	for i: int in indices:
		if pixels[i+1]>100 and pixels[i+1]>pixels[i]+30 and pixels[i+1]>pixels[i+2]+30:
			count += 1
	return count

## Fixed 4x4 grid over the bare scalp mask bounding rectangle. The mask and
## camera remain identical across compared modes. This is diagnostic only.
static func regions(fibers: Image, layered: Image, mask: Dictionary) -> Dictionary:
	if fibers==null or layered==null or mask.get("scalp",PackedInt32Array()).is_empty() or fibers.get_size()!=mask.get("size") or layered.get_size()!=mask.get("size"):
		return {}
	var w: int = fibers.get_width()
	var lo := Vector2i(w,fibers.get_height())
	var hi := Vector2i.ZERO
	for index: int in mask.scalp:
		var pixel := Vector2i((index/4)%w,index/4/w)
		lo = Vector2i(mini(lo.x,pixel.x),mini(lo.y,pixel.y))
		hi = Vector2i(maxi(hi.x,pixel.x),maxi(hi.y,pixel.y))
	var tile_masks: Array[PackedInt32Array] = []
	for i: int in 16:
		tile_masks.append(PackedInt32Array())
	var extent := hi-lo+Vector2i.ONE
	for index: int in mask.scalp:
		var pixel := Vector2i((index/4)%w,index/4/w)-lo
		var cell := Vector2i(mini(3,pixel.x*4/extent.x),mini(3,pixel.y*4/extent.y))
		tile_masks[cell.y*4+cell.x].append(index)
	var cells: Array[Dictionary] = []
	var minimum: float = 1.0
	for i: int in 16:
		var cell: Dictionary = {"row":i/4,"column":i%4,"pixels":tile_masks[i].size()}
		if not tile_masks[i].is_empty():
			var m: Dictionary = measure_layers(fibers,layered,{"size":mask.size,"scalp":tile_masks[i]})
			cell.merge(m)
			if tile_masks[i].size()>=100:
				minimum = minf(minimum,m.fiber_fraction)
		cells.append(cell)
	return {"bounds":[lo.x,lo.y,extent.x,extent.y],"cells":cells,"min_fraction_100px":minimum}

## Neutral anatomy-only band diagnostic, separate from the image-relative grid.
## The source mask has a lateral cutoff as well as a vertical hairline.
## Do not count the lateral cutoff as a frontal hairline defect.
const BAND_NAMES: Array[String] = ["edge_0_3mm","transition_3_7mm","dense_7_18mm","upper_18mm_plus","lateral_cutoff","other_scalp","unclassified"]
static func band_material() -> ShaderMaterial:
	var result: ShaderMaterial = material()
	result.shader.code = result.shader.code.replace(
		"ALBEDO = margin>=0.0 ? vec3(0.0,0.0,1.0) : (face ? vec3(1.0,0.0,0.0) : vec3(0.0));",
		"""float vertical = p.y-boundary;
		float lateral = 0.075-abs(p.x);
		if (margin<0.0) { ALBEDO=vec3(0.0); }
		else if (azimuth>65.0) { ALBEDO=vec3(1.0,0.0,1.0); }
		else if (lateral<0.007 && lateral<vertical) { ALBEDO=vec3(0.0,1.0,1.0); }
		else if (vertical<0.003) { ALBEDO=vec3(1.0,0.0,0.0); }
		else if (vertical<0.007) { ALBEDO=vec3(0.0,1.0,0.0); }
		else if (vertical<0.018) { ALBEDO=vec3(0.0,0.0,1.0); }
		else { ALBEDO=vec3(1.0,1.0,0.0); }""")
	return result

static func band_masks(image: Image, mask: Dictionary) -> Dictionary:
	if image==null or image.get_size()!=mask.get("size") or mask.get("scalp",PackedInt32Array()).is_empty():
		return {}
	var copy: Image = image.duplicate()
	copy.convert(Image.FORMAT_RGBA8)
	var pixels: PackedByteArray = copy.get_data()
	var result: Dictionary = {}
	for name: String in BAND_NAMES:
		result[name] = PackedInt32Array()
	var palette: Dictionary = {4:0,2:1,1:2,6:3,3:4,5:5}
	for index: int in mask.scalp:
		if index<0 or index+2>=pixels.size():
			return {}
		var code: int = 0
		var ambiguous: bool = false
		for channel: int in 3:
			var value: int = pixels[index+channel]
			if value>140:
				code |= 1<<(2-channel)
			elif value>60:
				ambiguous = true
		var name: String = BAND_NAMES[6 if ambiguous else palette.get(code,6)]
		result[name].append(index)
	return result

static func measure_bands(fibers: Image, layered: Image, mask: Dictionary) -> Dictionary:
	if not mask.get("bands") is Dictionary:
		return {}
	var result: Dictionary = {}
	for name: String in BAND_NAMES:
		var pixels: PackedInt32Array = mask.bands.get(name,PackedInt32Array())
		result[name] = {"scalp_pixels":0} if pixels.is_empty() else measure_layers(fibers,layered,{"size":mask.size,"scalp":pixels})
	return result
