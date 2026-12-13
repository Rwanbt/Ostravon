extends SceneTree
## Expensive offline qualification against real fitted anatomy, not CI smoke.
## SHEET_POPULATION=3072 or 12288; output on stdout.
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Generator = preload("res://systems/character/groom/curves/reference_long_gravity.gd")
const MODEL = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool,msg: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",msg)
	return ok
func _run() -> void:
	var section_review: bool = "--section-review" in OS.get_cmdline_user_args()
	var script: GDScript = load("res://systems/character/groom/curves/reference_section_transport.gd" if section_review else "res://systems/character/groom/curves/reference_sheet_transport.gd")
	if not expect(script != null,"Load candidate"):
		quit(1)
		return
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	var canonical := Roots.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual body"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var neutral: Dictionary = canonical.evaluate(body)
	var population: int = int(OS.get_environment("SHEET_POPULATION"))
	if population <= 0:
		population = 12288
	var sampler := Samples.new()
	if not expect(sampler.configure(body.mesh,neutral.positions,population,1.0,0.5,0.5,0.0,1.0),"Actual sampler"):
		quit(1)
		return
	dna.set_morph("gender",-0.7)
	dna.set_morph("head_width",-0.6)
	expect(appearance.apply_anatomy(dna),"Feminine anatomy")
	var fitted: Dictionary = canonical.evaluate(body)
	var surface := Surface.new()
	expect(surface.fit(body) and surface.prepare_contacts(),"Fitted surface")
	var ids: Array[int] = []
	for id: int in 768:
		ids.append(id)
	var local: Dictionary = Clearance.correct(fitted,Generator.generate(fitted,ids,1.0,surface),surface)
	var world: Dictionary[int,PackedVector3Array] = {}
	for id: int in local:
		world[id] = Transform3D(fitted.frames[id],fitted.positions[id])*local[id]
	var samples: Dictionary = sampler.evaluate(body)
	samples.parents = sampler.part_parent_ids(neutral).parents
	var before: Dictionary = Strands.expand(samples,fitted.positions,fitted.normals,world,{},{"lock_transport":1.0,"lock_spread":0.6,"regional_taper":1.0})
	print("BASE_READY ",before.curves.size())
	var after: Dictionary = script.apply(before,samples,fitted.positions,fitted.normals,world,surface,1.0)
	if not expect(not after.is_empty() and after.curves.size()==population,"Complete candidate"):
		quit(1)
		return
	print("CANDIDATE_READY ",after.sheet_changed)
	if section_review:
		print("SECTION_BEFORE ",JSON.stringify(after.sheet_sections_before))
		print("SECTION_AFTER ",JSON.stringify(after.sheet_sections_after))
	var low: float = INF
	for p: Vector3 in fitted.positions:
		low = minf(low,p.y)
	var changed: int = 0
	var before_hits: int = 0
	var after_hits: int = 0
	var new_hits: int = 0
	var before_deep: int = 0
	var after_deep: int = 0
	var new_deep: int = 0
	var audited: int = 0
	for id: int in before.curves:
		var a: PackedVector3Array = before.curves[id]
		var b: PackedVector3Array = after.curves[id]
		expect(a[0]==b[0] and a[1]==b[1] and a.size()==b.size(),"Exact anchored root")
		var same: bool = true
		for i: int in a.size():
			same = same and absf(a[i].y-b[i].y)<0.000001 and (a[i]-b[i]).length()<=0.010001
		expect(same,"Bounded horizontal displacement, unchanged height")
		var tail: bool = true
		for i: int in range(2,a.size()):
			if a[i].y<low-0.19 and a[i-1].y<low-0.19:
				tail = tail and ((a[i]-a[i-1])-(b[i]-b[i-1])).length()<0.000001
		expect(tail,"Free tail edges unchanged")
		if a==b:
			continue
		changed += 1
		if id%8!=0:
			continue
		audited += 1
		var old_hit: bool = false
		var new_hit: bool = false
		var old_deep: bool = false
		var fresh_deep: bool = false
		for i: int in range(2,a.size()):
			if a[i]==b[i] and a[i-1]==b[i-1]:
				continue
			old_hit = old_hit or not surface.segment_contact(a[i-1],a[i]).is_empty()
			new_hit = new_hit or not surface.segment_contact(b[i-1],b[i]).is_empty()
			for t: float in [0.5,1.0]:
				var c: Dictionary = surface.nearest_contact(a[i-1].lerp(a[i],t),0.020)
				old_deep = old_deep or (c.get("sign_reliable",false) and c.signed_distance< -0.002)
				c = surface.nearest_contact(b[i-1].lerp(b[i],t),0.020)
				fresh_deep = fresh_deep or (c.get("sign_reliable",false) and c.signed_distance< -0.002)
		before_hits += int(old_hit)
		after_hits += int(new_hit)
		new_hits += int(new_hit and not old_hit)
		before_deep += int(old_deep)
		after_deep += int(fresh_deep)
		new_deep += int(fresh_deep and not old_deep)
	expect(changed==after.sheet_changed,"Accounting")
	expect(new_hits==0 and new_deep==0,"No newly observed contact")
	expect(before.parents==after.parents and before.width_scales==after.width_scales,"Unchanged metadata")
	print("SHEET_TRANSPORT ",JSON.stringify({"audit_changed_sample":audited,"population":before.curves.size(),"changed":changed,"eligible":after.sheet_eligible,"collision_refused":after.sheet_collision_refused,"refused":after.sheet_refused,"max_shift_mm":after.sheet_max_shift_mm,"max_arc_delta_mm":after.sheet_max_arc_delta_mm,"crossing_before":before_hits,"crossing_after":after_hits,"new_crossing":new_hits,"deep_before":before_deep,"deep_after":after_deep,"new_deep":new_deep}))
	model.free()
	print("SHEET_CPU checks=",checks," failures=",failures)
	print("Human groom reference sheet transport anatomy: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)
