extends SceneTree
## Authoring diagnostic: export measured guide sections on the fitted feminine
## reference anatomy. Usage: --script res://tools/human/groom/guide_section_probe.gd
## -- <generator.gd> <absolute output.json>. No photo registration or render.
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL = preload("res://assets/characters/human/human_foundation.glb")
const LEVELS: Array[int] = [80,50,20,0,-40,-100]
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2 or not args[1].is_absolute_path() or args[1].begins_with("res://") or args[1].begins_with("user://"):
		printerr("Expected generator path and absolute output JSON path")
		quit(1)
		return
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(args[0])
	if script.reload()!=OK:
		quit(1)
		return
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	dna.set_morph("gender",-0.7)
	dna.set_morph("head_width",-0.6)
	var canonical := Roots.new()
	if not appearance.bind_model(model) or not appearance.apply_anatomy(dna) or not canonical.load_canonical(appearance.body_mesh().mesh):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var fitted: Dictionary = canonical.evaluate(body)
	var surface := Surface.new()
	if not surface.fit(body) or not surface.prepare_contacts():
		quit(1)
		return
	var ids: Array[int] = []
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for id: int in fitted.positions.size():
		ids.append(id)
		bounds = bounds.expand(fitted.positions[id])
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var raw: Dictionary = script.generate(fitted,ids,1.0,surface)
	var corrected: Dictionary = Clearance.correct(fitted,raw,surface)
	if raw.size()!=768 or corrected.size()!=768:
		printerr("Incomplete source ",raw.size()," ",corrected.size())
		quit(1)
		return
	var report: Dictionary = {"generator_sha256":FileAccess.get_sha256(args[0]),"root_count":ids.size(),"scalp_min_y_m":bounds.position.y,"center_m":_vec(center),"half_m":_vec(half),"morph":{"gender":-0.7,"head_width":-0.6},"levels_mm":LEVELS,"roots":[],"sections":[]}
	for id: int in ids:
		var r: Vector3 = fitted.positions[id]
		var q: Vector3 = (r-center)/half
		report.roots.append({"id":id,"pos_mm":_vec((r-Vector3(center.x,bounds.position.y,center.z))*1000),"q":_vec(q)})
	for height: int in LEVELS:
		var y: float = bounds.position.y+height*0.001
		var rows: Array = []
		for id: int in ids:
			var frame := Transform3D(fitted.frames[id],fitted.positions[id])
			var points: PackedVector3Array = frame*corrected[id]
			var crossings: Array[Vector3] = []
			for i: int in range(1,points.size()):
				var a: Vector3 = points[i-1]
				var b: Vector3 = points[i]
				if a.y>=y and b.y<y:
					crossings.append(a.lerp(b,(y-a.y)/(b.y-a.y)))
			if crossings.is_empty():
				continue
			var p: Vector3 = crossings[-1]
			var zfront: Dictionary = surface.segment_contact(Vector3(p.x,y,center.z+0.5),Vector3(p.x,y,center.z-0.5))
			var xside: Dictionary = surface.segment_contact(Vector3(center.x+(-0.5 if p.x<center.x else 0.5),y,p.z),Vector3(center.x,y,p.z))
			rows.append({"id":id,"x_mm":(p.x-center.x)*1000,"z_mm":(p.z-center.z)*1000,"descending_crossings":crossings.size(),"front_visible":zfront.is_empty() or p.z>=zfront.point.z-0.00005,"body_front_z_mm":null if zfront.is_empty() else (zfront.point.z-center.z)*1000,"body_side_x_mm":null if xside.is_empty() else (xside.point.x-center.x)*1000})
		report.sections.append({"height_mm":height,"rows":rows})
		print("SECTION height=",height," crossings=",rows.size())
	var out := FileAccess.open(args[1],FileAccess.WRITE)
	if out==null:
		quit(1)
		return
	out.store_string(JSON.stringify(report))
	out.close()
	model.free()
	quit(0)

func _vec(v: Vector3) -> Array:
	return [v.x,v.y,v.z]
