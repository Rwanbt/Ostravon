extends SceneTree

const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Document = preload("res://systems/character/groom/data/groom_document.gd")
const AXIS: Vector3 = Vector3(0.0,0.6,-0.8)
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


func _record(members: Array, kind: int = 0) -> Dictionary:
	return {"name":"Attache", "kind":kind, "members":members, "fraction":0.45,
		"radius_m":0.004,"axis":AXIS,"color":Color(0.25,0.5,0.75,0.625)}


func _curve(length: float = 0.12) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i: int in 13:
		points.append(Vector3.UP*length*float(i)/12.0)
	return points


func _fixture() -> Set:
	var document := Set.new()
	for id: int in [0,1,2,3,7,9]:
		expect(document.replace(id,_curve(),id%10),"Insert fixture guide")
	expect(document.replace_groups({42:{"name":"Frange","members":[9,0,1]}}),"Initial independent group")
	return document


func _run() -> void:
	_runtime()
	_history()
	_migrations()
	_malformed_wire()
	print("Human groom accessories: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


func _runtime() -> void:
	var document: Set = _fixture()
	expect(document.accessories().is_empty(),"Initially no accessories")
	var records: Dictionary = {100:_record([9,7],2),8:_record([3,2],1),0:_record([1,0])}
	expect(document.replace_batch({}, {}, null,records),"All three accessory kinds and multiple IDs")
	var canonical: Dictionary = document.accessories()
	expect(canonical.keys()==[0,8,100] and canonical[100].members==[7,9],"Sort accessory IDs and members")
	records[0].members.clear()
	records[8].name="Modified input"
	var copy: Dictionary = document.accessories()
	copy[100].members.clear()
	copy[0].color=Color.BLACK
	expect(document.accessories()==canonical,"Deep-copy input and output")
	expect(document.group_of(0)==42 and document.group_of(9)==42,"Accessory membership independent of named group")
	expect(document.replace_groups({4:{"name":"Moved","members":[0,7]}}) and document.accessories()==canonical,"Group changes preserve accessories")
	expect(document.replace(0,_curve(0.2),7) and document.accessories()==canonical,"Single guide replacement preserves references")
	expect(document.replace_batch({1:_curve(0.16)}, {2:9}) and document.accessories()==canonical,"Batch geometry and profile preserve references")
	var original: String = document.encode()
	for bad: Variant in [[],true,{"0":_record([0,1])},{-1:_record([0,1])},{2147483648:_record([0,1])},
		{0:_record([0])},{0:_record([0,0])},{0:_record([0,5])},{0:_record([0,1.0])},
		{0:_record([0,1]),1:_record([1,2])}]:
		expect(not document.replace_batch({0:_curve(0.3)},{1:4},{},bad) and document.encode()==original,"Invalid runtime batch atomic")
	for field: String in ["name","kind","members","fraction","radius_m","axis","color"]:
		var entry: Dictionary = _record([0,1])
		entry.erase(field)
		entry["extra"] = 0
		expect(not document.replace_batch({}, {}, null,{0:entry}) and document.encode()==original,"Exact runtime keys: "+field)
	for invalid: Array in [
		["name",""],["name","\n"],["name","x".repeat(65)],["name",7],
		["kind",3],["kind",1.0],["kind",true],
		["fraction",0.249],["fraction",0.901],["fraction",NAN],["fraction","0.5"],
		["radius_m",0.00049],["radius_m",0.0501],["radius_m",INF],
		["axis",Vector3.ZERO],["axis",Vector3(0,0.6,-0.7)],["axis",Vector3.INF],["axis",[0,1,0]],
		["color",Color(-0.1,0,0,1)],["color",Color(0,0,0,1.1)],["color",Color(NAN,0,0,1)],["color",[0,0,0,1]]]:
		var entry: Dictionary = _record([0,1])
		entry[invalid[0]]=invalid[1]
		expect(not document.replace_batch({}, {}, null,{0:entry}) and document.encode()==original,"Invalid runtime field: "+str(invalid[0]))
	expect(document.replace_batch({5:_curve(),6:_curve()}, {}, null,{17:_record([5,6])}),"New guides and their accessory in same atomic batch")
	expect(document.accessories()[17].members==[5,6],"New references resolved against candidate geometry")
	expect(document.replace_batch({}, {}, null,{}) and document.accessories().is_empty() and document.count()==8,"Clear accessories without deleting guides")
	_bounds()


func _bounds() -> void:
	var document := Set.new()
	for id: int in 130:
		document.replace(id,_curve())
	var entries: Dictionary = {}
	for id: int in 64:
		entries[id] = _record([id*2,id*2+1])
	expect(document.replace_batch({}, {}, null,entries),"Exactly 64 accessories accepted")
	var original: String = document.encode()
	entries[64] = _record([128,129])
	expect(not document.replace_batch({}, {}, null,entries) and document.encode()==original,"65 accessories rejected atomically")
	var members: Array[int] = []
	for id: int in 24:
		members.append(id)
	var entry: Dictionary = _record(members)
	entry.fraction=0.25
	entry.radius_m=0.0005
	expect(document.replace_batch({}, {}, null,{0:entry}),"24 members and inclusive lower limits")
	entry.fraction=0.9
	entry.radius_m=0.05
	expect(document.replace_batch({}, {}, null,{0:entry}),"Inclusive upper limits")
	original = document.encode()
	members.append(24)
	expect(not document.replace_batch({}, {}, null,{0:entry}) and document.encode()==original,"25 members rejected")


func _history() -> void:
	var document: Set = _fixture()
	var edit := Edit.new()
	edit.bind(document)
	var first: String = document.encode()
	var records: Dictionary = {1:_record([0,1])}
	expect(not edit.update_accessories(records),"No active transaction")
	expect(edit.begin() and edit.update_accessories(records),"Create accessory preview")
	var preview: String = document.encode()
	expect(not edit.update({0:_curve(0.2)}, {1:9}, {},{2:_record([0,6])}) and document.encode()==preview,"Invalid mixed update leaves preview unchanged")
	records[1].name="Renamed"
	expect(edit.update({0:_curve(0.2)}, {1:9}, {4:{"name":"Moved","members":[1,2]}},records),"Mixed geometry/profile/group/accessory update")
	var mixed: String = document.encode()
	expect(edit.commit() and edit.undo() and document.encode()==first,"Undo mixed transaction restores entire original state")
	expect(edit.redo() and document.encode()==mixed,"Redo mixed transaction restores exact state")
	expect(edit.begin() and edit.update_accessories({}) and edit.update({0:_curve(0.1)}, {}, {}) and edit.cancel() and document.encode()==mixed,"Cancel multi-update restores all fields")
	expect(edit.begin() and edit.update_accessories({}) and edit.commit(),"Remove accessory history entry")
	var removed: String = document.encode()
	expect(edit.undo() and document.encode()==mixed,"Undo accessory-only deletion")
	expect(edit.begin() and edit.update_accessories(document.accessories()) and edit.commit() and edit.redo() and document.encode()==removed,"No-op preserves redo")
	expect(edit.undo() and document.encode()==mixed,"Undo deletion again")
	expect(edit.begin() and edit.update({0:_curve(0.24)}) and edit.commit() and document.accessories()==records,"Geometry-only edit keeps references")
	expect(not edit.redo(),"New transaction clears redo")
	expect(edit.undo() and document.encode()==mixed,"Geometry-only undo keeps accessory")
	expect(edit.undo() and document.encode()==first,"Undo initial mixed transaction")
	expect(edit.redo() and document.encode()==mixed,"Redo initial mixed transaction")


func _migrations() -> void:
	var document: Set = _fixture()
	expect(document.replace_batch({}, {}, null,{31:_record([9,7],2),4:_record([1,0],1)}),"Wire accessories fixture")
	var dna: RefCounted = DNA.new()
	var legacy: Dictionary = dna.to_dictionary()
	dna.groom.curves = document
	var wire: Dictionary = dna.to_dictionary()
	expect(wire.hair.schema_version==5 and wire.hair.format=="rooted_curves_v4" and wire.hair.data.schema_version==5,"Current nested and standalone version")
	var entries: Array = wire.hair.data.accessories
	expect(entries[0].id==4 and entries[1].id==31 and entries[1].members==[7,9],"Sorted wire IDs and members")
	expect(entries[0].axis is Array and entries[0].axis.size()==3 and entries[0].color==[0.25,0.5,0.75,0.625],"Axis and RGBA serialized as arrays")
	var decoded: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(wire,"",true,true)))
	expect(decoded!=null and decoded.to_dictionary()==wire and decoded.groom.curves.accessories()==document.accessories(),"Exact nested JSON round trip")
	var standalone := Set.new()
	expect(standalone.decode(document.encode()) and standalone.encode()==document.encode(),"Exact standalone JSON round trip")
	for schema: int in [4,3,2]:
		var old: Dictionary = wire.duplicate(true)
		old.hair.schema_version=schema
		old.hair.format="rooted_curves_v%d"%(schema-1)
		old.hair.data.schema_version=schema
		old.hair.data.erase("accessories")
		if schema<4:
			old.hair.data.erase("groups")
		if schema==2:
			old.hair.data.erase("schema_version")
			old.hair.data.parameters.profile=6
			for entry: Dictionary in old.hair.data.guides:
				entry.erase("profile")
		var migrated: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(old,"",true,true)))
		if expect(migrated!=null,"Read historical schema %d"%schema):
			var curves: Set = migrated.groom.curves
			expect(curves.accessories().is_empty() and migrated.to_dictionary().hair.schema_version==5,"Migrate to schema5 with no accessories")
			expect(curves.groups()==(document.groups() if schema==4 else {}),"Historical groups retained exactly")
			expect(curves.parameters()==old.hair.data.parameters,"Historical parameters retained")
			for id: int in document.ids():
				expect(curves.points(id)==document.points(id) and curves.profile_for(id)==(6 if schema==2 else document.profile_for(id)),"Historical guide/profile retained")
		expect(standalone.read_dictionary(old.hair.data) and standalone.accessories().is_empty(),"Standalone historical migration")
	var raw_v7: Dictionary = legacy.duplicate(true)
	raw_v7.schema_version=7
	raw_v7.hair=legacy.hair.data
	var raw: RefCounted = DNA.from_dictionary(raw_v7)
	expect(raw!=null and raw.to_dictionary()==legacy and not raw.groom.uses_curves(),"V7 legacy unchanged")
	var nested := Document.new()
	expect(nested.read_dictionary(wire.hair,8),"Nested current schema read")
	var mislabeled: Dictionary = wire.hair.duplicate(true)
	mislabeled.schema_version=4
	mislabeled.format="rooted_curves_v3"
	expect(not nested.read_dictionary(mislabeled,8) and nested.to_dictionary()==wire.hair,"Mislabeled current payload rejected without data loss")


