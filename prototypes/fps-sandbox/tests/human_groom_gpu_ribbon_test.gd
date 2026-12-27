extends SceneTree
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")
const HairMaterial = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",label)
func _test_pigment() -> void:
	var tint := preload("res://systems/character/groom/rendering/studio_ribbon_tint.gd").new()
	var ids: Array[int] = [17]
	# Float32 outputs from Humanoit b802c2a, curves.js:accentMask.
	var expected := PackedFloat32Array([0.1,0.82,0.41,0.528,0.9528,0.38112,0.566784,1.0])
	for i in expected.size():
		tint.paint(ids,Color.WHITE,((i*7)%10+1)/10.0,i%3==2)
		expect(tint._colors[17].a==expected[i],"Tint/Untint matches original mask at step %d"%i)
	tint.paint([19],Color.RED,1.0,false)
	tint.paint(ids,Color.TRANSPARENT,1.0,true)
	expect(not tint._colors.has(17) and tint._colors[19]==Color.RED,"Erase only selected guides")
	tint.clear()
	expect(tint._colors.is_empty(),"Clear transient pigment on document change")

func _run() -> void:
	_test_pigment()
	var a := PackedVector3Array([Vector3(0,1.6,0),Vector3(0.01,1.6,0),Vector3(0,1.6,0)])
	var b := PackedVector3Array([Vector3(0,1.6,0.02),Vector3(0.01,1.61,0.02),Vector3(0.013,1.63,0.02),Vector3(0.023,1.64,0.02)])
	var curves: Dictionary = {91:b,7:a}
	var widths: Dictionary = {7:0.5,91:1.0}
	var packed: Dictionary = Ribbon.pack(curves,widths,0.00004,1.0,0.0)
	expect(not packed.is_empty(),"Accept valid curves including exact tangent reversal without frame transport")
	if not packed.is_empty():
		expect(packed.source_count==2 and packed.source_points==7 and packed.vertices==14 and packed.triangles==10,"Exact source accounting")
		expect(packed.groups.size()==2 and packed.texture_bytes==packed.size.x*packed.size.y*16 and packed.instance_bytes==2*64,"Bounded data representation")
		var cursor: int = 0
		for group: Dictionary in packed.groups:
			for id: int in group.ids:
				var points: PackedVector3Array = curves[id]
				expect(group.buffer[12]==cursor and absf(group.buffer[13]-0.00004*widths[id])<1e-10 and group.buffer[14]==1.0 and group.buffer[15]==id,"Custom offset, physical radius, tone and identity")
				var prev: float = -1.0
				for i: int in points.size():
					var offset: int = (cursor+i)*4
					var data: PackedFloat32Array = packed.data
					var point := Vector3(data[offset],data[offset+1],data[offset+2])
					expect(point==points[i] and packed.bounds.has_point(point),"Original centerline and bounds exact")
					expect(data[offset+3]>prev and data[offset+3]<=1.0,"Strict normalized arc order")
					prev = data[offset+3]
				expect(prev==1.0 and packed.data[cursor*4+3]==0.0,"Exact endpoints")
				cursor += points.size()
		var again: Dictionary = Ribbon.pack({7:a,91:b},widths,0.00004,1.0,0.0)
		expect(again.data==packed.data and again.groups==packed.groups,"Deterministic grouping and packing")
		expect(curves[7]==a and curves[91]==b,"No source mutation")
	var m: ShaderMaterial = HairMaterial.create(Color.BROWN)
	var built: Dictionary = Ribbon.build(curves,widths,0.00004,m,1.0,0.0)
	expect(not built.is_empty(),"Unpublished resource build")
	if not built.is_empty():
		expect(built.node.get_child_count()==2 and built.materials.size()==2 and not built.has("data"),"Shared indexed groups, no retained CPU data")
		for child: MultiMeshInstance3D in built.node.get_children():
			expect(child.multimesh.instance_count==1 and child.multimesh.use_custom_data and child.multimesh.custom_aabb==packed.bounds,"Actual MultiMesh configuration")
			var count: int = child.material_override.get_shader_parameter("knot_count")
			expect(child.multimesh.mesh.surface_get_array_len(0)==count*2 and child.multimesh.mesh.surface_get_array_index_len(0)==(count-1)*6,"Shared indexed strip topology")
			expect(child.material_override.get_shader_parameter("curve_data").get_size()==Vector2(packed.size),"Float texture dimensions")
		var backend := preload("res://systems/character/groom/rendering/guide_preview_backend.gd").new()
		backend._ribbon_materials.assign(built.materials)
		var texture: Texture2D = built.materials[0].get_shader_parameter("curve_data")
		for enabled in [true,false]:
			backend.set_portrait(enabled)
			for material: ShaderMaterial in built.materials:
				expect(material.shader.resource_path.ends_with("hair_portrait.gdshader" if enabled else "hair_gpu_ribbon.gdshader"),"Switch all knot groups")
				expect(material.get_shader_parameter("curve_data")==texture,"Preserve packed geometry across portrait toggles")
		built.node.free()
	expect(Ribbon.pack(curves,widths,0.00004,1.0,0.0,{7:[0.5]}).is_empty(),"Reject unsupported pins atomically")
	expect(Ribbon.pack({7:PackedVector3Array([Vector3.ZERO,Vector3.ZERO])},{},0.00004).is_empty(),"Reject degenerate edge")
	expect(Ribbon.pack({7:PackedVector3Array([Vector3.ZERO,Vector3(INF,0,0)])},{},0.00004).is_empty(),"Reject nonfinite input")
	expect(Ribbon.pack(curves,{7:0.1},0.00004).is_empty() and Ribbon.pack(curves,{99:1.0},0.00004).is_empty(),"Reject invalid width maps")
	expect(Ribbon.pack(curves,widths,NAN).is_empty() and Ribbon.pack(curves,widths,0.00004,1.0,1.1).is_empty(),"Reject invalid parameters")
	var across: Dictionary = {}
	for id: int in 1024:
		across[id] = b
	var rows: Dictionary = Ribbon.pack(across,{},0.00004)
	expect(not rows.is_empty() and rows.size==Vector2i(2048,2) and rows.groups[0].buffer[512*16+12]==2048.0,"Texture row addressing at boundary")
	print("Human groom GPU ribbon: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
