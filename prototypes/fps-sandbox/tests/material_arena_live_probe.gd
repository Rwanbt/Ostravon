extends SceneTree
## Local real-candidate integration check. Not a portable CI fixture.
const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
const GEOMETRY := "res://docs/material-evidence/final18-arena-geometry-rtx3060.json"
var _checks := 0
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print(("PASS " if condition else "FAIL ") + label)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame

func _property(node: Node) -> String:
	return "material" if node is CSGBox3D else "material_override"

func _snapshot(arena: ArenaLab, rows: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in rows:
		var path: String = row["node"].trim_prefix("./").replace("/./","/")
		var node := arena.get_node_or_null(NodePath(path))
		if node == null:
			return []
		var property := _property(node)
		result.append({"node":node,"property":property,"original":node.get(property),
			"preserved":row["preserved"],"candidate":row["candidate"],
			"collision":node.use_collision if node is CSGBox3D else null,
			"transform":node.transform,"script":node.get_script()})
	return result

func _unchanged(rows: Array[Dictionary]) -> bool:
	for row in rows:
		if row["node"].get(row["property"]) != row["original"]:
			return false
	return true

func _physical_unchanged(rows: Array[Dictionary]) -> bool:
	for row in rows:
		var node: Node3D = row["node"]
		if node.transform != row["transform"] or node.get_script() != row["script"]:
			return false
		if node is CSGBox3D and node.use_collision != row["collision"]:
			return false
	return true

func _ray(player: FpsController) -> Dictionary:
	return player.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(0,8,0),Vector3(0,-2,0),1,[player.get_rid()]))

func _run() -> void:
	var evidence: Variant = JSON.parse_string(FileAccess.get_file_as_string(GEOMETRY))
	if not evidence is Dictionary:
		quit(1)
		return
	var rows: Array = evidence["runs"][0]["surfaces"]
	var arena := ARENA.instantiate() as ArenaLab
	root.add_child(arena)
	var player := arena.get_node("Player") as FpsController
	await _frames(12)
	var original := _snapshot(arena,rows)
	_expect(original.size()==56,"56 real authored surfaces found")
	_expect(not arena.candidate_materials_report()["enabled"],"Default remains off")
	if original.size()!=56:
		quit(1)
		return
	var baseline := _ray(player)
	_expect(not baseline.is_empty() and player.is_on_floor(),"Real floor collision and player active")
	# Invalid reviewed surface: reject without changing any other surface.
	var bad: Dictionary = original[original.size()-1]
	bad["node"].set(bad["property"],StandardMaterial3D.new())
	var altered := _snapshot(arena,rows)
	_expect(not arena.set_candidate_materials_enabled(true),"Unexpected authored material rejected")
	_expect(_unchanged(altered),"Failed activation atomic")
	bad["node"].set(bad["property"],bad["original"])
	var success := arena.set_candidate_materials_enabled(true)
	var report := arena.candidate_materials_report()
	_expect(success,"Real compressed candidates enabled: "+str(report["error"]))
	if not success:
		quit(1)
		return
	_expect(report["enabled"] and report["mapped_surface_count"]==34 and report["material_count"]==6 and report["preserved_surface_count"]==22 and report["textures"].size()==18,"34 mapped surfaces, 6 materials, 18 compressed maps, 22 markings")
	var valid := true
	var changed := 0
	var by_id := {}
	for row in original:
		var current: Variant = row["node"].get(row["property"])
		if row["preserved"]:
			valid = valid and current==row["original"]
		else:
			changed += int(current!=row["original"])
			valid = valid and current is ORMMaterial3D
			if current is ORMMaterial3D:
				valid = valid and current.albedo_texture is CompressedTexture2D and current.normal_texture is CompressedTexture2D and current.orm_texture is CompressedTexture2D
				if by_id.has(row["candidate"]):
					valid = valid and by_id[row["candidate"]]==current
				by_id[row["candidate"]] = current
	_expect(valid and changed==34 and by_id.size()==6,"Only mapped overrides changed and resources shared per material")
	_expect(_physical_unchanged(original),"Transforms, collisions and scripts unchanged")
	_expect(arena.set_candidate_materials_enabled(true),"Idempotent activation")
	await _frames(12)
	var updated := _ray(player)
	_expect(not updated.is_empty() and baseline["position"].distance_to(updated["position"])<0.0001 and baseline["collider"]==updated["collider"],"Same physical floor hit after texture application")
	_expect(arena.set_candidate_materials_enabled(false) and _unchanged(original),"Exact original material references restored")
	_expect(_physical_unchanged(original) and not arena.candidate_materials_report()["enabled"],"Disable preserves physical state")
	_expect(arena.set_candidate_materials_enabled(true),"Re-enable works")
	arena.configure_network_mode()
	_expect(_unchanged(original) and not arena.candidate_materials_report()["enabled"],"Network configuration restores original materials")
	_expect(not arena.set_candidate_materials_enabled(true) and _unchanged(original),"Network configuration forbids local review")
	print("MATERIAL ARENA LIVE: ",_checks-_failures,"/",_checks)
	quit(int(_failures>0))
