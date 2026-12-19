extends SceneTree

const Edge = preload("res://labs/world_lab_v02/forest_edge.gd")
const Land = preload("res://labs/world_lab/world_lab_terrain.gd")
const Plan = preload("res://labs/world_lab_v02/first_playable_timber.gd")
const Opening = preload("res://labs/world_lab_v02/first_playable_region.gd")


func _initialize() -> void:
	var land := Land.new()
	var sample := func(p: Vector3) -> float: return land.height_at(p.x, p.z)
	var origin := Vector3(0, -0.06, 12)
	var raw: Array = JSON.parse_string(FileAccess.get_file_as_string(
		"res://labs/world_lab_v02/placement_manifest_v02.json")).placements
	var rows := Plan.prepare(raw)
	var before := rows.duplicate(true)
	var added := Edge.add_trees(rows, origin, sample)
	var valid := added and rows.slice(0, before.size()) == before
	var count := 0
	var near := 0
	var gap := INF
	var clearance := INF
	var slope := 0.0
	for i in rows.size():
		var entry: Dictionary = rows[i]
		if entry.kind == "timber":
			count += 1
		if i < before.size():
			continue
		var point := Vector2(entry.position[0],entry.position[2])
		slope = maxf(slope,land.slope_at(point.x,point.y))
		if point.distance_to(Vector2(0,12)) < 20:
			near += 1
		for j in i:
			var v: Array = rows[j].position
			gap = minf(gap, point.distance_to(Vector2(v[0],v[2])))
		for group: Array in Opening.POINTS.values():
			for item: Vector2 in group:
				clearance = minf(clearance,point.distance_to(item+Vector2(0,12)))
	var builder := preload("res://labs/world_lab_v02/vegetation_builder.gd").new()
	var groups := builder._group(rows, true)
	var ids := {}
	for key: String in groups:
		if key.begins_with("pine_"):
			for pine: Dictionary in groups[key].placements:
				ids[pine.id] = true
	valid = valid and ids.size() == 338
	print("static pines=",ids.size()," groups=",groups.size())
	var parent := Node3D.new()
	var positions: Array[Vector3] = []
	var plants := Edge.grow(parent,origin,sample,rows,func(p: Vector3) -> void: positions.append(p))
	for pos: Vector3 in positions:
		valid = valid and not Edge._reserved(Vector2(pos.x,pos.z-12))
		valid = valid and absf(pos.y + 0.04 - land.height_at(pos.x,pos.z)) < 0.001
	valid = valid and positions.size() == plants
	var verified := 0
	for field: MultiMeshInstance3D in parent.get_children():
		var batch := field.multimesh
		valid = valid and batch.mesh.get_surface_count() == 1
		verified += batch.instance_count
	var world := WorldEnvironment.new()
	var original := Environment.new()
	world.environment = original
	var sun := DirectionalLight3D.new()
	var fill := DirectionalLight3D.new()
	Edge.lighting(world, sun, fill)
	valid = valid and world.environment != original and verified == plants and plants > 300
	valid = valid and count == 68 and near >= 8 and clearance >= 3 and gap >= 4
	var args := OS.get_cmdline_user_args()
	valid = valid and Edge.enabled() == (not args.has("--legacy-opening") and not args.has("--v05-opening"))
	print("PASS=",valid," enabled=",Edge.enabled()," trees=",count," within20=",near,
		" clearance=",clearance," gap=",gap," slope=",slope," plants=",plants," batches=",parent.get_child_count())
	parent.free()
	world.free()
	sun.free()
	fill.free()
	quit(0 if valid else 1)
