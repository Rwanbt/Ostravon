extends SceneTree

const DNA = preload("res://systems/character/human_dna.gd")
const Style = preload("res://systems/character/groom/data/human_hair_style.gd")
const Presets = preload("res://systems/character/groom/legacy/human_groom_presets.gd")
const Roots = preload("res://systems/character/groom/legacy/hair_roots.gd")
const Builder = preload("res://systems/character/groom/legacy/human_hair_mesh.gd")
const LAB: PackedScene = preload("res://labs/character_lab/character_lab.tscn")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)

func _run() -> void:
	var dna: RefCounted = DNA.new()
	var roots: RefCounted = Roots.shared()
	var fitted: Dictionary = roots.deform(dna.morphs)
	var builder: RefCounted = Builder.new()
	var zone: int = 0
	for region: String in Presets.PRESETS:
		var signatures: Array[int] = []
		for name: String in Presets.PRESETS[region]:
			expect(Presets.apply(dna.hair,region,name),"Apply "+name)
			var result: Dictionary = builder.build(zone,roots,fitted,dna.hair)
			if dna.hair.values[region.to_lower()+"_density"]==0.0:
				expect(result["mesh"]==null,"Shaved zone "+name)
				continue
			expect(result["roots"]>0 and result["mesh"]!=null,"Nonempty "+name)
			if result["mesh"]==null:
				continue
			var vertices: PackedVector3Array = result["mesh"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var signature: int = hash(vertices)
			expect(not signatures.has(signature),"Distinct geometry "+name)
			signatures.append(signature)
			print(region," / ",name,": ",result["roots"]," roots; ",result["mesh"].get_aabb())
		zone+=1
	# All continuous controls must affect real mesh data, not merely the UI.
	for key: String in Style.NEW_RANGES:
		var region: String = "Hair" if key.begins_with("hair_") else "Beard" if key.begins_with("beard_") else "Moustache"
		var idx: int = ["Hair","Beard","Moustache"].find(region)
		var style: RefCounted = Style.new()
		style.set_value(region.to_lower()+"_density",1.0)
		# Width, direction and height modifiers operate on enabled parent effects.
		style.set_value("hair_fade",0.9)
		style.set_value("hair_strip",0.65)
		style.set_value("hair_fringe",0.75)
		style.set_value("moustache_tip_length",2.0)
		var limits: Vector3 = Style.NEW_RANGES[key]
		style.set_value(key,limits.x)
		var a: Dictionary = builder.build(idx,roots,fitted,style)
		style.set_value(key,limits.y)
		var b: Dictionary = builder.build(idx,roots,fitted,style)
		var av: PackedVector3Array = a["mesh"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if a["mesh"]!=null else PackedVector3Array()
		var bv: PackedVector3Array = b["mesh"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if b["mesh"]!=null else PackedVector3Array()
		expect(av!=bv,"Real geometric effect "+key)
	var legacy: Dictionary = dna.to_dictionary()
	legacy["schema_version"]=5
	legacy["hair"] = dna.hair.to_dictionary()
	for key: String in Style.NEW_RANGES:
		legacy["hair"].erase(key)
	for key: String in Style.V7_RANGES:
		legacy["hair"].erase(key)
	legacy["hair"].erase("strokes")
	var migrated: RefCounted = DNA.from_dictionary(legacy)
	expect(migrated!=null,"V5 migration")
	if migrated!=null:
		expect(migrated.hair.values["moustache_density"]==dna.hair.values["moustache_density"],"Existing density retained")
		expect(migrated.hair.values["hair_strip"]==0.0,"New haircut fields initialized")
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	lab.call("_select_group",13)
	var menu: OptionButton = lab.get("_groom_menu")
	expect(menu.visible and menu.item_count==11,"Hair starter menu")
	expect(menu.get_item_icon(7) is AtlasTexture,"Real haircut thumbnail available")
	lab.call("_select_groom",7)
	var selected: RefCounted = lab.get("_dna")
	expect(selected.hair.values["hair_strip"]==1.0,"Mohawk menu applies geometry")
	lab.call("_change_style_value",0.7,"hair_strip_width")
	expect(menu.selected==0 and selected.hair.values["hair_strip_width"]==0.7,"Preset is freely editable")
	lab.call("_select_group",14)
	lab.call("_select_groom",5)
	expect(selected.hair.values["beard_goatee"]==1.0 and selected.hair.values["hair_strip_width"]==0.7,"Independent beard recipe")
	lab.queue_free()
	await process_frame
	print("Human groom: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)
