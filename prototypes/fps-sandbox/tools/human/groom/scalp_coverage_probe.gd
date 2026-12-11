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
