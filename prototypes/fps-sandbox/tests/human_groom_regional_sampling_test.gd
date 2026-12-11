extends SceneTree
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const Region = preload("res://systems/character/groom/anatomy/scalp_hairline_region.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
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
func _stats(data: Dictionary) -> Dictionary:
	var counts: Array[int] = [0,0,0]
	var occupied: Dictionary = {}
	var min_margin: float = INF
	for i: int in data.positions.size():
		var p: Vector3 = data.positions[i]
		var w: float = data.hairline_weights[i]
		var margin: float = data.margins[i]
		var valid: bool = p.is_finite() and margin>=0.0 and absf(Mask.signed_margin(p)-margin)<0.000001 and absf(w-Region.weight(p,margin))<0.000001
		if not valid:
			failures += 1
		checks += 1
		occupied[p] = true
		min_margin = minf(min_margin,margin)
		counts[0 if w>=0.5 else (1 if w>0.0 else 2)] += 1
	expect(occupied.size()==data.positions.size(),"No duplicate roots")
	return {"anterior":counts[0],"transition":counts[1],"other":counts[2],"min_margin_mm":min_margin*1000.0,"spacing_mm":data.min_spacing_m*1000.0}

func _spacing(points: PackedVector3Array, minimum: float) -> void:
	var grid: Dictionary = {}
	var nearest: float = INF
	for p: Vector3 in points:
		var cell := Vector3i((p/minimum).floor())
		for x: int in range(-1,2):
			for y: int in range(-1,2):
				for z: int in range(-1,2):
					for q: Vector3 in grid.get(cell+Vector3i(x,y,z),[]):
						nearest = minf(nearest,p.distance_to(q))
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(p)
	expect(is_finite(nearest) and nearest>=minimum-0.000001,"Biased roots respect minimum separation")
	print("REGIONAL SPACING minimum mm=",nearest*1000.0," floor mm=",minimum*1000.0)

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var roots := Roots.new()
	if not appearance.bind_model(model) or not appearance.apply(DNA.new()) or not roots.load_canonical(appearance.body_mesh().mesh):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var neutral: PackedVector3Array = roots.evaluate(body).positions
	var baseline := Samples.new()
	var biased := Samples.new()
	var small := Samples.new()
	if not expect(baseline.configure(body.mesh,neutral,24576) and biased.configure(body.mesh,neutral,24576,1.0) and small.configure(body.mesh,neutral,3072,1.0),"Full and small budgets configure"):
		quit(1)
		return
	var a: Dictionary = baseline.evaluate(body)
	var b: Dictionary = biased.evaluate(body)
	var c: Dictionary = small.evaluate(body)
	var sa: Dictionary = _stats(a)
	var sb: Dictionary = _stats(b)
	print("REGIONAL SAMPLING baseline=",sa," biased=",sb)
	expect(b.positions.size()==a.positions.size() and b.positions.size()==24576,"Fixed density budget")
	expect(sb.anterior>sa.anterior*1.15,"At least 15% more anterior roots")
	expect(sb.other>sa.other*0.80,"Other areas retain at least 80% of original samples")
	_spacing(b.positions,b.min_spacing_m)
	expect(biased.triangles.slice(0,3072*3)==small.triangles and biased.weights.slice(0,3072)==small.weights and b.hairline_weights.slice(0,3072)==c.hairline_weights,"Biased density stable prefixes")
	var original_triangles: PackedInt32Array = biased.triangles.duplicate()
	expect(not biased.configure(body.mesh,neutral,3072,NAN) and biased.triangles==original_triangles,"Invalid bias atomic refusal")
	var dna := DNA.new()
	dna.set_morph("head_width",0.6)
	expect(appearance.apply(dna),"Morph")
	var morphed: Dictionary = biased.evaluate(body)
	expect(morphed.hairline_weights==b.hairline_weights and morphed.parents==b.parents and morphed.positions!=b.positions,"Neutral regional identity preserved under morph")
	model.free()
	print("Human groom regional sampling: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
