extends SceneTree
## Resource and parameter validation only. Headless dummy renderer cannot
## qualify compiled shader execution, lighting appearance or GPU performance.
const Hair = preload("res://systems/character/groom/rendering/hair_fiber_material.gd")
const Old = preload("res://systems/character/groom/rendering/fiber_preview_mesh.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok


func _run() -> void:
	_resource()
	_parameters()
	_mesh_contract()
	print("Human groom hair fiber material: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _resource() -> void:
	var shader: Shader = load("res://systems/character/groom/rendering/hair_fiber.gdshader")
	if not expect(shader!=null and shader==Hair.SHADER and shader.get_mode()==Shader.MODE_SPATIAL,"Original spatial shader resource"):
		return
	var code: String = shader.code
	expect(code.contains("void fragment()") and code.contains("void light()"),"Fragment and direct light stages")
	expect(code.contains("depth_draw_opaque") and not code.contains("ALPHA") and not code.contains("DEPTH =") and not code.contains("shadows_disabled"),"Opaque depth and shadow contract")
	expect(code.contains("TANGENT") and code.contains("COLOR.rgb"),"Longitudinal tangent and vertex color inputs")
	expect(code.contains("dFdx(t)") and code.contains("dFdy(t)"),"Fragment footprint filtering")
	expect(code.contains("ATTENUATION") and code.contains("SPECULAR_AMOUNT"),"Direct light attenuation and specular intensity")
	expect(code.contains("DIFFUSE_LIGHT = min(") and code.contains("SPECULAR_LIGHT = min("),"Explicit accumulation limits")
	for key: String in Hair.DEFAULTS:
		var type: String = "vec4" if key=="color" else "float"
		expect(code.contains("uniform "+type+" "+key+" "), "Declared uniform "+key)


func _snapshot(material: ShaderMaterial) -> Dictionary:
	var result: Dictionary = {}
	for key: String in Hair.DEFAULTS:
		result[key] = material.get_shader_parameter(key)
	return result


func _parameters() -> void:
	var picker := Color(0.65,0.2,0.08,0.37)
	var material: ShaderMaterial = Hair.create(picker)
	if not expect(material!=null and material.shader==Hair.SHADER,"Create material from color picker"):
		return
	var original: Dictionary = _snapshot(material)
	var expected: Dictionary = Hair.DEFAULTS.duplicate()
	expected.color=picker
	# Headless dummy RenderingServer may not introspect native uniforms; the
	# resource stores explicitly set values regardless of visual qualification.
	expect(original==expected,"Created material has complete defaults")
	expect(Hair.create(Color(NAN,0,0,1))==null and Hair.create(Color(1.1,0,0,1))==null,"Reject invalid initial color")
	var independent: ShaderMaterial = Hair.create(Color.WHITE)
	expect(independent!=material and independent.shader==material.shader and _snapshot(independent).color==Color.WHITE,"Separate material instances share shader resource")
	for key: String in Hair.RANGES:
		var bounds: Array = Hair.RANGES[key]
		for bound: float in bounds:
			expect(Hair.configure(material,{key:bound}) and is_equal_approx(float(material.get_shader_parameter(key)),bound),"Inclusive numeric bound "+key)
		var before: Dictionary = _snapshot(material)
		for invalid: Variant in [bounds[0]-0.001,bounds[1]+0.001,NAN,INF,-INF,true,"0.4",null]:
			expect(not Hair.configure(material,{"color":Color.BLACK,key:invalid}) and _snapshot(material)==before,"Atomic invalid "+key)
		expect(Hair.configure(material,{key:Hair.DEFAULTS[key]}),"Restore default "+key)
	expect(Hair.configure(material,{"melanin":1,"redness":0,"color":Color(0,0.5,1,0)}) and material.get_shader_parameter("color")==Color(0,0.5,1,0),"Valid integer numeric values and picker alpha")
	var before: Dictionary = _snapshot(material)
	for invalid: Dictionary in [{"color":Color(NAN,0,0,1)},{"color":Color(0,INF,0,1)},{"color":Color(0,0,0,-0.1)},{"color":Color(0,0,1.001,1)},{"color":[0,0,0,1]},{"color":"#000000"},{"unknown":0},{1:0.5}]:
		expect(not Hair.configure(material,invalid) and _snapshot(material)==before,"Invalid color/key leaves material unchanged")
	expect(Hair.configure(material,{}) and _snapshot(material)==before,"Empty update no-op")
	expect(Hair.configure(material,{&"primary_strength":0.0}) and material.get_shader_parameter("primary_strength")==0.0,"StringName key accepted")
	expect(_snapshot(independent).color==Color.WHITE and _snapshot(independent).melanin==Hair.DEFAULTS.melanin,"No cross-instance mutation")
	expect(not Hair.configure(null,{"color":Color.WHITE}),"Null material rejected")
	var foreign := ShaderMaterial.new()
	foreign.shader = Shader.new()
	foreign.shader.code = "shader_type spatial; void fragment() { ALBEDO = vec3(1.0); }"
	expect(not Hair.configure(foreign,{"melanin":0.1}),"Foreign shader rejected")


func _mesh_contract() -> void:
	var points := PackedVector3Array()
	for i: int in 16:
		var t: float = float(i)/15.0
		points.append(Vector3(0,0.12*t,0.025*t*t))
	var curves: Dictionary[int,PackedVector3Array] = {0:points}
	for result: Dictionary in [Old.build(curves,4,0.00004),Volume.build(curves,16,0.00004)]:
		if not expect(not result.is_empty(),"Existing mesh builder"):
			continue
		var arrays: Array = result.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		expect(tangents.size()==vertices.size()*4 and colors.size()==vertices.size(),"Shader attributes present")
		for index: int in vertices.size():
			var tangent := Vector3(tangents[index*4],tangents[index*4+1],tangents[index*4+2])
			expect(tangent.is_finite() and absf(tangent.length()-1.0)<0.001 and absf(normals[index].dot(tangent))<0.001 and tangents[index*4+3]==1.0,"Valid longitudinal tangent frame")
			expect(colors[index].r>=0.0 and colors[index].r<=1.0 and colors[index].a==1.0,"Valid opaque vertex tone")
		# Compare the actual ring centerline with the supplied direction.
		var rings: int = vertices.size()/3
		var samples: int = points.size()
		for ring: int in rings:
			if ring%samples==samples-1:
				continue
			var start: int = ring*3
			var center: Vector3 = (vertices[start]+vertices[start+1]+vertices[start+2])/3.0
			var next: Vector3 = (vertices[start+3]+vertices[start+4]+vertices[start+5])/3.0
			var tangent := Vector3(tangents[start*4],tangents[start*4+1],tangents[start*4+2])
			expect(tangent.dot((next-center).normalized())>0.85,"Tangent follows actual longitudinal fiber direction")
