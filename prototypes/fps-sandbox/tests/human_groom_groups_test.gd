extends SceneTree

const DNA = preload("res://systems/character/human_dna.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Document = preload("res://systems/character/groom/data/groom_document.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _fixture() -> Set:
	var document := Set.new()
	for id: int in [0,2,7,767]:
		expect(document.replace(id,NaturalTexture.generate(0.06,id%10,Vector3.DOWN,id),id%10),"Insert fixture guide")
	return document

func _run() -> void:
	_check_groups()
	_check_history()
	_check_wire()
	print("Human groom groups: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)

func _check_groups() -> void:
	var document: Set = _fixture()
	expect(document.groups().is_empty() and document.group_of(0)==-1 and document.group_of(999)==-1,"Initially ungrouped")
	var groups: Dictionary = {100:{"name":"Frange","members":[7,0]},3:{"name":"Côtés","members":[2]},42:{"name":"Empty","members":[]}}
	expect(document.replace_groups(groups),"Insert disjoint named groups")
	expect(document.groups()[100].members==[0,7] and document.group_of(0)==100 and document.group_of(7)==100 and document.group_of(2)==3 and document.group_of(767)==-1,"Canonical members and reverse lookup")
	var saved: String = document.encode()
	groups[100].members.append(767)
	var copy: Dictionary = document.groups()
	copy[100].name="Changed"
	copy[100].members.clear()
	expect(document.encode()==saved,"Input and output dictionaries do not alias live groups")
	for bad: Dictionary in [
		{-1:{"name":"Negative","members":[]}},
		{Set.MAX_GROUP_ID+1:{"name":"Too high","members":[]}},
		{"1":{"name":"String","members":[]}},
		{1:{"name":"","members":[]}},
		{1:{"name":"   ","members":[]}},
		{1:{"name":"x".repeat(65),"members":[]}},
		{1:{"name":"New\nline","members":[]}},
		{1:{"name":true,"members":[]}},
		{1:{"name":"Invalid","members":[0,0]}},
		{1:{"name":"A","members":[0]},2:{"name":"B","members":[0]}},
		{1:{"name":"Missing","members":[1]}},
		{1:{"name":"Float","members":[0.0]}},
		{1:{"name":"Bad type","members":"0"}},
		{1:{"name":"Extra","members":[],"unknown":0}}
	]:
		expect(not document.replace_groups(bad) and document.encode()==saved and document.group_of(0)==100,"Invalid group atomic rejection: "+str(bad))
	var excessive: Dictionary = {}
	for id: int in Set.ROOT_COUNT+1:
		excessive[id]={"name":"Group","members":[]}
	expect(not document.replace_groups(excessive) and document.encode()==saved,"Reject too many groups")
	var changed: PackedVector3Array = Edit.comb(document.points(0),Vector3.LEFT,0.5)
	expect(not document.replace_batch({0:changed},{0:8},{1:{"name":"Invalid","members":[999]}}) and document.encode()==saved,"Invalid groups reject geometry and profiles atomically")
	expect(document.replace(0,changed) and document.group_of(0)==100 and document.profile_for(0)==0,"Old geometry API preserves membership and profile")
	expect(document.replace_batch({1:changed},{1:8},{100:{"name":"Renamed","members":[0,1]}}) and document.group_of(1)==100 and document.profile_for(1)==8 and document.group_of(7)==-1,"Combined new root and group insertion")
	expect(document.groups().has(100) and document.groups()[100].name=="Renamed","Stable ID across rename")
	expect(document.replace_groups({Set.MAX_GROUP_ID:{"name":"é".repeat(64),"members":[1]}}) and document.group_of(1)==Set.MAX_GROUP_ID,"Inclusive ID and Unicode name limits")
	expect(document.replace_groups({}) and document.groups().is_empty() and document.group_of(1)==-1,"Clear groups without deleting guides")

func _check_history() -> void:
	var document: Set = _fixture()
	var edit := Edit.new()
	edit.bind(document)
	var initial: String = document.encode()
	var created: Dictionary = {8:{"name":"Queue","members":[0,2]},11:{"name":"Sides","members":[7]}}
	expect(not edit.update_groups(created),"No update outside active stroke")
	expect(edit.begin() and edit.update_groups(created) and edit.commit(),"Create groups in one stroke")
	var first: String = document.encode()
	expect(edit.undo() and document.encode()==initial and document.group_of(0)==-1,"Undo group creation exactly")
	expect(edit.redo() and document.encode()==first and document.group_of(0)==8,"Redo group creation exactly")
	var changed: PackedVector3Array = Edit.comb(document.points(0),Vector3.RIGHT,0.8)
	var moved: Dictionary = {8:{"name":"Renamed","members":[2]},11:{"name":"Sides","members":[0,7]}}
	expect(edit.begin() and edit.update({0:changed},{0:9},moved),"Combined group geometry/profile stroke")
	var second: String = document.encode()
	expect(document.group_of(0)==11 and document.profile_for(0)==9 and document.points(0)==changed,"Membership and geometry changed")
	expect(not edit.update({0:document.points(2)},{0:3},{8:{"name":"Invalid","members":[0,0]}}) and document.encode()==second,"Invalid combined stroke update atomic")
	expect(edit.update_groups({}) and document.groups().is_empty() and edit.cancel() and document.encode()==first,"Cancel restores original groups and geometry")
	expect(edit.begin() and edit.update({0:changed},{0:9},moved) and edit.commit() and document.encode()==second,"Commit combined edit")
	expect(edit.undo() and document.encode()==first,"Undo combined edit byte exact")
	expect(edit.redo() and document.encode()==second,"Redo combined edit byte exact")
	expect(edit.begin() and edit.update_groups({}) and edit.commit(),"Delete all groups")
	var cleared: String = document.encode()
	expect(document.group_of(0)==-1 and document.points(0)==changed,"Delete groups not guides")
	expect(edit.undo() and document.encode()==second,"Undo group deletion")
	expect(edit.begin() and edit.update_groups(document.groups()) and edit.commit() and edit.redo() and document.encode()==cleared,"No-op group edit preserves redo")
	expect(edit.undo() and document.encode()==second,"Undo deletion again")
	expect(edit.begin() and edit.update_groups({90:{"name":"New branch","members":[0]}}) and edit.commit() and not edit.redo(),"New group edit invalidates redo")
	expect(edit.undo() and document.encode()==second,"Undo branching group edit")

func _check_wire() -> void:
	var document: Set = _fixture()
	var dna: RefCounted = DNA.new()
	var legacy: Dictionary = dna.to_dictionary()
	expect(document.replace_groups({100:{"name":"Mèches","members":[7,0]},4:{"name":"Empty","members":[]}}),"Wire fixture groups")
	dna.groom.curves = document
	var wire: Dictionary = dna.to_dictionary()
	var data: Dictionary = wire.hair.data
	expect(wire.hair.schema_version==5 and wire.hair.format=="rooted_curves_v4" and data.schema_version==5,"Explicit nested and standalone schema5")
	expect(data.groups[0].id==4 and data.groups[1].id==100 and data.groups[1].members==[0,7],"Deterministic sorted wire representation")
	var decoded: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(wire,"",true,true)))
	expect(decoded!=null and decoded.to_dictionary()==wire and decoded.groom.curves.group_of(7)==100,"Full identity JSON roundtrip")
	var standalone := Set.new()
	expect(standalone.decode(document.encode()) and standalone.encode()==document.encode(),"Standalone exact roundtrip")
	var schema3: Dictionary = wire.duplicate(true)
	schema3.hair.schema_version=3
	schema3.hair.format="rooted_curves_v2"
	schema3.hair.data.schema_version=3
	schema3.hair.data.erase("groups")
	schema3.hair.data.erase("accessories")
	var migrated: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(schema3,"",true,true)))
	expect(migrated!=null and migrated.groom.curves.groups().is_empty() and migrated.to_dictionary().hair.schema_version==5,"Schema3 migration adds empty groups")
	if migrated!=null:
		for id: int in document.ids():
			expect(migrated.groom.curves.points(id)==document.points(id) and migrated.groom.curves.profile_for(id)==document.profile_for(id),"Migration preserves geometry and profile")
	expect(standalone.read_dictionary(schema3.hair.data) and standalone.groups().is_empty(),"Standalone migration clears previous groups")
	var schema2: Dictionary = schema3.duplicate(true)
	schema2.hair.schema_version=2
	schema2.hair.format="rooted_curves_v1"
	schema2.hair.data.erase("schema_version")
	schema2.hair.data.parameters.profile=5
	for entry: Dictionary in schema2.hair.data.guides:
		entry.erase("profile")
	var older: RefCounted = DNA.from_dictionary(schema2)
	expect(older!=null and older.groom.curves.groups().is_empty() and older.groom.curves.profile_for(7)==5,"Schema2 migrates profile and empty groups")
	var v7: Dictionary = legacy.duplicate(true)
	v7.schema_version=7
	v7.hair=legacy.hair.data
	var raw: RefCounted = DNA.from_dictionary(v7)
	expect(raw!=null and raw.to_dictionary()==legacy and not raw.groom.uses_curves(),"Raw V7 legacy compatibility")
	var original: String = document.encode()
	for bad: Variant in [
		null,{},[{"id":1,"name":"A","members":[0,0]}],
		[{"id":1,"name":"A","members":[0]},{"id":1.0,"name":"B","members":[7]}],
		[{"id":1,"name":"A","members":[0]},{"id":2,"name":"B","members":[0]}],
		[{"id":1.5,"name":"A","members":[0]}],
		[{"id":NAN,"name":"A","members":[0]}],
		[{"id":1,"name":"A","members":[1]}],
		[{"id":1,"name":"A","members":[0.5]}],
		[{"id":1,"name":"A","members":[true]}],
		[{"id":1,"name":"A","members":[INF]}],
		[{"id":1,"name":"","members":[]}],
		[{"id":1,"name":"A","members":[],"extra":0}]
	]:
		var broken: Dictionary = document.to_dictionary()
		broken.groups=bad
		expect(not document.read_dictionary(broken) and document.encode()==original and document.group_of(7)==100,"Malformed wire group rejection atomic")
	var missing: Dictionary = document.to_dictionary()
	missing.erase("groups")
	expect(not document.read_dictionary(missing) and document.encode()==original,"Missing schema5 groups rejected")
	var nested := Document.new()
	expect(nested.read_dictionary(wire.hair,8),"Nested current schema read")
	var original_nested: Dictionary = nested.to_dictionary()
	var mismatch: Dictionary = schema3.hair.duplicate(true)
	mismatch.data=data.duplicate(true)
	expect(not nested.read_dictionary(mismatch,8) and nested.to_dictionary()==original_nested,"Mislabeled nested schema atomic rejection")
