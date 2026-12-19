extends SceneTree
const World = preload("res://labs/construction_lab/construction_world_p0161.gd")
const Recipe = preload("res://labs/construction_lab/construction_recipe_p0161.gd")
const Body = preload("entry_body.gd")
var world := World.new()
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var catalog := ConstructionCatalog.new()
	if catalog.load_file("res://systems/construction/construction_profiles_axis_v3_roof.json") != OK:
		quit(1)
		return
	root.add_child(world)
	world.setup(catalog,ConstructionState.new(catalog))
	world.build_environment()
	await physics_frame
	await physics_frame
	var counts := {}
	var failures: Array[Dictionary] = []
	build(world,counts,failures)
	var total := 0
	for key in counts:
		total += int(catalog.profile(key).requirements[0].quantity)*int(counts[key])
	print("counts=",counts," wood=",total," failures=",failures)
	for piece in world.state.pieces():
		if piece.profile_id=="door_frame": print("Door ",piece.transform)
	for i in 3: await physics_frame
	var baseline := await walk(0.26)
	var lab := await walk(0.46)
	var door := world.piece_node(3) as StaticBody3D
	var helper = preload("res://systems/construction/first_playable_threshold.gd")
	var attached: bool = helper.attach(door)
	print("step attached=",attached)
	for i in 3: await physics_frame
	var step := await walk(0.26)
	var unique: bool = not helper.attach(door)
	var removed := world.try_dismantle(3)
	await physics_frame
	await physics_frame
	var gone: bool = not is_instance_valid(door) and not world.state.contains(3) and not world.try_dismantle(3).ok
	print("unique=", unique, " removed=", gone)
	var passed: bool = failures.is_empty() and not baseline and lab and step and unique \
		and removed.ok and gone and total == 31
	print("Entry test: %d passed, %d failed." % [8 if passed else 7, 0 if passed else 1])
	quit(0 if passed else 1)

func walk(height: float) -> bool:
	var player := Body.new()
	player.max_step_height = height
	player.collision_mask = 17
	player.collision_layer = 8
	player.position = Vector3(-9,0.01,-12)
	root.add_child(player)
	for i in 95:
		await physics_frame
		player.velocity.y -= 9.8/60.0
		player.velocity.z = 2.5
		if player.is_on_floor(): player._try_step_up(Vector3(0,0,2.5/60.0),Vector2(0,2.5))
		player.move_and_slide()
		if player.position.z >= -9.1: break
	var ok := player.position.z >= -9.1 and player.position.y > 0.4
	print("step_limit=",height," final=",player.position," entered=",ok)
	player.queue_free()
	await physics_frame
	return ok

static func build(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var bay := Recipe._bay(world, -9.0, -9.0, counts, failures, "monopitch bay")
	var floor_uid: int = bay["floor"]
	if floor_uid <= 0:
		return
	var front := Recipe._wall(world, floor_uid, "wall_n", "door_frame", counts, failures, "monopitch front")
	var back := Recipe._wall(world, floor_uid, "wall_s", "wall", counts, failures, "monopitch back")
	var left := Recipe._wall(world, floor_uid, "wall_w", "wall", counts, failures, "monopitch left")
	var right := Recipe._wall(world, floor_uid, "wall_e", "wall", counts, failures, "monopitch right")
	Recipe._anchor(world, "roof_mono_riser_2m_26", back, "top_center", counts, failures, "monopitch riser")
	var slope := Recipe._anchor(world, "roof_slope_2m_26", front, "top_center", counts, failures, "monopitch slope")
	if slope <= 0:
		return
	Recipe._anchor(world, "roof_overhang_2m_26", slope, "eave_join", counts, failures, "monopitch overhang")
	Recipe._anchor(world, "roof_rake_2m_26", slope, "rake_px", counts, failures, "monopitch rake px")
	Recipe._anchor(world, "roof_rake_2m_26", slope, "rake_nx", counts, failures, "monopitch rake nx")
	Recipe._anchor(world, "roof_gable_mono_2m_26", left, "gable_mono_26", counts, failures, "monopitch gable left")
	Recipe._anchor(world, "roof_gable_mono_2m_26", right, "gable_mono_26", counts, failures, "monopitch gable right")
