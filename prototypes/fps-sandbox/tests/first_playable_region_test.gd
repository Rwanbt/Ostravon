extends SceneTree

const Region = preload("res://labs/world_lab_v02/first_playable_region.gd")
const Land = preload("res://labs/world_lab/world_lab_terrain.gd")


func _initialize() -> void:
	var land := Land.new()
	var points: Array[Vector2] = []
	var near := 0
	var max_slope := 0.0
	var min_gap := INF
	var valid := Region.enabled() == (not OS.get_cmdline_user_args().has("--legacy-opening"))
	var needs := {"branch": 2, "stone": 1, "fiber": 1}
	for family: String in Region.POINTS:
		for p: Vector2 in Region.POINTS[family]:
			for other: Vector2 in points:
				min_gap = minf(min_gap, p.distance_to(other))
			points.append(p)
			if p.length() <= 5.4:
				near += 1
			if p.length() <= 10.0 and needs.has(family):
				needs[family] -= 1
			var y := land.height_at(p.x, p.y + 12.0)
			max_slope = maxf(max_slope, land.slope_at(p.x, p.y + 12.0))
			valid = valid and y > -12.06 and y < 2.94
	for amount: int in needs.values():
		valid = valid and amount <= 0
	for i in range(1, 100):
		var t := i / 100.0
		valid = valid and land.height_at(50*t, 12+36*t) < lerpf(1.5, 10.1, t)
	var root_node := Node3D.new()
	var label := Label3D.new()
	root_node.add_child(label)
	Region.dress(root_node, root_node, root_node)
	valid = valid and not label.visible and root_node.get_node("RidgeRelay").get_child_count() == 8
	Region.verge(root_node, Vector3(0, 0, 12), func(v: Vector3) -> float: return land.height_at(v.x, v.z))
	var field := root_node.get_node("TrailVerge") as MultiMeshInstance3D
	print("tufts=", field.multimesh.instance_count)
	valid = valid and field.multimesh.instance_count > 100
	root_node.free()
	valid = valid and near == 2 and points.size() == 29 and min_gap > 1 and max_slope < 0.45
	print("region valid=", valid, " points=", points.size(), " near=", near,
		" min_gap=", min_gap, " max_slope=", max_slope, " enabled=", Region.enabled())
	print("First Playable region: %d passed, %d failed." % [
		1 if valid else 0, 0 if valid else 1])
	quit(0 if valid else 1)
