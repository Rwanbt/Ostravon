extends SceneTree
const Metric := preload("res://labs/arena_lab/arena_metric_box_visual.gd")
const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
const PATHS := ["Warehouse/WestLintel","Warehouse/NorthRoofRail","Warehouse/WestRamp",
	"Warehouse/EastLintel","Warehouse/SouthRoofRail","Warehouse/EastRamp",
	"Courtyard/NorthContainer","Courtyard/SouthContainer","PvpRoutes/NorthUtilityChest",
	"PvpRoutes/SouthUtilityChest","Courtyard/NorthLoadingCrate","Courtyard/SouthLoadingCrate",
	"SideLanes/NorthCrate","SideLanes/SouthCrate"]
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print(("PASS " if condition else "FAIL ") + label)


func _frames(count: int) -> void:
	for i: int in count:
		await physics_frame


func _mesh_valid(mesh: ArrayMesh, size: Vector3) -> bool:
	if mesh == null or mesh.get_surface_count() != 1 or not mesh.get_aabb().size.is_equal_approx(size):
		return false
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	if vertices.size() != 24 or uv.size() != vertices.size() or tangents.size() != 4*vertices.size():
		print("Mesh counts ",vertices.size()," ",uv.size()," ",tangents.size())
		return false
	for i: int in vertices.size():
		var n := normals[i].round()
		var u := Vector3.RIGHT if absf(n.x) < 0.5 else Vector3.FORWARD
		var v := -n.cross(u)
		var tangent := Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
		# Godot's stored tangent sign uses the opposite cross-product order.
		var bitangent := tangent.cross(n)*tangents[4*i+3]
		if uv[i].distance_to(Vector2(vertices[i].dot(u),vertices[i].dot(v))) > 0.0001 \
				or tangent.distance_to(u) > 0.0001 or bitangent.distance_to(v) > 0.0001:
			print("UV/tangent error ",i," ",n," ",uv[i]," ",tangent," ",bitangent," expected ",u," ",v)
			return false
	return true


func _ray(box: CSGBox3D) -> Dictionary:
	var h := box.size.y*0.5
	var x := box.size.x*0.137
	var z := box.size.z*0.219
	return box.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		box.to_global(Vector3(x,h+0.07,z)),box.to_global(Vector3(x,h-0.07,z)),box.collision_layer))


func _same_ray(before: Dictionary, after: Dictionary) -> bool:
	if before.is_empty() or after.is_empty():
		print("Ray missing before=",before," after=",after)
		return false
	var p: Vector3 = before["position"]
	var n: Vector3 = before["normal"]
	return before["rid"] == after["rid"] and p.is_equal_approx(after["position"]) and n.is_equal_approx(after["normal"])


func _run() -> void:
	var material := ORMMaterial3D.new()
	material.uv1_scale = Vector3(2,2,2)
	material.anisotropy_enabled = true
	material.anisotropy = 0.65
	_expect(_mesh_valid(Metric.build_mesh(Vector3(8.65,0.3,2.9)),Vector3(8.65,0.3,2.9)),"metric face UV and tangent basis")
	_expect(Metric.build_mesh(Vector3.ZERO) == null and Metric.build_mesh(Vector3(INF,1,1)) == null,"invalid dimensions rejected")
	var arena := ARENA.instantiate() as ArenaLab
	arena.configure_network_mode()
	root.add_child(arena)
	await _frames(8)
	var rows: Array[Dictionary] = []
	var rays: Array[Dictionary] = []
	for path: String in PATHS:
		var box := arena.get_node(path) as CSGBox3D
		var prepared := Metric.prepare(box,material)
		_expect(not prepared.is_empty(),"preflight " + path)
		if prepared.is_empty():
			continue
		_expect(box.get_child_count() == 0 and box.layers != 0 and _mesh_valid(prepared["mesh"],box.size),"preflight nonmutating / mesh " + path)
		rows.append(prepared)
		rays.append(_ray(box))
	_expect(rows.size() == 14,"all reviewed directional boxes")
	for row: Dictionary in rows:
		var box: CSGBox3D = row["box"]
		_expect(Metric.apply(row),"apply " + str(box.name))
		var visual := row.get("visual") as MeshInstance3D
		_expect(visual != null and visual.get_parent() == box and visual.transform == Transform3D.IDENTITY \
			and visual.global_transform.is_equal_approx(box.global_transform) and visual.material_override == material \
			and box.layers == 0 and box.visible and box.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			and box.gi_mode == GeometryInstance3D.GI_MODE_DISABLED and visual.layers == row["layers"],"single visual and aligned transform " + str(box.name))
		_expect(not Metric.apply(row),"duplicate apply rejected")
	await _frames(8)
	for i: int in rows.size():
		var row := rows[i]
		var box: CSGBox3D = row["box"]
		_expect(box.use_collision and box.size == row["size"] and box.transform == row["transform"] \
			and box.material == row["original_material"] and _same_ray(rays[i],_ray(box)),"collision and original CSG unchanged " + str(box.name))
		Metric.restore(row)
		Metric.restore(row)
		_expect(box.get_child_count() == 0 and box.layers == row["layers"] and box.cast_shadow == row["cast_shadow"] \
			and box.gi_mode == row["gi_mode"] and box.material == row["original_material"],"exact restoration " + str(box.name))
	await _frames(4)
	for i: int in rows.size():
		_expect(_same_ray(rays[i],_ray(rows[i]["box"])),"restored collision " + str(rows[i]["box"].name))
	var box := arena.get_node(PATHS[0]) as CSGBox3D
	var stale := Metric.prepare(box,material)
	var old := box.transform
	box.position.x += 0.01
	_expect(not Metric.apply(stale) and box.layers != 0 and box.get_child_count() == 0,"stale preflight rejected")
	box.transform = old
	box.scale = Vector3(2,1,1)
	_expect(Metric.prepare(box,material).is_empty(),"nonmetric transformed box rejected")
	box.transform = old
	material.uv1_triplanar = true
	_expect(Metric.prepare(box,material).is_empty(),"triplanar material rejected")
	material.uv1_triplanar = false
	_expect(material.anisotropy_enabled and is_equal_approx(material.anisotropy,0.65),"native material untouched")
	rows.clear()
	arena.queue_free()
	await process_frame
	await process_frame
	print("METRIC BOX: %d passed, %d failed" % [_checks-_failures,_failures])
	quit(0 if _failures == 0 else 1)
