extends SceneTree

const VALLEY_SCENE := "res://world/valley/valley_expedition.tscn"
const SITES := ["Vallon", "Scierie", "Refuge", "Carriere", "Relais", "Barrage"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(180.0).timeout.connect(func() -> void:
		push_error("probe_valley timeout")
		quit(1))
	change_scene_to_file(VALLEY_SCENE)
	await scene_changed
	for frame in range(40):
		await physics_frame
	var lab := current_scene
	if lab == null:
		print("NO_SCENE")
		quit(1)
		return
	var data: Object = lab.get_node("Terrain3D").get("data")
	print("PROBE terrain_regions=", int(data.call("get_region_count")))
	var manifest: Dictionary = lab.call("manifest")
	for key: String in SITES:
		var site: Array = manifest["sites"][key]
		var actual: float = float(data.call("get_height", Vector3(float(site[0]), 0.0, float(site[2]))))
		print("PROBE site=%s expected=%.2f actual=%.2f" % [key, float(site[1]), actual])
	var resources: Node = lab.get_node("Resources")
	var timber_count := 0
	for child: Node in resources.get_children():
		if child is PhysicalTimber:
			timber_count += 1
	print("PROBE timber=", timber_count, " deposits=", resources.get_child_count() - timber_count)
	var survival: Node = lab.get_node("PrimitiveSurvival")
	var patches := 0
	var bushes: Array = survival.call("bushes")
	for child: Node in survival.get_children():
		if child.has_method("take"):
			patches += 1
	print("PROBE patches=", patches, " bushes=", bushes.size())
	var world: WorldItemField = lab.get_node("MiningFragments")
	print("PROBE world_drops=", world.drop_count())
	var depot: ValleyDepot = lab.call("depot")
	print("PROBE depot_stock=", depot.stock_quantity(), " planks_visible=", depot.get_child_count())
	var steps: ValleyBrokenSteps = lab.call("steps")
	print("PROBE steps_repaired=", steps.is_repaired(), " steps_path=", lab.get_path_to(steps))
	var player: FpsController = lab.get_node("Player")
	print("PROBE player_pos=", player.global_position, " captured=", lab.get_node("Player/LocalInput").call("is_captured"))
	var bag: InventoryContainer = lab.get_node("MiningInventory").inventory_bag()
	print("PROBE bag_weight=", bag.weight_grams(), " merchant=", lab.get_node_or_null("Merchant") != null)
	var veg := lab.get_node_or_null("ValleyVegetation")
	print("PROBE vegetation=", veg != null and veg.get_child_count() if veg != null else false,
		" nature_colliders=", lab.get_node_or_null("ValleyNatureColliders") != null)
	print("PROBE bridge_children=", lab.get_node("ValleyBridges").get_child_count())
	print("PROBE DONE")
	quit(0)
