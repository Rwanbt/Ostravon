extends SceneTree
## Geometric profile occupancy, not a rendered opacity or visibility test.
## Run on all canonical guides; sparse subsets cannot qualify local coverage.
const GENERATOR_PATH: String = "res://systems/character/groom/curves/reference_long_gravity.gd"
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const BIN_M: float = 0.005
const EXTERIOR_MARGIN_M: float = 0.001
const PINNA_PROTRUSION_M: float = 0.002
const MIN_GUIDES_PER_BIN: int = 3
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path: String = GENERATOR_PATH
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--candidate-script="):
			path = arg.trim_prefix("--candidate-script=")
	var generator: GDScript = _load_generator(path)
	if not _expect(generator!=null,"Load candidate generator"):
		_finish()
		return
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	_qualify(model,generator,path)
	model.free()
	_finish()

func _load_generator(path: String) -> GDScript:
	if path.begins_with("res://"):
		return load(path) as GDScript if ResourceLoader.exists(path) else null
	if not FileAccess.file_exists(path):
		return null
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(path)
	return script if script.reload()==OK else null

func _qualify(model: Node3D,generator: GDScript,path: String) -> void:
	var appearance := Appearance.new()
	var dna := DNA.new()
	var canonical := Roots.new()
	if not _expect(dna.set_morph("gender",-0.7) and dna.set_morph("head_width",-0.6) and appearance.bind_model(model) and appearance.apply_anatomy(dna) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual feminine reference anatomy"):
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var fitted: Dictionary = canonical.evaluate(body)
	var surface := Surface.new()
	if not _expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest triangle contacts"):
		return
	var ids: Array[int] = Distribution.select(fitted.positions,Set.ROOT_COUNT)
	if not _expect(ids.size()==Set.ROOT_COUNT,"All canonical roots"):
		return
	var original: Dictionary = fitted.duplicate(true)
	var raw: Dictionary = generator.generate(fitted,ids,1.0,surface)
	if not _expect(raw.size()==ids.size() and fitted==original,"Complete source and unchanged anatomy"):
		return
	var corrected: Dictionary = Clearance.correct(fitted,raw,surface)
	if not _expect(corrected.size()==ids.size(),"Complete body correction"):
		return
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	var lines: Array[PackedVector3Array] = []
	for id: int in ids:
		if not _expect(corrected.has(id) and Set.valid_curve(id,corrected[id]),"Valid guide %d"%id):
			return
		bounds = bounds.expand(fitted.positions[id])
		lines.append(Transform3D(fitted.frames[id],fitted.positions[id])*corrected[id])
	print("LONG_EAR_FIXTURE candidate=",path," roots=",ids.size()," bounds=",bounds)
	for side: float in [-1.0,1.0]:
		_measure_side(lines,surface,bounds,side)

func _measure_side(lines: Array[PackedVector3Array],surface: Surface,bounds: AABB,side: float) -> void:
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var counts: Array[int] = []
	# The reference pinna lies in the lower third of the fitted scalp.
	# Sample multiple horizontal slices so a single crossing cannot
	# conceal a continuous vertical gap. Select bins by actual protrusion.
	for height: float in [0.015,0.0225,0.030]:
		var y: float = bounds.position.y+height
		var intersections: PackedVector3Array = _descending_intersections(lines,y)
		var row: Array[int] = []
		for bin: int in range(-5,6):
			var z: float = center.z+float(bin)*BIN_M
			# Select the protruding region using fitted triangles, rather
			# than assuming that each sampled depth belongs to the ear.
			var hit: Dictionary = surface.segment_contact(Vector3(center.x+side*(half.x+0.080),y,z),Vector3(center.x,y,z))
			if hit.is_empty():
				continue
			var extent: float = side*(hit.point.x-center.x)
			if extent<half.x+PINNA_PROTRUSION_M:
				continue
			var count: int = _occupancy(intersections,z,hit.point.x,side)
			counts.append(count)
			row.append(count)
		print("LONG_EAR_ROW side=",side," height_mm=",height*1000.0," counts=",row)
	var label: String = "left" if side<0.0 else "right"
	if not _expect(counts.size()>=4,"Sufficient actual pinna samples "+label):
		return
	var occupied: int = 0
	var total: int = 0
	for count: int in counts:
		total += count
		occupied += int(count>=MIN_GUIDES_PER_BIN)
	var fraction: float = float(occupied)/float(counts.size())
	var mean: float = float(total)/float(counts.size())
	print("LONG_EAR_METRICS side=",label," bins=",counts.size()," min=",counts.min()," mean=",mean," adequate_fraction=",fraction)
	_expect(counts.min()>0,"No empty pinna depth bin "+label)
	_expect(fraction>=0.80,"At least 80% of pinna bins have three exterior guides "+label)
	_expect(mean>=4.0,"Mean pinna occupancy at least four guides "+label)

func _descending_intersections(lines: Array[PackedVector3Array],y: float) -> PackedVector3Array:
	var intersections := PackedVector3Array()
	for line: PackedVector3Array in lines:
		for index: int in range(1,line.size()):
			var a: Vector3 = line[index-1]
			var b: Vector3 = line[index]
			if a.y>=y and b.y<y:
				intersections.append(a.lerp(b,(a.y-y)/(a.y-b.y)))
				break
	return intersections

func _occupancy(intersections: PackedVector3Array,z: float,skin_x: float,side: float) -> int:
	var count: int = 0
	for point: Vector3 in intersections:
		if point.z>=z-BIN_M*0.5 and point.z<z+BIN_M*0.5 and side*(point.x-skin_x)>=EXTERIOR_MARGIN_M:
			count += 1
	return count

func _expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _finish() -> void:
	print("LONG_EAR_CPU checks=",checks," failures=",failures)
	print("Human groom long ear coverage: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures==0 else 1)
