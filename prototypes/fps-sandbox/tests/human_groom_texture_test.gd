extends SceneTree
const DNA = preload("res://systems/character/human_dna.gd")
const Style = preload("res://systems/character/groom/data/human_hair_style.gd")
const Guide = preload("res://systems/character/groom/legacy/human_groom_guides.gd")
const Roots = preload("res://systems/character/groom/legacy/hair_roots.gd")
const Builder = preload("res://systems/character/groom/legacy/human_hair_mesh.gd")
const Presets = preload("res://systems/character/groom/legacy/human_groom_presets.gd")
const LAB: PackedScene = preload("res://labs/character_lab/character_lab.tscn")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",message)
func vertices(result: Dictionary) -> PackedVector3Array:
	return result["mesh"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if result.get("mesh")!=null else PackedVector3Array()
func face_points(result: Dictionary) -> int:
	var count: int=0
	for p: Vector3 in vertices(result):
		if p.y>1.47 and p.y<1.56 and absf(p.x)<0.05 and p.z>0.145:
			count+=1
	return count
func _run() -> void:
	var dna: RefCounted=DNA.new()
	var roots: RefCounted=Roots.shared()
	var fitted: Dictionary=roots.deform(dna.morphs)
	var builder: RefCounted=Builder.new()
	var style: RefCounted=dna.hair
	for key: String in ["hair_type","beard_type","moustache_type"]:
		expect(not style.set_value(key,0.5),"Reject fractional type")
		expect(not style.set_value(key,10.0),"Reject unknown type")
	var zone: int=0
	for name: String in ["hair","beard","moustache"]:
		style.set_value(name+"_density",0.24)
		style.set_value(name+"_length",0.14 if zone==0 else 0.045)
		var signatures: Array[int]=[]
		for kind: int in Style.TYPES.size():
			style.set_value(name+"_type",kind)
			var r: Dictionary=builder.build(zone,roots,fitted,style)
			var v: PackedVector3Array=vertices(r)
			expect(not v.is_empty(),"Geometry "+name+Style.TYPES[kind])
			expect(not signatures.has(hash(v)),"Distinct texture "+name+Style.TYPES[kind])
			signatures.append(hash(v))
			var valid: bool=true
			for point: Vector3 in v:
				if not point.is_finite():
					valid=false
					break
			expect(valid,"Finite geometry")
			expect(r["segments"]<=48 and v.size()==r["roots"]*4*(r["segments"]+1),"Bounded subdivision")
		zone+=1
	style=Style.new()
	style.set_value("hair_density",0.35)
	style.set_value("hair_length",0.16)
	style.set_value("hair_type",5)
	for key: String in ["hair_weight","hair_gravity","hair_stiffness","hair_curl_scale","hair_clump","hair_frizz","hair_thickness"]:
		var bounds: Vector3=Style.RANGES[key]
		style.set_value(key,bounds.x)
		var a: PackedVector3Array=vertices(builder.build(0,roots,fitted,style))
		style.set_value(key,bounds.y)
		var b: PackedVector3Array=vertices(builder.build(0,roots,fitted,style))
		expect(a!=b,"Real geometric effect "+key)
		style.set_value(key,bounds.z)
	style.set_value("hair_type",0)
	style.set_value("hair_length",0.2)
	style.set_value("hair_weight",1.4)
	style.set_value("hair_gravity",1.7)
	style.set_value("hair_stiffness",0.1)
	var rest: Dictionary=builder.build(0,roots,fitted,style)
	style.set_value("hair_face_drape",1.0)
	var drape: Dictionary=builder.build(0,roots,fitted,style)
	print("Front face vertices: neutral=",face_points(rest)," drape=",face_points(drape))
	expect(face_points(drape)>face_points(rest)+100,"Hair physically falls in front of face")
	style.set_value("hair_drape_split",1.0)
	var split: Dictionary=builder.build(0,roots,fitted,style)
	expect(vertices(split)!=vertices(drape),"Separate front sections")
	style.set_value("hair_drape_sweep",1.0)
	expect(vertices(builder.build(0,roots,fitted,style))!=vertices(split),"Front sweep")
	style.set_value("hair_face_drape",0.0)
	var neutral: Dictionary=builder.build(0,roots,fitted,style)
	var base: PackedVector3Array=vertices(neutral)
	for region: String in Style.SCULPT_REGIONS:
		var key: String="hair_sculpt_"+region+"_tip_x"
		style.set_value(key,0.06)
		var moved: Dictionary=builder.build(0,roots,fitted,style)
		var changed: PackedVector3Array=vertices(moved)
		expect(base!=changed,"Regional sculpt: "+region)
		var fixed: bool=changed.size()==base.size()
		var stride: int=4*(neutral["segments"]+1)
		if fixed:
			for i: int in range(0,base.size(),stride):
				if ((base[i]+base[i+1])*0.5).distance_to((changed[i]+changed[i+1])*0.5)>0.00001:
					fixed=false
					break
		expect(fixed,"Roots remain fixed: "+region)
		style.set_value(key,0.0)
	# Local brush edits are bounded, root-anchored and do not touch other zones.
	var anchor: int = neutral["pick_ids"][0]
	var target: Vector3 = roots.base_positions[anchor]
	var far: int = -1
	for candidate: int in neutral["pick_ids"]:
		if roots.base_positions[candidate].distance_to(target)>0.08:
			far=candidate
			break
	expect(far>=0,"Far follicle available")
	expect(not style.add_stroke([-1,0.04,0,0,0,0]),"Reject invalid follicle")
	expect(not style.add_stroke([anchor,0.5,0,0,0,0]),"Reject unbounded radius")
	expect(style.add_stroke([anchor,0.035,0.04,-0.01,0.02,0]),"Add local comb stroke")
	var influence: Vector4=Guide.brush_influence(style,roots.base_positions,anchor)
	expect(is_equal_approx(influence.x,0.04),"Exact anchor offset")
	if far>=0:
		expect(Guide.brush_influence(style,roots.base_positions,far)==Vector4.ZERO,"Brush leaves distant locks alone")
	expect(Guide.brush_influence(style,roots.base_positions,2200)==Vector4.ZERO,"Brush leaves beard alone")
	var brushed: Dictionary=builder.build(0,roots,fitted,style)
	expect(vertices(brushed)!=base,"Comb changes actual geometry")
	var anchor_pos: int=brushed["pick_ids"].find(anchor)
	var old_pos: int=neutral["pick_ids"].find(anchor)
	expect(brushed["pick_points"][anchor_pos*3].distance_to(neutral["pick_points"][old_pos*3])<0.00001,"Brush keeps root fixed")
	if far>=0:
		var f: int=brushed["pick_ids"].find(far)
		var g: int=neutral["pick_ids"].find(far)
		expect(brushed["pick_points"][f*3+2].distance_to(neutral["pick_points"][g*3+2])<0.00001,"Distant tip unchanged")
	style.strokes.clear()
	style.add_stroke([anchor,0.035,0,0,0,-0.06])
	var trimmed: Dictionary=builder.build(0,roots,fitted,style)
	expect(vertices(trimmed)!=base,"Trim changes geometry")
	var t: int=trimmed["pick_ids"].find(anchor)
	expect(trimmed["pick_points"][t*3+2].distance_to(trimmed["pick_points"][t*3])<neutral["pick_points"][old_pos*3+2].distance_to(neutral["pick_points"][old_pos*3]),"Trim shortens guide")
	style.set_value("hair_type",8)
	Presets.apply(style,"Hair","Undercut / swept back")
	expect(style.values["hair_type"]==8.0,"Cut preserves natural texture")
	dna.hair=style
	var old: Dictionary=dna.to_dictionary()
	old["schema_version"]=6
	old["hair"] = dna.hair.to_dictionary()
	for key: String in Style.V7_RANGES:
		old["hair"].erase(key)
	old["hair"].erase("strokes")
	var migrated: RefCounted=DNA.from_dictionary(old)
	expect(migrated!=null,"V6 migration")
	if migrated!=null:
		expect(migrated.hair.values["hair_type"]==0.0 and migrated.hair.values["hair_length"]==style.values["hair_length"],"Preserved legacy cut")
	var lab: Control=LAB.instantiate()
	root.add_child(lab)
	await process_frame
	lab.call("_select_group",13)
	var menus: Dictionary=lab.get("_type_menus")
	expect(menus["hair_type"].item_count==10,"Texture dropdown")
	expect(menus["hair_type"].get_item_icon(9) is AtlasTexture,"Real texture thumbnail")
	lab.call("_change_style_value",0.5,"hair_density")
	lab.call("_change_style_value",0.12,"hair_length")
	lab.call("_change_texture",4,"hair_type")
	lab.call("_refresh_hair")
	var toggle: CheckButton=lab.get("_sculpt_toggle")
	toggle.button_pressed=true
	await process_frame
	var markers: Array=lab.get("_sculpt_markers")
	expect(markers[2].visible,"Visible draggable guide tip")
	var camera: Camera3D=lab.get("_camera")
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=camera.unproject_position(markers[2].global_position)
	lab.call("_sculpt_input",click)
	expect(lab.get("_sculpt_dragging"),"Hit test starts drag")
	var motion:=InputEventMouseMotion.new()
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	motion.relative=Vector2(35,-20)
	lab.call("_sculpt_input",motion)
	click.pressed=false
	lab.call("_sculpt_input",click)
	var chosen: RefCounted=lab.get("_dna")
	expect(absf(chosen.hair.values["hair_sculpt_front_tip_x"])>0.001,"Drag modifies actual saved sculpt value")
	var saved: Dictionary=chosen.to_dictionary()
	var restored: RefCounted=DNA.from_dictionary(saved)
	expect(restored!=null and restored.to_dictionary()==saved,"V7 exact round trip")
	lab.call("_reset_sculpt_guide")
	expect(chosen.hair.values["hair_sculpt_front_tip_x"]==0.0,"Reset selected guide")
	lab.call("_select_sculpt_mode",1)
	var hair: RefCounted=lab.get("_appearance").get("_hair")
	var data: Dictionary=hair.pick_data[0]
	var node: MeshInstance3D=hair._nodes[0]
	click.position=camera.unproject_position(node.to_global(data["points"][2]))
	click.pressed=true
	lab.call("_sculpt_input",click)
	expect(lab.get("_brush_index")>=0,"Brush picks actual generated lock")
	lab.call("_sculpt_input",motion)
	click.pressed=false
	lab.call("_sculpt_input",click)
	expect(chosen.hair.strokes.size()==1 and absf(chosen.hair.strokes[0][2])>0.001,"Drag commits local comb stroke")
	var stroke_save: Dictionary=chosen.to_dictionary()
	var stroke_restore: RefCounted=DNA.from_dictionary(stroke_save)
	expect(stroke_restore!=null and stroke_restore.to_dictionary()==stroke_save,"Stroke save round trip")
	lab.call("_undo_brush")
	expect(chosen.hair.strokes.is_empty(),"Undo restores prior groom")
	lab.call("_select_sculpt_mode",2)
	click.pressed=true
	lab.call("_sculpt_input",click)
	click.pressed=false
	lab.call("_sculpt_input",click)
	expect(chosen.hair.strokes.size()==1 and chosen.hair.strokes[0][5]<0.0,"Trim brush")
	lab.call("_clear_brush")
	expect(chosen.hair.strokes.is_empty(),"Clear strokes")
	lab.call("_select_sculpt_mode",3)
	click.pressed=true
	lab.call("_sculpt_input",click)
	click.pressed=false
	lab.call("_sculpt_input",click)
	expect(chosen.hair.strokes.size()==1 and chosen.hair.strokes[0][5]>0.0,"Grow brush")
	lab.call("_clear_brush")
	lab.queue_free()
	await process_frame
	print("Human groom texture: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
