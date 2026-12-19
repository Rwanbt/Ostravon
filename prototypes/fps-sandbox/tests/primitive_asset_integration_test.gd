extends SceneTree

## Deterministic integration checks for the assets delivered by the Asset
## Factory: every registered model imports, the primitive axe matches the
## accepted 0.72 m gameplay height without touching the source file, the bow
## keeps its Tension blend shapes, and the bush states expose the groups the
## harvest recipe relies on.

const Models = preload("res://systems/inventory/item_models.gd")
const Icons = preload("res://ui/inventory/inventory_icon.gd")
const ToolView = preload("res://labs/harvesting_lab/tool_view.gd")

const PRIMITIVE_IDS: Array[String] = [
	"primitive_branch", "primitive_fiber", "primitive_rope", "primitive_axe",
	"primitive_pickaxe", "primitive_bench", "primitive_bow", "primitive_arrow",
]

const BUSH_STATE_MODELS: Array[String] = [
	"res://assets/objects/ostravon-bush-woody-v02.glb",
	"res://assets/objects/ostravon-bush-woody-v02-partial.glb",
	"res://assets/objects/ostravon-bush-woody-v02-exhausted.glb",
]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_registered_models()
	_check_axe_height()
	_check_workbench_and_arrow()
	_check_bow_morphs()
	_check_bush_states()
	_check_icons()
	await _check_tool_view_axe()
	print("Primitive assets: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_registered_models() -> void:
	for item_id: String in Models.PATH_BY_ID:
		_expect(Models.scene_for(item_id) != null, "Imported model: %s" % item_id)


func _check_axe_height() -> void:
	var model := _instantiate(Models.PATH_BY_ID["primitive_axe"] as String)
	if model == null:
		_expect(false, "Primitive axe instantiates")
		return
	var authored := _bounds(model).size.y
	var scale := Models.scale_for("primitive_axe")
	model.queue_free()
	_expect(absf(authored - Models.PRIMITIVE_AXE_AUTHORED_HEIGHT) < 0.002,
		"The source axe keeps its authored 0.5939 m height (measured %.4f)" % authored)
	_expect(absf(authored * scale - Models.PRIMITIVE_AXE_GAMEPLAY_HEIGHT) < 0.002,
		"The integrated axe renders at 0.72 m")


func _check_workbench_and_arrow() -> void:
	var bench := _instantiate(Models.PATH_BY_ID["primitive_bench"] as String)
	if bench != null:
		var size := _bounds(bench).size
		bench.queue_free()
		_expect(absf(size.x - 1.4) < 0.02 and absf(size.y - 0.85) < 0.02
			and absf(size.z - 0.7) < 0.02,
			"The workbench matches the 1.40 x 0.85 x 0.70 m footprint")
	var arrow := _instantiate(Models.PATH_BY_ID["primitive_arrow"] as String)
	if arrow != null:
		var size := _bounds(arrow).size
		arrow.queue_free()
		_expect(absf(size.z - 0.71) < 0.01 and size.x < 0.06 and size.y < 0.06,
			"The arrow points along -Z with a 0.71 m shaft")


func _check_bow_morphs() -> void:
	var bow := _instantiate(Models.PATH_BY_ID["primitive_bow"] as String)
	if bow == null:
		_expect(false, "Primitive bow instantiates")
		return
	_expect(_has_tension(bow, "BowBody"), "BowBody keeps its Tension shape key")
	_expect(_has_tension(bow, "BowString"), "BowString keeps its Tension shape key")
	var grip := _mesh(bow, "GripWrap")
	_expect(grip != null and grip.mesh.get_blend_shape_count() == 0,
		"GripWrap stays rigid")
	bow.queue_free()


func _check_bush_states() -> void:
	var intact := _instantiate(BUSH_STATE_MODELS[0])
	var partial := _instantiate(BUSH_STATE_MODELS[1])
	var exhausted := _instantiate(BUSH_STATE_MODELS[2])
	if intact == null or partial == null or exhausted == null:
		_expect(false, "The three bush states instantiate")
		return
	for group: String in ["Harvest_A", "Harvest_B", "Harvest_C"]:
		_expect(_mesh(intact, group) != null, "Intact bush keeps %s" % group)
	_expect(_mesh(partial, "Harvest_A") != null and _mesh(partial, "Harvest_B") == null
		and _mesh(partial, "Harvest_C") == null,
		"Partial bush keeps only Harvest_A")
	_expect(_mesh(exhausted, "Harvest_A") == null and _mesh(exhausted, "Harvest_B") == null
		and _mesh(exhausted, "Harvest_C") == null,
		"Exhausted bush keeps no harvest group")
	intact.queue_free()
	partial.queue_free()
	exhausted.queue_free()


func _check_icons() -> void:
	var icons := Icons.new()
	for item_id: String in PRIMITIVE_IDS:
		var texture := icons.texture(item_id)
		_expect(texture != null, "Icon resolves: %s" % item_id)
		if texture != null:
			_expect(texture.resource_path.get_extension().to_lower() == "png",
				"Real PNG icon for %s" % item_id)


# The scale constant is only useful if the hand view applies it: this walks the
# real ToolView node so a future change there cannot silently shrink the axe.
func _check_tool_view_axe() -> void:
	var view := ToolView.new()
	get_root().add_child(view)
	await process_frame
	view.call("present", "primitive_axe")
	await process_frame
	var models: Dictionary = view.get("_models")
	var model := models.get("primitive_axe") as Node3D
	if model == null:
		_expect(false, "The tool view loads the primitive axe")
		view.queue_free()
		return
	var height := _bounds(model).size.y * model.scale.y
	_expect(absf(height - Models.PRIMITIVE_AXE_GAMEPLAY_HEIGHT) < 0.002,
		"The equipped axe measures 0.72 m in the hand view")
	_expect(model.visible, "The equipped axe is visible in the hand view")
	view.queue_free()
	await process_frame


func _has_tension(root: Node3D, node_name: String) -> bool:
	var instance := _mesh(root, node_name)
	if instance == null or instance.mesh == null:
		return false
	for index in range(instance.mesh.get_blend_shape_count()):
		if instance.mesh.get_blend_shape_name(index) == "Tension":
			return true
	return false


func _mesh(root: Node3D, node_name: String) -> MeshInstance3D:
	for node: Node in root.find_children(node_name, "MeshInstance3D", true, false):
		if node.name == node_name:
			return node as MeshInstance3D
	return null


func _instantiate(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	return scene.instantiate() as Node3D


# Local bounds: the model is not in the scene tree yet.
func _bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var transform: Transform3D = entry[1]
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var placed: AABB = transform * (node as MeshInstance3D).get_aabb()
			box = placed if first else box.merge(placed)
			first = false
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, transform * (child as Node3D).transform])
	return box


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
