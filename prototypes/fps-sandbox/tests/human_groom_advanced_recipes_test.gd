extends SceneTree

const Recipes = preload("res://systems/character/groom/data/advanced_groom_recipes.gd")
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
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

func _run() -> void:
	var recipes: Array[Dictionary] = Recipes.list_recipes()
	expect(recipes.size()>=6 and recipes.size()<=8,"Bounded catalog")
	expect(Recipes.get_recipe("").is_empty() and Recipes.get_recipe("unknown").is_empty(),"Unknown IDs rejected")
	var detached: Array[Dictionary] = Recipes.list_recipes()
	detached[0].options.sweep = 999.0
	detached[0].label = "mutated"
	var individual: Dictionary = Recipes.get_recipe(recipes[0].id)
	individual.options.sweep = -999.0
	expect(Recipes.list_recipes()==recipes and Recipes.get_recipe(recipes[0].id)==recipes[0],"Detached nested copies")
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var canonical := Roots.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual neutral foundation"):
		model.free()
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var fitted: Dictionary = canonical.evaluate(body)
	var surface := Surface.new()
	if not expect(surface.fit(body) and surface.prepare_contacts(),"Actual neutral contact surface"):
		model.free()
		quit(1)
		return
	var seen: Dictionary = {}
	var shapes: Dictionary = {}
	var id_sets: Dictionary = {}
	for count: int in [192,384]:
		id_sets[count] = Distribution.select(fitted.positions,count)
	for recipe: Dictionary in recipes:
		var id: String = recipe.id
		expect(not seen.has(id) and not id.is_empty() and not recipe.label.is_empty() and recipe.size()==6 and Recipes.get_recipe(id)==recipe,"Stable metadata "+id)
		seen[id] = true
		expect(recipe.guide_count in [192,384] and Set.valid_profile(recipe.profile) and not Generator._settings(recipe.options).is_empty(),"Valid options "+id)
		expect(recipe.profile<=4 or recipe.options.get("part_strength",0.0)==0.0,"No unsupported tight-coil part")
		var ids: Array[int] = id_sets[recipe.guide_count]
		for scale: float in [Recipes.MIN_LENGTH_SCALE,1.0,Recipes.MAX_LENGTH_SCALE]:
			var length: float = recipe.length_m*scale
			var generated: Dictionary = Generator.generate(fitted,ids,length,recipe.profile,recipe.options)
			if not expect(generated.size()==ids.size(),"Generate "+id+" scale "+str(scale)):
				continue
			var corrected: Dictionary = Clearance.correct(fitted,generated,surface)
			if not expect(corrected.size()==ids.size(),"Clearance "+id+" scale "+str(scale)):
				continue
			var max_knots: int = 0
			var max_length_error: float = 0.0
			var max_edge_error: float = 0.0
			var changed: int = 0
			var valid: bool = true
			for root_id: int in ids:
				var before: PackedVector3Array = generated[root_id]
				var after: PackedVector3Array = corrected[root_id]
				max_knots = maxi(max_knots,after.size())
				valid = valid and Set.valid_curve(root_id,after) and before.size()==after.size() and after[0]==before[0] and after[1]==before[1]
				changed += int(before!=after)
				var arc: float = 0.0
				for i: int in range(1,after.size()):
					var edge: float = after[i].distance_to(after[i-1])
					arc += edge
					max_edge_error = maxf(max_edge_error,absf(edge-before[i].distance_to(before[i-1])))
					if recipe.profile>0:
						valid = valid and edge<=NaturalTexture.PERIODS[recipe.profile]/NaturalTexture.SAMPLES_PER_PERIOD+0.000002
				max_length_error = maxf(max_length_error,absf(arc-length))
			expect(valid and max_knots<=Set.MAX_POINTS and max_edge_error<=0.000002 and max_length_error<=0.000002,"Length/period/root contract "+id)
			if scale==1.0:
				var signature: PackedVector3Array = corrected[ids[0]]
				for other: String in shapes:
					expect(signature!=shapes[other],"Distinct shared-root geometry "+id+" / "+other)
				shapes[id] = signature
			print("RECIPE ",id," scale=",scale," roots=",corrected.size()," knots=",max_knots," corrected=",changed," max_edge_error_um=",max_edge_error*1e6," max_length_error_um=",max_length_error*1e6)
	var sample_ids: Array[int] = [0]
	for length: float in [-0.01,0.0,1.01,NAN,INF]:
		expect(Generator.generate(fitted,sample_ids,length,0).is_empty(),"Invalid length rejected")
	expect(Generator.generate(fitted,sample_ids,0.25,9).is_empty(),"Reject tight-coil period overflow")
	expect(Generator.generate(fitted,sample_ids,0.1,10).is_empty(),"Invalid profile rejected")
	expect(Generator.generate(fitted,sample_ids,0.1,0,{"part_crown_preserve":1.1}).is_empty(),"Invalid option rejected")
	model.free()
	print("Human groom advanced recipes: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
