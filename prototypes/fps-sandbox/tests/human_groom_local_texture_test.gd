extends SceneTree

const DNA = preload("res://systems/character/human_dna.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Document = preload("res://systems/character/groom/data/groom_document.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const TextureTools = preload("res://systems/character/groom/editing/guide_texture_tools.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Growth = preload("res://systems/character/groom/editing/guide_growth.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition


func _run() -> void:
	_check_profiles()
	_check_invalid_and_resolution()
	_check_transactions()
	_check_migration()
	_check_mixed_growth()
	print("Human groom local texture: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


func _length(points: PackedVector3Array) -> float:
	var guide := Guide.new()
	return guide.arc_length() if guide.initialize(points) else INF


func _mean_turn(points: PackedVector3Array) -> float:
	var total: float = 0.0
	for index: int in range(2,points.size()):
		total += (points[index]-points[index-1]).angle_to(points[index-1]-points[index-2])
	return total/maxi(1,points.size()-2)


func _check_profiles() -> void:
	var source: PackedVector3Array = NaturalTexture.generate(0.12,0,Vector3.DOWN,83)
	var straight: PackedVector3Array = TextureTools.retexture(source,0,1.0,41,0)
	var previous: PackedVector3Array = PackedVector3Array()
	for profile: int in NaturalTexture.NAMES.size():
		var label: String = NaturalTexture.NAMES[profile]
		var result: PackedVector3Array = TextureTools.retexture(source,profile,1.0,41,0)
		if not expect(Set.valid_curve(0,result),"Valid result "+label):
			continue
		expect(result[0]==source[0] and result[1]==source[1],"Exact pins "+label)
		expect(absf(_length(result)-_length(source))<=0.000002,"Arc length preserved "+label)
		expect(result==TextureTools.retexture(source,profile,1.0,41,0),"Deterministic "+label)
		expect(result.size()<=Set.MAX_POINTS,"Capacity "+label)
		if profile>0:
			expect(result!=previous and result!=straight,"Distinct curve "+label)
			expect(result!=TextureTools.retexture(source,profile,1.0,42,0),"Seed controls phase "+label)
			var maximum_step: float = 0.0
			for i: int in range(2,result.size()):
				maximum_step = maxf(maximum_step,result[i].distance_to(result[i-1]))
			expect(maximum_step<=minf(TextureTools.MAX_STEP,NaturalTexture.PERIODS[profile]/TextureTools.CURL_SAMPLES)+0.000001,"Resolved free segment sampling "+label)
			var half: PackedVector3Array = TextureTools.retexture(source,profile,0.5,41,0)
			expect(Set.valid_curve(0,half) and absf(_length(half)-_length(source))<=0.000002,"Partial strength preserves arc "+label)
			expect(half!=result,"Partial strength affects geometry "+label)
		previous = result
		var restored: PackedVector3Array = TextureTools.retexture(result,0,1.0,41,profile)
		expect(Set.valid_curve(0,restored) and absf(_length(restored)-_length(source))<=0.000002,"Straightening preserves arc "+label)
		expect(restored[0]==source[0] and restored[1]==source[1],"Straightening preserves pins "+label)
		if profile>=4:
			expect(_mean_turn(restored)<_mean_turn(result),"Straightening reduces mean angular turn "+label)
		print("Texture ",label," points=",result.size()," arc_m=",_length(result)," mean_turn_deg=",rad_to_deg(_mean_turn(result))," straightened_deg=",rad_to_deg(_mean_turn(restored)))


func _check_invalid_and_resolution() -> void:
	var source: PackedVector3Array = NaturalTexture.generate(0.4,0,Vector3.DOWN,7)
	var snapshot: PackedVector3Array = source.duplicate()
	expect(TextureTools.retexture(source,9,1.0,7).is_empty(),"Reject tight texture exceeding sample capacity")
	expect(TextureTools.retexture(source,9,0.0,7)==source,"Zero strength exact no-op, no resampling")
	expect(TextureTools.retexture(source,-1,1.0,7).is_empty(),"Reject invalid target")
	expect(TextureTools.retexture(source,1,1.0,7,10).is_empty(),"Reject invalid source profile")
	for strength: float in [NAN,INF,-0.01,1.01]:
		expect(TextureTools.retexture(source,1,strength,7).is_empty(),"Reject invalid strength")
	expect(TextureTools.retexture(PackedVector3Array(),0,1.0,7).is_empty(),"Reject invalid geometry")
	expect(source==snapshot,"Texture tool never modifies source array")


func _check_transactions() -> void:
	var document := Set.new()
	var source: PackedVector3Array = NaturalTexture.generate(0.08,0,Vector3.DOWN,10)
	expect(document.replace(1,source) and document.replace(2,source,3),"Initial distinct profiles")
	expect(document.profile_for(1)==0 and document.profile_for(2)==3 and document.profile_for(99)==-1,"Explicit local lookup")
	var parameters: Dictionary = document.parameters()
	parameters.profile = 6
	expect(document.set_parameters(parameters) and document.profile_for(1)==0 and document.profile_for(2)==3,"Default does not alter authored profiles")
	expect(document.replace(3,source) and document.profile_for(3)==6,"New guide inherits current default")
	var initial: String = document.encode()
	var edited: PackedVector3Array = TextureTools.retexture(source,8,1.0,11,document.profile_for(1))
	var edit := Edit.new()
	edit.bind(document)
	expect(edit.begin() and edit.update({1:edited},{1:8}),"Local geometry and metadata edit")
	expect(document.profile_for(1)==8 and document.points(2)==source and document.profile_for(2)==3,"Neighbor untouched")
	var changed: String = document.encode()
	expect(not edit.update({1:source},{2:2.5}) and document.encode()==changed,"Invalid profile rejects whole stroke update")
	expect(not edit.update({2:PackedVector3Array()},{1:1}) and document.encode()==changed,"Invalid geometry rejects local metadata")
	expect(not edit.update({},{99:1}) and document.encode()==changed,"Reject missing guide in metadata edit")
	expect(edit.commit() and edit.undo() and document.encode()==initial,"Undo geometry and profile byte-exact")
	expect(edit.redo() and document.encode()==changed,"Redo geometry and profile byte-exact")
	expect(edit.begin() and edit.update({1:source},{1:2}) and edit.update({},{2:4}) and edit.cancel() and document.encode()==changed,"Cancel multi-update restores all local state")
	expect(edit.begin() and edit.update({},{1:7}) and edit.commit(),"Metadata-only history")
	expect(edit.undo() and document.encode()==changed,"Undo metadata-only")
	expect(edit.redo() and document.profile_for(1)==7 and document.points(1)==edited,"Redo metadata-only")
	expect(document.replace(1,source) and document.profile_for(1)==7,"Geometry replacement preserves profile")
	expect(document.replace_batch({2:edited}) and document.profile_for(2)==3,"Geometry batch preserves profile")
	var previous: String = document.encode()
	expect(not document.replace_batch({4:source},{4:99}) and document.encode()==previous,"New guide batch with invalid metadata atomic")
	expect(not document.replace_batch({2:source},{8:1}) and document.encode()==previous,"Unknown local profile rejects entire batch")
	expect(document.replace_batch({4:source},{4:2}) and document.profile_for(4)==2,"Atomic new guide with explicit profile")


func _check_migration() -> void:
	var dna: RefCounted = DNA.new()
	var legacy_identity: Dictionary = dna.to_dictionary()
	var document := Set.new()
	var source: PackedVector3Array = NaturalTexture.generate(0.08,0,Vector3.DOWN,10)
	expect(document.replace(1,source,2) and document.replace(2,source,9),"Mixed migration fixture")
	dna.groom.curves = document
	var wire: Dictionary = dna.to_dictionary()
	expect(wire.hair.schema_version==5 and wire.hair.format=="rooted_curves_v4" and wire.hair.data.schema_version==5,"Explicit nested and standalone version")
	var decoded: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(wire,"",true,true)))
	expect(decoded!=null and decoded.to_dictionary()==wire and decoded.groom.curves.profile_for(1)==2 and decoded.groom.curves.profile_for(2)==9,"Mixed V8 identity exact JSON roundtrip")
	var standalone := Set.new()
	expect(standalone.decode(document.encode()) and standalone.encode()==document.encode(),"Mixed standalone exact roundtrip")
	var schema3: Dictionary = wire.duplicate(true)
	schema3.hair.schema_version = 3
	schema3.hair.format = "rooted_curves_v2"
	schema3.hair.data.schema_version = 3
	schema3.hair.data.erase("groups")
	schema3.hair.data.erase("accessories")
	var migrated3: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(schema3,"",true,true)))
	expect(migrated3!=null and migrated3.to_dictionary()==wire,"Schema3 preserves all local profiles and geometry")
	var old: Dictionary = schema3.duplicate(true)
	old.hair.schema_version = 2
	old.hair.format = "rooted_curves_v1"
	old.hair.data.erase("schema_version")
	old.hair.data.parameters.profile = 6
	for entry: Dictionary in old.hair.data.guides:
		entry.erase("profile")
	var migrated: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(old,"",true,true)))
	expect(migrated!=null and migrated.groom.curves.profile_for(1)==6 and migrated.groom.curves.profile_for(2)==6,"Schema2 migrates global profile per guide")
	if migrated!=null:
		expect(migrated.groom.curves.points(1)==source and migrated.groom.curves.points(2)==source and migrated.to_dictionary().hair.schema_version==5,"Migration preserves geometry and writes latest schema")
	expect(standalone.read_dictionary(old.hair.data) and standalone.profile_for(1)==6,"Unversioned standalone schema2 migrates")
	var legacy: RefCounted = DNA.from_dictionary(legacy_identity)
	expect(legacy!=null and legacy.to_dictionary()==legacy_identity,"Legacy V7-format identity unchanged")
	var actual_v7: Dictionary = legacy_identity.duplicate(true)
	actual_v7.schema_version = 7
	actual_v7.hair = legacy_identity.hair.data.duplicate(true)
	var upgraded: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(actual_v7,"",true,true)))
	expect(upgraded!=null and not upgraded.groom.uses_curves() and upgraded.to_dictionary()==legacy_identity,"Raw V7 identity migrates to unchanged V8 legacy representation")
	var original: String = document.encode()
	for bad: Variant in [-1,10,1.5,NAN,INF,"3",true,null]:
		var broken: Dictionary = document.to_dictionary()
		broken.guides[1].profile = bad
		expect(not document.read_dictionary(broken) and document.encode()==original,"Invalid persisted profile atomic rejection: "+str(bad))
	var missing: Dictionary = document.to_dictionary()
	missing.guides[0].erase("profile")
	expect(not document.read_dictionary(missing) and document.encode()==original,"Missing schema5 profile rejected")
	var version: Dictionary = document.to_dictionary()
	version.schema_version = 6
	expect(not document.read_dictionary(version) and document.encode()==original,"Unknown standalone schema rejected")
	var nested := Document.new()
	expect(nested.read_dictionary(wire.hair,8),"Current nested document accepted")
	var original_nested: Dictionary = nested.to_dictionary()
	var mismatch: Dictionary = old.hair.duplicate(true)
	mismatch.data = wire.hair.data.duplicate(true)
	expect(not nested.read_dictionary(mismatch,8) and nested.to_dictionary()==original_nested,"Mislabeled nested schema rejected atomically")


func _check_mixed_growth() -> void:
	var document := Set.new()
	var source: PackedVector3Array = NaturalTexture.generate(0.06,0,Vector3.DOWN,15)
	var curled: PackedVector3Array = TextureTools.retexture(source,7,1.0,16,0)
	expect(document.replace(1,source,0) and document.replace(2,curled,7),"Mixed texture growth fixture")
	for id: int in [1,2]:
		var before: PackedVector3Array = document.points(id)
		var grown: PackedVector3Array = Growth.extend(before,0.075,document.profile_for(id),16)
		if not expect(Set.valid_curve(id,grown) and grown.size()>before.size(),"Growth accepts local texture "+str(id)):
			continue
		expect(absf(_length(grown)-0.075)<0.000002,"Growth reaches target arc")
		expect(grown.slice(0,before.size())==before,"Growth preserves old geometry")
		var tail: PackedVector3Array = grown.slice(before.size()-2)
		if id==1:
			expect(_mean_turn(tail)<0.0001,"Straight local guide grows straight")
		else:
			expect(_mean_turn(tail)>0.05,"Curled local guide grows textured")
