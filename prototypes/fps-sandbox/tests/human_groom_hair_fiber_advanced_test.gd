extends SceneTree
## CPU reference of the artistic shader equations, not a rendered-pixel
## oracle. Dummy renderer validates resources but cannot compile GPU code.
const Hair = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
const Baseline = preload("res://systems/character/groom/rendering/hair_fiber_material.gd")
const OldMesh = preload("res://systems/character/groom/rendering/fiber_preview_mesh.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _snapshot(material: ShaderMaterial) -> Dictionary:
	var result: Dictionary = {}
	for key: String in Hair.DEFAULTS:
		result[key] = material.get_shader_parameter(key)
	return result

func _resources() -> void:
	var shader: Shader = Hair.SHADER
	if not expect(shader!=null and shader.get_mode()==Shader.MODE_SPATIAL and shader!=Baseline.SHADER,"Separate spatial shader resource"):
		return
	var code: String = shader.code
	expect(code.contains("depth_draw_opaque") and code.contains("cull_back") and not code.contains("ALPHA") and not code.contains("DEPTH =") and not code.contains("shadows_disabled"),"Opaque geometry and shadow contract")
	for term: String in ["TANGENT","COLOR.rgb","UV.x","dFdx(t)","dFdy(t)","ATTENUATION","SPECULAR_AMOUNT","void fragment()","void light()","attenuation_color","pigment_depth","longitudinal","DIFFUSE_LIGHT = min(","SPECULAR_LIGHT = min("]:
		expect(code.contains(term),"Shader contract "+term)
	# Shader.code is the raw wrapper, not preprocessed include contents.
	# Shared optics moved these declarations into a separate include in H2.
	var common_path: String = "res://systems/character/groom/rendering/hair_optics_common.gdshaderinc"
	var common: String = FileAccess.get_file_as_string(common_path)
	expect(code.contains('#include "'+common_path+'"') and not common.is_empty(),"Shared optics include is present")
	for key: String in Hair.DEFAULTS:
		var type: String = "vec4" if key=="color" else "float"
		expect((code+common).contains("uniform "+type+" "+key+" "),"Declared uniform "+key)
	for key: String in Baseline.DEFAULTS:
		expect(Hair.DEFAULTS[key]==Baseline.DEFAULTS[key],"Compatible default "+key)
		if Baseline.RANGES.has(key):
			expect(Hair.RANGES[key]==Baseline.RANGES[key],"Compatible range "+key)
	var chosen := Color(0.65,0.2,0.08,0.37)
	var material: ShaderMaterial = Hair.create(chosen)
	if not expect(material!=null and material.shader==shader,"Create advanced material"):
		return
	var defaults: Dictionary = Hair.DEFAULTS.duplicate()
	defaults.color = chosen
	expect(_snapshot(material)==defaults,"All defaults set")
	var other: ShaderMaterial = Hair.create(Color.WHITE)
	expect(other!=material and other.shader==shader,"Independent material instances")
	for key: String in Hair.RANGES:
		var bounds: Array = Hair.RANGES[key]
		for bound: float in bounds:
			expect(Hair.configure(material,{key:bound}) and is_equal_approx(float(material.get_shader_parameter(key)),bound),"Inclusive bound "+key)
		var saved: Dictionary = _snapshot(material)
		for invalid: Variant in [bounds[0]-0.001,bounds[1]+0.001,NAN,INF,-INF,true,"0.4",null]:
			expect(not Hair.configure(material,{"color":Color.BLACK,key:invalid}) and _snapshot(material)==saved,"Atomic invalid "+key)
		expect(Hair.configure(material,{key:Hair.DEFAULTS[key]}),"Restore default "+key)
	var saved: Dictionary = _snapshot(material)
	for invalid: Dictionary in [{"color":Color(NAN,0,0,1)},{"color":Color(0,INF,0,1)},{"color":Color(0,0,1.1,1)},{"color":Color(0,0,0,-0.1)},{"color":"#000000"},{"unknown":0},{1:0.5}]:
		expect(not Hair.configure(material,invalid) and _snapshot(material)==saved,"Atomic invalid color/key")
	expect(Hair.configure(material,{}) and _snapshot(material)==saved,"Empty update")
	expect(Hair.configure(material,{&"primary_strength":0,"color":Color(0.1,0.3,1,0)}) and material.get_shader_parameter("primary_strength")==0.0,"Integer, StringName and picker alpha accepted")
	expect(Hair.create(Color(NAN,0,0,1))==null and Hair.create(Color(1.1,0,0,1))==null,"Reject invalid initial colors")
	expect(not Hair.configure(null,{"melanin":0.0}) and not Hair.configure(Baseline.create(Color.WHITE),{"melanin":0.0}),"Reject null and baseline material")
	expect(_snapshot(other).color==Color.WHITE and _snapshot(other).melanin==Hair.DEFAULTS.melanin,"No cross-instance mutation")

func _safe_unit(value: Vector3) -> Vector3:
	return value/sqrt(maxf(value.length_squared(),0.00000001))

func _safe_normal(value: Vector3) -> Vector3:
	return _safe_unit(value) if value.length_squared()>0.000001 else Vector3.UP

func _frame(normal: Vector3,tangent: Vector3) -> Basis:
	var n: Vector3 = _safe_normal(normal)
	var t: Vector3 = tangent-n*tangent.dot(n)
	var reference: Vector3 = Vector3.UP if absf(n.y)<0.9 else Vector3.RIGHT
	t = _safe_unit(t) if t.length_squared()>0.000001 else _safe_unit(n.cross(reference))
	return Basis(t,n,t.cross(n))

func _depth(chosen: Vector3,tone: float,arc: float,s: Dictionary) -> Vector3:
	var color: Vector3 = chosen.clamp(Vector3.ONE*0.012,Vector3.ONE)
	var selected := Vector3(-log(color.x),-log(color.y),-log(color.z))
	var intrinsic: Vector3 = Vector3(0.52,0.80,1.17).lerp(Vector3(0.20,0.68,1.10),s.redness)
	var root: float = 1.0+s.root_darkening*(1.0-smoothstep(0.0,0.32,arc))
	var tip: float = 1.0-s.tip_lightening*smoothstep(0.55,1.0,arc)
	var strand: float = lerpf(1.0,1.0+0.30*(1.0-tone),s.variation)
	return ((selected+intrinsic*s.melanin*0.75)*root*tip*strand).clamp(Vector3.ZERO,Vector3.ONE*8.0)

func _attenuation(depth: Vector3,path: float) -> Vector3:
	var d: Vector3 = (depth*path).clamp(Vector3.ZERO,Vector3.ONE*16.0)
	return Vector3(exp(-d.x),exp(-d.y),exp(-d.z))

func _longitudinal(theta: float,shift: float,roughness: float,filter_width: float) -> float:
	var width: float = clampf(sqrt(roughness*roughness+filter_width*filter_width),0.12,1.2)
	var x: float = (theta-shift)/width
	return exp(-0.5*x*x)*roughness/width

func _light(frame: Basis,light_dir: Vector3,view_dir: Vector3,depth: Vector3,footprint: float,s: Dictionary) -> Dictionary:
	var n: Vector3 = frame.y
	var t: Vector3 = frame.x
	var l: Vector3 = _safe_unit(light_dir)
	var v: Vector3 = _safe_unit(view_dir)
	var tl: float = clampf(t.dot(l),-1.0,1.0)
	var tv: float = clampf(t.dot(v),-1.0,1.0)
	var theta: float = 0.5*(asin(tl)+asin(tv))
	var lp: Vector3 = l-t*tl
	var vp: Vector3 = v-t*tv
	var cross_l: float = sqrt(maxf(lp.length_squared(),0.0))
	var cross_v: float = sqrt(maxf(vp.length_squared(),0.0))
	var az_valid: float = smoothstep(0.0,0.15,cross_l*cross_v)
	var azimuth: float = clampf(lp.dot(vp)/maxf(cross_l*cross_v,0.0001),-1.0,1.0)
	var same: float = 0.5+0.5*azimuth
	var opposite: float = 1.0-same
	var front: float = clampf(n.dot(l),0.0,1.0)
	var back: float = clampf(-n.dot(l),0.0,1.0)
	var ndv: float = clampf(n.dot(v),0.0,1.0)
	var fresnel: float = 0.046+0.254*pow(1.0-ndv,5.0)
	var r: float = _longitudinal(theta,s.primary_shift,s.primary_roughness,footprint)*same*same
	var tt: float = _longitudinal(theta,-0.5*s.primary_shift,s.secondary_roughness,footprint)*opposite*opposite
	var trt: float = _longitudinal(theta,s.secondary_shift,s.secondary_roughness,footprint)*(0.25+0.75*same)
	var path: float = 1.0+0.65*(1.0-cross_l*cross_v)
	var normalization: float = maxf(1.0,s.primary_strength+s.secondary_strength+s.transmission)
	var scale: float = cross_l*az_valid/normalization
	var reflected: float = r*s.primary_strength*fresnel*front*scale
	var internal: Vector3 = _attenuation(depth,path*1.65)*trt*s.secondary_strength*(0.12+0.10*fresnel)*front*scale
	var transmitted: Vector3 = _attenuation(depth,path*0.85)*tt*s.transmission*(1.0-fresnel)*(0.25+0.75*back)*scale
	var diffuse: float = 0.58*front*(0.35+0.65*cross_l)
	return {"r":reflected,"tt":transmitted,"trt":internal,"specular":Vector3.ONE*reflected+internal+transmitted,"diffuse":diffuse}

func _positive_bounded(value: Vector3,upper: float) -> bool:
	return value.is_finite() and value.min_axis_index()>=0 and value[value.min_axis_index()]>=0.0 and value[value.max_axis_index()]<=upper+0.000001

func _numeric() -> void:
	var settings: Dictionary = Hair.DEFAULTS.duplicate()
	var frame: Basis = _frame(Vector3.UP,Vector3.RIGHT)
	var color := Vector3(0.5,0.2,0.04)
	var depth: Vector3 = _depth(color,1.0,0.5,settings)
	var pigment: Vector3 = _attenuation(depth,0.85)
	var dark: Vector3 = _attenuation(_depth(Vector3.ZERO,1.0,0.5,settings),0.78)
	var light: Vector3 = _attenuation(_depth(Vector3.ONE,1.0,0.5,settings),0.78)
	expect(pigment.x>pigment.y and pigment.y>pigment.z,"Selected warm RGB produces warm transmitted path")
	expect(dark.x>0.0 and dark.y>0.0 and dark.z>0.0 and light.x>dark.x and light.y>dark.y and light.z>dark.z,"Dark pigment retains bounded positive albedo")
	var root: Vector3 = _attenuation(_depth(color,1.0,0.0,settings),0.78)
	var tip: Vector3 = _attenuation(_depth(color,1.0,1.0,settings),0.78)
	expect(tip.x>root.x and tip.y>root.y and tip.z>root.z,"Root-tip pigment gradient")
	var varied: Vector3 = _attenuation(_depth(color,0.78,0.5,settings),0.78)
	var unvaried: Vector3 = _attenuation(depth,0.78)
	expect(varied.x<unvaried.x and varied.y<unvaried.y and varied.z<unvaried.z,"Per-fibre tone modulates optical depth")
	var front: Dictionary = _light(frame,Vector3.UP,Vector3.UP,depth,0.0,settings)
	var back: Dictionary = _light(frame,Vector3.DOWN,Vector3.UP,depth,0.0,settings)
	expect(front.r>0.0 and front.trt.length()>0.0 and front.tt==Vector3.ZERO,"Surface/internal reflection at front")
	expect(back.r==0.0 and back.trt==Vector3.ZERO and back.tt.length()>0.0,"TT forward transmission in counter-light")
	var no_tt: Dictionary = settings.duplicate()
	no_tt.transmission = 0.0
	expect(_light(frame,Vector3.DOWN,Vector3.UP,depth,0.0,no_tt).specular==Vector3.ZERO,"Transmission control disables TT")
	expect(_longitudinal(0.12,0.12,0.28,0.45)<_longitudinal(0.12,0.12,0.28,0.0),"Footprint widens while reducing peak")
	expect(_longitudinal(0.12,0.12,0.28,0.0)>_longitudinal(-0.22,0.12,0.28,0.0),"Shifted reflection peak")
	var fallback: Basis = _frame(Vector3.ZERO,Vector3.ZERO)
	expect(fallback.is_finite() and absf(fallback.x.length()-1.0)<0.00001 and absf(fallback.x.dot(fallback.y))<0.00001,"Missing normal/tangent finite orthogonal fallback")
	var directions: Array[Vector3] = [Vector3.ZERO,Vector3.UP,Vector3.DOWN,Vector3.LEFT,Vector3.RIGHT,Vector3(1,0.0000001,0).normalized(),Vector3(1,0,0.0000001).normalized()]
	# Deterministic sphere quadrature including exact axial/grazing directions.
	for i: int in 48:
		var y: float = 1.0-2.0*(float(i)+0.5)/48.0
		var r: float = sqrt(1.0-y*y)
		var phi: float = float(i)*2.399963229728653
		directions.append(Vector3(r*cos(phi),y,r*sin(phi)))
	var max_diffuse: float = 0.0
	var max_spec: float = 0.0
	var max_total: float = 0.0
	var samples: int = 0
	for variant: int in 4:
		var s: Dictionary = settings.duplicate()
		if variant>0:
			for key: String in Hair.RANGES:
				s[key] = Hair.RANGES[key][1 if variant%2==1 else 0]
		if variant==3:
			s.primary_roughness = 0.12
			s.secondary_roughness = 0.12
			s.primary_shift = -0.45
		for rgb: Vector3 in [Vector3.ZERO,Vector3.ONE,color,Vector3(0.01,0.10,0.9)]:
			for arc: float in [0.0,1.0]:
				var extinction: Vector3 = _depth(rgb,0.78,arc,s)
				var base: Vector3 = _attenuation(extinction,0.78)
				expect(_positive_bounded(base,1.0) and base[base.min_axis_index()]>0.0,"Finite bounded pigment")
				for l: Vector3 in directions:
					for v: Vector3 in directions:
						var response: Dictionary = _light(frame,l,v,extinction,0.45 if variant%2==0 else 0.0,s)
						var spec: Vector3 = response.specular
						var diffuse: float = response.diffuse
						var total: Vector3 = base*diffuse+spec
						expect(_positive_bounded(spec,0.6) and is_finite(diffuse) and diffuse>=0.0 and diffuse<=0.580001 and _positive_bounded(total,1.0),"Finite bounded direct lobes")
						max_diffuse = maxf(max_diffuse,diffuse)
						max_spec = maxf(max_spec,spec[spec.max_axis_index()])
						max_total = maxf(max_total,total[total.max_axis_index()])
						samples += 1
	print("ADVANCED NUMERIC samples=",samples," max diffuse=",max_diffuse," max specular=",max_spec," max combined=",max_total," warm TT=",back.tt," dark albedo=",dark," root=",root," tip=",tip)

func _mesh_contract() -> void:
	var points := PackedVector3Array()
	for i: int in 16:
		var t: float = float(i)/15.0
		points.append(Vector3(0,0.12*t,0.025*t*t))
	var curves: Dictionary[int,PackedVector3Array] = {0:points}
	for result: Dictionary in [OldMesh.build(curves,4,0.00004),Volume.build(curves,16,0.00004)]:
		if not expect(not result.is_empty(),"Existing mesh builder"):
			continue
		var arrays: Array = result.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		expect(tangents.size()==vertices.size()*4 and colors.size()==vertices.size() and uvs.size()==vertices.size(),"All advanced attributes supplied")
		for i: int in vertices.size():
			var t := Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2])
			expect(t.is_finite() and absf(t.length()-1.0)<0.001 and absf(normals[i].dot(t))<0.001 and uvs[i].x>=0.0 and uvs[i].x<=1.0,"Longitudinal frame and arc UV")
			expect(colors[i].r>=0.0 and colors[i].r<=1.0 and colors[i].a==1.0,"Opaque per-fibre tone")
		expect(uvs[0].x==0.0 and uvs[-1].x==1.0,"Root-tip UV endpoints")

func _run() -> void:
	_resources()
	_numeric()
	_mesh_contract()
	print("Human groom advanced hair fiber: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
