extends SceneTree
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const SkinSurface = preload("res://systems/character/groom/anatomy/body_skin_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
func metrics(positions: PackedVector3Array, ids: Array[int]) -> Dictionary:
	var distances: Array[float] = []
	for p: Vector3 in positions:
		var nearest: float = INF
		for id: int in ids:
			nearest = minf(nearest,p.distance_squared_to(positions[id]))
		distances.append(sqrt(nearest)*1000.0)
	distances.sort()
	return {"max_mm":distances[-1],"p95_mm":distances[ceili(distances.size()*0.95)-1],"median_mm":distances[distances.size()/2]}
func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var roots := Roots.new()
	if not appearance.bind_model(model) or not appearance.apply_anatomy(DNA.new()) or not roots.load_canonical(appearance.body_mesh().mesh):
		quit(1)
		return
	var mesh: ArrayMesh = appearance.body_mesh().mesh
	var neutral: Dictionary = SkinSurface.evaluate_roots(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],roots.triangles,roots.weights)
	var positions: PackedVector3Array = neutral.positions
	expect(positions.size()==768,"Canonical neutral roots")
	var previous: Array[int] = []
	for count: int in [96,192,384,768]:
		var selected: Array[int] = Distribution.select(positions,count)
		expect(selected.size()==count,"Exact count")
		expect(selected.slice(0,previous.size())==previous,"Nested prefix")
		expect(selected==Distribution.select(positions,count),"Deterministic order")
		var unique: Dictionary = {}
		for id: int in selected:
			unique[id] = true
		expect(unique.size()==count,"Unique IDs")
		var stride: Array[int] = []
		for id: int in range(0,768,768/count):
			stride.append(id)
		var a: Dictionary = metrics(positions,stride)
		var b: Dictionary = metrics(positions,selected)
		print("GUIDE DISTRIBUTION ",count," stride=",a," spatial=",b)
		expect(b.max_mm<=a.max_mm+0.00001,"Worst nearest-root distance not worse than stride")
		if count==96:
			expect(b.max_mm<a.max_mm*0.8,"96-guide worst gap improves at least 20%")
		previous = selected
	expect(Distribution.select(positions,0).is_empty() and Distribution.select(positions,769).is_empty(),"Reject invalid count")
	var invalid: PackedVector3Array = positions.duplicate()
	invalid[0] = Vector3.INF
	expect(Distribution.select(invalid,96).is_empty(),"Reject nonfinite cloud")
	model.free()
	print("Human groom guide distribution: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
