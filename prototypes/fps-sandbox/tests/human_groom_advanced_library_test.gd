extends SceneTree

const Library = preload("res://systems/character/groom/data/advanced_groom_library.gd")
const Recipes = preload("res://systems/character/groom/data/advanced_groom_recipes.gd")
const Profile = preload("res://systems/character/human_character_profile.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var owner := Node3D.new()
	root.add_child(owner)
	var source := Profile.new()
	source.dna.hair.colors.hair_color = Color("#805633")
	expect(source.set_render_settings({"melanin":0.3,"variation":0.4}),"Source material")
	var original: Dictionary = source.to_dictionary()
	var results: Dictionary = {}
	var ids: Array[String] = ["straight_short_sweep","straight_side_part","straight_long_part","wavy_soft","wavy_long","curl_3a","coil_4a","coil_4c"]
	for id: String in ids:
		var recipe: Dictionary = Recipes.get_recipe(id)
		var started: int = Time.get_ticks_usec()
		var built: RefCounted = Library.build_profile(source,owner,id)
		expect(owner.get_child_count()==0 and source.to_dictionary()==original,"No temp model or source mutation "+id)
		if _verify(built,source,recipe,1.0):
			results[id] = built
			print("ADVANCED_LIBRARY ",id," guides=",built.advanced_groom.curves.ids().size()," elapsed_ms=",(Time.get_ticks_usec()-started)/1000.0)
	expect(results.size()==ids.size(),"All eight recipes accepted")
	var repeated: RefCounted = Library.build_profile(source,owner,"straight_side_part")
	expect(repeated!=null and results.has("straight_side_part") and repeated.to_dictionary()==results.straight_side_part.to_dictionary(),"Deterministic same recipe")
	var morphed := Profile.new()
	morphed.dna.set_morph("height",0.35)
	morphed.dna.set_morph("head_width",0.6)
	morphed.dna.set_morph("head_height",-0.45)
	expect(morphed.set_render_settings({"color":Color("#a56b44"),"melanin":0.7,"root_darkening":0.25}),"Explicit pigment and advanced material")
	var before_morph: Dictionary = morphed.to_dictionary()
	var long_recipe: Dictionary = Recipes.get_recipe("straight_long_part")
	var fitted: RefCounted = Library.build_profile(morphed,owner,"straight_long_part",1.15)
	if _verify(fitted,morphed,long_recipe,1.15):
		expect(fitted.render_settings==morphed.render_settings,"Preserve explicit pigment and material exactly")
		if results.has("straight_long_part"):
			expect(fitted.advanced_groom.curves.ids()==results.straight_long_part.advanced_groom.curves.ids(),"Canonical neutral selection across morphology")
			expect(fitted.advanced_groom.to_dictionary()!=results.straight_long_part.advanced_groom.to_dictionary(),"Changed fitted geometry and length")
		_verify_contact(owner,fitted)
		var decoded: RefCounted = Profile.from_dictionary(fitted.to_dictionary())
		expect(decoded!=null and decoded.to_dictionary()==fitted.to_dictionary(),"Document/profile roundtrip")
		var path: String = "user://advanced-library-test-%d.json"%Time.get_ticks_usec()
		expect(fitted.save(path),"Profile save")
		var restored: RefCounted = Profile.load_profile(path)
		expect(restored!=null and restored.dna.to_dictionary()==fitted.dna.to_dictionary() and restored.advanced_groom.to_dictionary()==fitted.advanced_groom.to_dictionary() and restored.material_settings().color.is_equal_approx(fitted.material_settings().color),"Disk profile roundtrip")
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		var snapshot: Dictionary = fitted.to_dictionary()
		var replacement: RefCounted = Library.build_profile(fitted,owner,"straight_short_sweep",0.75)
		expect(replacement!=null and replacement.advanced_groom.to_dictionary()!=snapshot.advanced_groom and replacement.render_settings==fitted.render_settings and fitted.to_dictionary()==snapshot,"Replace existing advanced style without mutating source")
	expect(owner.get_child_count()==0 and morphed.to_dictionary()==before_morph,"Morphed source and temporary nodes preserved")
	for scale: float in [0.74,1.26,NAN,INF]:
		expect(Library.build_profile(source,owner,"straight_short_sweep",scale)==null,"Reject invalid scale")
	expect(Library.build_profile(source,owner,"missing")==null and Library.build_profile(null,owner,"straight_short_sweep")==null and Library.build_profile(source,null,"straight_short_sweep")==null,"Reject invalid recipe/source/owner")
	var detached := Node.new()
	expect(Library.build_profile(source,detached,"straight_short_sweep")==null,"Reject detached owner")
	detached.free()
	expect(owner.get_child_count()==0 and source.to_dictionary()==original,"Failures atomic")
	owner.free()
	print("ADVANCED_LIBRARY_CPU checks=",checks," failures=",failures)
	print("Human groom advanced library: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify(built: RefCounted,source: RefCounted,recipe: Dictionary,scale: float) -> bool:
	if not expect(built!=null and built!=source and built.advanced_groom!=null,"Detached preset profile "+str(recipe.get("id"))):
		return false
	var guides = built.advanced_groom.curves
	expect(built.dna.to_dictionary()==source.dna.to_dictionary(),"Preserve source identity")
	expect(guides.ids().size()==recipe.guide_count and guides.parameters().profile==recipe.profile and guides.parameters().fiber_radius_m==0.00004,"Recipe count/profile and physical radius")
	var expected: Color = source.material_settings().get("color",source.dna.hair.colors.hair_color)
	expect(built.material_settings().color.is_equal_approx(expected),"Preserved pigment")
	var material: Dictionary = built.render_settings.duplicate(true)
	var prior: Dictionary = source.render_settings.duplicate(true)
	material.erase("color")
	prior.erase("color")
	expect(material==prior,"Preserved non-color settings")
	for id: int in guides.ids():
		var points: PackedVector3Array = guides.points(id)
		var length: float = 0.0
		for i: int in range(1,points.size()):
			length += points[i].distance_to(points[i-1])
		expect(Set.valid_curve(id,points) and guides.profile_for(id)==recipe.profile and absf(length-recipe.length_m*scale)<0.000002 and points[1].x==0.0 and points[1].z==0.0,"Valid anchored guide and requested length")
	return true

func _verify_contact(owner: Node,built: RefCounted) -> void:
	var model: Node3D = MODEL.instantiate()
	model.hide()
	owner.add_child(model)
	var appearance := Appearance.new()
	var roots := Roots.new()
	var surface := Surface.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(built.dna),"Contact fixture anatomy"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	if not expect(roots.load_canonical(body.mesh) and surface.fit(body) and surface.prepare_contacts(),"Contact fixture surface"):
		model.free()
		return
	var fitted: Dictionary = roots.evaluate(body)
	var guides = built.advanced_groom.curves
	var crossings: int = 0
	var inward: int = 0
	var reliable: int = 0
	var ids: Array[int] = guides.ids()
	for index: int in range(0,ids.size(),8):
		var id: int = ids[index]
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var points: PackedVector3Array = frame*guides.points(id)
		for i: int in range(1,points.size()):
			if i>1:
				crossings += int(not surface.segment_contact(points[i-1],points[i]).is_empty())
			for point: Vector3 in [points[i],points[i-1].lerp(points[i],0.5)]:
				var contact: Dictionary = surface.nearest_contact(point,0.020)
				if contact.get("sign_reliable",false):
					reliable += 1
					inward += int(contact.signed_distance< -0.002)
	expect(crossings==0 and inward==0 and reliable>0,"Morphed corrected long guides contact proxy")
	print("ADVANCED_LIBRARY_CONTACT crossings=",crossings," inward=",inward," reliable=",reliable)
	model.free()

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
