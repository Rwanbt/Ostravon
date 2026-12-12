extends RefCounted
## Synchronous, explicit preset authoring (never a per-frame operation).
## Generate against the supplied identity's fitted rest anatomy. Canonical
## neutral root selection is independent of morphology. Curves remain local
## to their follicles; no physics/radius tuning or renderer resources persist.
const Profile = preload("res://systems/character/human_character_profile.gd")
const Recipes = preload("res://systems/character/groom/data/advanced_groom_recipes.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const MIN_LENGTH_SCALE: float = 0.75
const MAX_LENGTH_SCALE: float = 1.25

## Returns a detached profile or null, never changes source. Invalid scale,
## underresolved length, invalid recipe or failed anatomical correction
## rejects the entire preset. Call only on the main thread with a live owner.
static func build_profile(source: RefCounted, owner: Node, preset_id: String, length_scale: float = 1.0) -> RefCounted:
	if not Thread.is_main_thread() or not is_instance_valid(owner) or not owner.is_inside_tree() or owner.is_queued_for_deletion():
		return null
	if not source is Profile or not is_finite(length_scale) or length_scale<MIN_LENGTH_SCALE or length_scale>MAX_LENGTH_SCALE:
		return null
	var recipe: Dictionary = Recipes.get_recipe(preset_id)
	if recipe.is_empty() or recipe.get("id")!=preset_id or not recipe.get("guide_count") is int or recipe.guide_count<1 or recipe.guide_count>Set.ROOT_COUNT or not Set.valid_profile(recipe.get("profile",-1)) or not recipe.get("options") is Dictionary:
		return null
	var raw_length: Variant = recipe.get("length_m")
	if not (raw_length is float or raw_length is int) or not is_finite(float(raw_length)):
		return null
	var length: float = float(raw_length)*length_scale
	if length<Set.MIN_LENGTH or length>Set.MAX_LENGTH:
		return null
	var candidate: RefCounted = source.snapshot()
	if candidate==null:
		return null
	var model: Node3D = MODEL.instantiate()
	model.hide()
	model.top_level = true
	owner.add_child(model)
	var document: Dictionary = _generate(model,candidate,recipe,length)
	model.free()
	if document.is_empty() or not candidate.import_groom(document):
		return null
	if not candidate.render_settings.has("color"):
		var settings: Dictionary = candidate.render_settings.duplicate(true)
		settings["color"] = candidate.dna.hair.colors.hair_color
		if not candidate.set_render_settings(settings):
			return null
	return candidate

static func _generate(model: Node3D,candidate: RefCounted,recipe: Dictionary,length: float) -> Dictionary:
	var appearance := Appearance.new()
	if not appearance.bind_model(model):
		return {}
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not canonical.load_canonical(body.mesh):
		return {}
	var neutral: Dictionary = canonical.evaluate(body)
	if neutral.is_empty():
		return {}
	var ids: Array[int] = Distribution.select(neutral.positions,recipe.guide_count)
	if ids.size()!=recipe.guide_count or not appearance.apply_anatomy(candidate.dna):
		return {}
	var fitted: Dictionary = canonical.evaluate(body)
	var curves: Dictionary = Generator.generate(fitted,ids,length,recipe.profile,recipe.options)
	if curves.size()!=ids.size():
		return {}
	var surface := Surface.new()
	if not surface.fit(body) or not surface.prepare_contacts():
		return {}
	var corrected: Dictionary = Clearance.correct(fitted,curves,surface)
	if corrected.size()!=ids.size():
		return {}
	var guides := Set.new()
	var parameters: Dictionary = Set.DEFAULT_PARAMETERS.duplicate()
	parameters["profile"] = recipe.profile
	if not guides.set_parameters(parameters) or not guides.replace_batch(corrected):
		return {}
	return guides.to_dictionary()