func _malformed_wire() -> void:
	var document: Set = _fixture()
	expect(document.replace_batch({}, {}, null,{4:_record([0,1])}),"Malformed wire fixture")
	var original: String = document.encode()
	for bad: Variant in [null,{},true,[]]:
		if bad is Array:
			continue
		var wire: Dictionary = document.to_dictionary()
		wire.accessories=bad
		expect(not document.read_dictionary(wire) and document.encode()==original,"Invalid wire container atomic")
	var missing: Dictionary = document.to_dictionary()
	missing.erase("accessories")
	expect(not document.read_dictionary(missing) and document.encode()==original,"Missing schema5 accessories rejected")
	for field: String in ["id","name","kind","members","fraction","radius_m","axis","color"]:
		var wire: Dictionary = document.to_dictionary()
		wire.accessories[0].erase(field)
		wire.accessories[0]["extra"]=0
		expect(not document.read_dictionary(wire) and document.encode()==original,"Exact wire keys: "+field)
	for invalid: Array in [
		["id",0.5],["id",true],["id",NAN],["id",-1],["id",2147483648],
		["kind",0.5],["kind",true],["kind",3],
		["members",[0,0]],["members",[0,6]],["members",[0,1.5]],["members",[0,true]],["members",[0,INF]],["members",[0]],
		["fraction",true],["fraction",NAN],["fraction",0.95],["radius_m","0.004"],["radius_m",INF],
		["axis",Vector3.UP],["axis",[0,1]],["axis",[0,0,0]],["axis",[0,true,0]],["axis",[0,0.6,INF]],["axis",[0,1.00000001,0]],
		["color",Color.WHITE],["color",[0,0,1]],["color",[0,0,0,true]],["color",[0,0,0,NAN]],["color",[0,0,0,1.00000001]]]:
		var wire: Dictionary = document.to_dictionary()
		wire.accessories[0][invalid[0]]=invalid[1]
		expect(not document.read_dictionary(wire) and document.encode()==original,"Malformed wire field: "+str(invalid[0]))
	var duplicate: Dictionary = document.to_dictionary()
	var second: Dictionary = duplicate.accessories[0].duplicate(true)
	second.id=4.0
	second.members=[2,3]
	duplicate.accessories.append(second)
	expect(not document.read_dictionary(duplicate) and document.encode()==original,"Duplicate numeric IDs rejected")
	second.id=5
	second.members=[1,2]
	expect(not document.read_dictionary(duplicate) and document.encode()==original,"Overlapping wire membership rejected")
	var old: Dictionary = document.to_dictionary()
	old.schema_version=4
	expect(not document.read_dictionary(old) and document.encode()==original,"Never silently discard accessories from mislabeled old schema")
