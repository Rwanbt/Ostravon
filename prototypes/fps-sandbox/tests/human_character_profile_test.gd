extends SceneTree

const Profile = preload("res://systems/character/human_character_profile.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const GroomDocument = preload("res://systems/character/groom/data/groom_document.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var profile = Profile.new()
	var legacy: RefCounted = DNA.new()
	legacy.skin = Color("ac8268")
	legacy.hair.set_value("hair_length",0.08)
	legacy.hair.set_value("hair_type",3.0)
	expect(profile.import_legacy_identity(legacy.to_dictionary()),"Import schema8 legacy identity")
	var original_legacy: Dictionary = profile.dna.groom.to_dictionary()
	var set := Set.new()
	expect(set.replace(0,PackedVector3Array([Vector3.ZERO,Vector3.UP*0.02,Vector3(0.01,0.04,0),Vector3(0.025,0.06,0)])),"Create real guide")
	var groom := GroomDocument.new()
	groom.curves = set
	expect(profile.import_groom(groom.to_dictionary()),"Import standalone advanced document")
	expect(profile.dna.groom.to_dictionary()==original_legacy and profile.advanced_groom.to_dictionary()==groom.to_dictionary(),"Both styles preserved independently")
	expect(profile.set_render_settings({"color":Color(0.25,0.125,0.5),"melanin":0.65,"fibers_per_root":64,"hair_shader":true,"clump_radius_m":0.006}),"Validated persistent settings")
	expect(profile.material_settings().color==Color(0.25,0.125,0.5) and profile.material_settings().size()==2,"Convert material settings only")
	var original: Dictionary = profile.to_dictionary()
	var loaded: RefCounted = Profile.from_dictionary(JSON.parse_string(JSON.stringify(original,"",true,true)))
	expect(loaded!=null and loaded.to_dictionary()==original,"JSON exact profile roundtrip")
	var copy: RefCounted = profile.snapshot()
	expect(copy!=null and copy.to_dictionary()==original and copy.dna!=profile.dna and copy.advanced_groom!=profile.advanced_groom,"Independent snapshot")
	if copy!=null:
		copy.dna.skin = Color.BLACK
		copy.render_settings.color[0] = 0.9
		expect(profile.to_dictionary()==original,"Snapshot mutations isolated")
	var workspace: RefCounted = profile.identity_for_groom()
	expect(workspace!=null and workspace.groom.uses_curves() and workspace.groom.legacy_style.to_dictionary()==original_legacy.data,"Groom workspace retains both styles in memory")
	if workspace!=null:
		workspace.groom.curves.replace(0,PackedVector3Array([Vector3.ZERO,Vector3.UP*0.01,Vector3.UP*0.02,Vector3.UP*0.03]))
		expect(profile.to_dictionary()==original,"Workspace does not alias profile")
	_verify_rejections(profile,original)
	_verify_migrations(profile,legacy,groom,original_legacy)
	_verify_file(profile)
	print("CHARACTER_PROFILE_CPU checks=",checks," failures=",failures)
	print("%d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify_rejections(profile,original: Dictionary) -> void:
	for key: String in ["format","schema_version","advanced_groom","render_settings","dna"]:
		var malformed: Dictionary = original.duplicate(true)
		malformed.erase(key)
		expect(not profile.read_dictionary(malformed) and profile.to_dictionary()==original,"Missing "+key+" rejected atomically")
	var wrong: Dictionary = original.duplicate(true)
	wrong.schema_version = 99
	expect(Profile.from_dictionary(wrong)==null,"Unknown profile version rejected")
	wrong = original.duplicate(true)
	wrong.advanced_groom.data.mesh_sha256 = "wrong"
	expect(not profile.read_dictionary(wrong) and profile.to_dictionary()==original,"Incompatible advanced mesh rejected")
	wrong = original.duplicate(true)
	wrong.dna.hair = original.advanced_groom
	expect(Profile.from_dictionary(wrong)==null,"Reject mixed identity/groom payload")
	for settings: Dictionary in [{"asset_path":"res://untrusted.tres"},{"melanin":NAN},{"fibers_per_root":1.5},{"color":[0,0,0,2]},{"hair_shader":1},{"clump_radius_m":0.02}]:
		expect(not profile.set_render_settings(settings) and profile.to_dictionary()==original,"Invalid settings atomic rejection")
	expect(not profile.import_legacy_identity({}) and not profile.import_groom({}) and profile.to_dictionary()==original,"Malformed migrations preserve profile")

func _verify_migrations(profile,legacy: RefCounted,groom: GroomDocument,legacy_doc: Dictionary) -> void:
	var raw: Dictionary = groom.curves.to_dictionary()
	expect(profile.import_groom(raw) and profile.advanced_groom.to_dictionary()==groom.to_dictionary(),"Raw GuideSet import")
	var advanced_identity: RefCounted = DNA.from_dictionary(legacy.to_dictionary())
	advanced_identity.groom = groom
	expect(profile.import_legacy_identity(advanced_identity.to_dictionary()) and profile.dna.groom.to_dictionary()==legacy_doc and profile.advanced_groom.to_dictionary()==groom.to_dictionary(),"Extract embedded advanced groom without losing legacy style")
	var old: Dictionary = legacy.to_dictionary()
	old.schema_version = 7
	old.hair = old.hair.data
	expect(profile.import_legacy_identity(old) and profile.dna.to_dictionary().schema_version==8 and profile.advanced_groom.to_dictionary()==groom.to_dictionary(),"Migrate schema7 without losing separate advanced")
	expect(Profile.from_dictionary(old)==null,"Legacy migration explicit only")

func _verify_file(profile) -> void:
	var path: String = "user://profile-cpu-%d.json"%Time.get_ticks_usec()
	var original: Dictionary = profile.to_dictionary()
	expect(profile.save(path),"Atomic profile save")
	var restored: RefCounted = Profile.load_profile(path)
	expect(restored!=null and restored.to_dictionary()==original,"File roundtrip")
	var old_bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	profile.render_settings["unknown_path"] = "res://bad"
	expect(not profile.save(path) and FileAccess.get_file_as_bytes(path)==old_bytes,"Invalid save leaves existing file intact")
	profile.render_settings.erase("unknown_path")
	expect(profile.save(path),"Replace existing file atomically")
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string("{invalid")
	file.close()
	expect(Profile.load_profile(path)==null,"Reject malformed JSON")
	file = FileAccess.open(path,FileAccess.WRITE)
	file.resize(Profile.MAX_BYTES+1)
	file.close()
	expect(Profile.load_profile(path)==null,"Reject oversized file before parsing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	expect(Profile.load_profile(path)==null,"Missing file rejected")

func expect(condition: bool,message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
