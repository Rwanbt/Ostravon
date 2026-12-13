extends SceneTree
const Before = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const After = Before
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const MODEL = preload("res://assets/characters/human/human_foundation.glb")
const COUNT: int = 12288
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	var canonical := Roots.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual neutral foundation"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var fitted: Dictionary = canonical.evaluate(body)
	var old := Before.new()
	var fresh := After.new()
	var repeat := After.new()
	if not expect(old.configure(body.mesh,fitted.positions,COUNT,1.0,0.5,0.5,0.0) and fresh.configure(body.mesh,fitted.positions,COUNT,1.0,0.5,0.5,0.0,1.0) and repeat.configure(body.mesh,fitted.positions,COUNT,1.0,0.5,0.5,0.0,1.0),"Default recipe and repeatable candidate"):
		quit(1)
		return
	var a: Dictionary = old.evaluate(body)
	var b: Dictionary = fresh.evaluate(body)
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for root: Vector3 in fitted.positions:
		bounds = bounds.expand(root)
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var moved: PackedInt32Array = fresh.part_resample_stats.moved
	var ids: Dictionary = {}
	for id: int in moved:
		ids[id] = true
	expect(a.positions.size()==COUNT and b.positions.size()==COUNT and ids.size()==moved.size() and moved.size()>0,"Exact population and unique replaced IDs")
	expect(fresh.triangles==repeat.triangles and fresh.weights==repeat.weights and fresh.parents==repeat.parents and fresh.part_resample_stats==repeat.part_resample_stats,"Deterministic neutral triangle bindings")
	var unchanged: int = 0
	var max_displacement: float = 0.0
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var max_bary_error: float = 0.0
	for id: int in COUNT:
		var before: Vector3 = a.positions[id]
		var after: Vector3 = b.positions[id]
		var equal: bool = old.weights[id]==fresh.weights[id] and old.triangles.slice(id*3,id*3+3)==fresh.triangles.slice(id*3,id*3+3) and a.parents[id]==b.parents[id] and before==after and a.normals[id]==b.normals[id]
		if not ids.has(id):
			unchanged+=int(equal)
			expect(equal,"Unchanged outside donor IDs "+str(id))
			continue
		var old_x: float = absf(before.x-center.x)
		var new_x: float = absf(after.x-center.x)
		expect(not equal and old_x>=0.008 and old_x<0.020 and new_x>=0.002 and new_x<0.008 and After._part_bucket(before,center)==After._part_bucket(after,center) and After._part_crown(before,center,half) and After._part_crown(after,center,half),"Local same-side and depth-band move "+str(id))
		var bary: Vector3 = fresh.weights[id]
		var reconstructed: Vector3 = vertices[fresh.triangles[id*3]]*bary.x+vertices[fresh.triangles[id*3+1]]*bary.y+vertices[fresh.triangles[id*3+2]]*bary.z
		max_bary_error=maxf(max_bary_error,reconstructed.distance_to(after))
		expect(bary.x>=0 and bary.y>=0 and bary.z>=0 and absf(bary.x+bary.y+bary.z-1.0)<0.00001 and b.normals[id].y>=0.35,"Actual crown triangle and barycentric binding "+str(id))
		max_displacement=maxf(max_displacement,before.distance_to(after))
	var before_spacing: float = _minimum(a.positions)
	var after_spacing: float = _minimum(b.positions)
	expect(after_spacing+0.0000005>=fresh.part_resample_stats.spacing_floor_m,"Measured global spacing respects declared floor")
	print("RESAMPLE ",JSON.stringify({"count_before":a.positions.size(),"count_after":b.positions.size(),"moved":moved.size(),"unchanged":unchanged,"budget":fresh.part_resample_stats.budget,"max_move_mm":max_displacement*1000,"min_before_mm":before_spacing*1000,"min_after_mm":after_spacing*1000,"floor_mm":fresh.part_resample_stats.spacing_floor_m*1000,"max_bary_error_um":max_bary_error*1e6}))
	_occupancy("neutral_before",a,bounds)
	_occupancy("neutral_after",b,bounds)
	var triangles: PackedInt32Array = fresh.triangles.duplicate()
	var weights: PackedVector3Array = fresh.weights.duplicate()
	var parents: PackedInt32Array = fresh.parents.duplicate()
	var binding: Dictionary = fresh.part_parent_ids(fitted)
	expect(binding.get("parents",PackedInt32Array()).size()==COUNT,"V15 part binding API retained")
	dna.set_morph("gender",-0.7)
	dna.set_morph("head_width",-0.6)
	if expect(appearance.apply_anatomy(dna),"Actual feminine morph"):
		var morph_a: Dictionary = old.evaluate(body)
		var morph_b: Dictionary = fresh.evaluate(body)
		expect(morph_b.positions.size()==COUNT and fresh.triangles==triangles and fresh.weights==weights and fresh.parents==parents,"Stable binding under morph")
		var surface := Surface.new()
		if expect(surface.fit(body) and surface.prepare_contacts(),"Fitted actual surface"):
			var max_gap: float = 0.0
			for id: int in moved:
				var hit: Dictionary = surface.nearest_contact(morph_b.positions[id],0.002)
				expect(not hit.is_empty() and hit.distance<0.00001,"No raised resampled follicle "+str(id))
				if not hit.is_empty():
					max_gap=maxf(max_gap,hit.distance)
			print("MORPH max_moved_surface_gap_um=",max_gap*1e6," min_spacing_before_mm=",_minimum(morph_a.positions)*1000," min_spacing_after_mm=",_minimum(morph_b.positions)*1000)
		var mb := AABB(canonical.evaluate(body).positions[0],Vector3.ZERO)
		for p: Vector3 in canonical.evaluate(body).positions:
			mb=mb.expand(p)
		_occupancy("female_before",morph_a,mb)
		_occupancy("female_after",morph_b,mb)
		expect(appearance.apply_anatomy(DNA.new()) and fresh.evaluate(body).positions==b.positions,"Neutral roundtrip exact")
	model.free()
	print("RESAMPLE_CPU checks=",checks," failures=",failures)
	print("Human groom part density: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures==0 else 1)

func _minimum(points: PackedVector3Array) -> float:
	var step: float = 0.003
	var grid: Dictionary = {}
	var best: float = INF
	for id: int in points.size():
		var p: Vector3 = points[id]
		var key: Vector3i = After._cell(p,step)
		for x: int in range(-1,2):
			for y: int in range(-1,2):
				for z: int in range(-1,2):
					for j: int in grid.get(key+Vector3i(x,y,z),[]):
						best=minf(best,p.distance_to(points[j]))
		After._insert(grid,key,id)
	return best

func _occupancy(label: String,data: Dictionary,bounds: AABB) -> void:
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var bins: Array = [[0,0,0],[0,0,0]]
	var cells: Array = [{},{}]
	var rows: Array = [[],[]]
	for side: int in 2:
		rows[side].resize(24)
		rows[side].fill(0)
	for id: int in data.positions.size():
		var p: Vector3 = data.positions[id]
		if not After._part_crown(p,center,half) or data.normals[id].y<0.35:
			continue
		var x: float = absf(p.x-center.x)
		var side: int = int(p.x>=center.x)
		if x<0.002:
			bins[side][0]+=1
		elif x<0.008:
			bins[side][1]+=1
			cells[side][Vector2i(floori(x/0.002),floori((p.z-center.z)/0.002))]=true
			rows[side][clampi(int(((p.z-center.z)/half.z+0.55)/1.35*24.0),0,23)]+=1
		elif x<0.020:
			bins[side][2]+=1
	print("OCCUPANCY ",label," ",JSON.stringify({"left":bins[0],"right":bins[1],"target_cells":[cells[0].size(),cells[1].size()],"target_rows":rows}))

func expect(condition: bool,message: String) -> bool:
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL: ",message)
	return condition
