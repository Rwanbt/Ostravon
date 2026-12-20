extends SceneTree

## Headless structural validation of the OST-TECH-04 Quality Loop GLB variants
## against the frozen OST-TECH-02 bridge-bay contract (bounds, anchors, counts).
## Run: godot --headless --path <godot_validation> --script res://tests/quality_loop_ost_tech_04_validation.gd

const SPEC_PATH := "res://assets/environment/construction/ost_tech_02/bridge_bay_spec.json"
const MODELS := [
	"res://assets/environment/construction/ost_tech_04/ql_c1.glb",
	"res://assets/environment/construction/ost_tech_04/ql_c2.glb",
	"res://assets/environment/construction/ost_tech_04/ql_c3.glb",
]
const EXPECTED_SIZE := Vector3(2.0, 2.5, 2.0)
const TOLERANCE := 0.012
const EXPECTED_ANCHORS := 14
const EXPECTED_COMPONENT_NAMES := ["Posts", "Beams", "DeckPlanks", "Guardrails", "CrossBraces", "KneeBraces", "Ironwork"]

var _passed := 0
var _failed := 0


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: %s" % message)


func _collect(node: Node, boxes: Array, anchors: Array, components: Array) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var aabb := mesh_instance.global_transform * mesh_instance.get_aabb()
			boxes.append(aabb)
			if not components.has(str(node.name)):
				components.append(str(node.name))
	if str(node.name).begins_with("anchor_"):
		anchors.append(str(node.name))
	for child in node.get_children():
		_collect(child, boxes, anchors, components)


func _validate(model_path: String, spec: Dictionary) -> void:
	var packed := load(model_path) as PackedScene
	_check(packed != null, "load %s" % model_path)
	if packed == null:
		return
	var instance := packed.instantiate() as Node3D
	root.add_child(instance)
	await process_frame
	var boxes: Array = []
	var anchors: Array = []
	var components: Array = []
	_collect(instance, boxes, anchors, components)
	_check(boxes.size() > 0, "meshes present in %s" % model_path)
	var merged := AABB()
	var first := true
	for box: AABB in boxes:
		merged = box if first else merged.merge(box)
		first = false
	var size := merged.size
	for axis in 3:
		_check(absf(size[axis] - EXPECTED_SIZE[axis]) <= TOLERANCE,
			"%s size axis %d = %.4f (expected %.4f +- %.3f)" % [model_path, axis, size[axis], EXPECTED_SIZE[axis], TOLERANCE])
	_check(anchors.size() == EXPECTED_ANCHORS, "%s anchors = %d (expected %d)" % [model_path, anchors.size(), EXPECTED_ANCHORS])
	for anchor_name: Variant in (spec.get("anchors_godot", {}) as Dictionary).keys():
		_check(anchors.has("anchor_%s" % str(anchor_name)), "%s missing anchor_%s" % [model_path, str(anchor_name)])
	for component_name: String in EXPECTED_COMPONENT_NAMES:
		_check(components.has(component_name), "%s missing component %s" % [model_path, component_name])
	_check(components.size() == EXPECTED_COMPONENT_NAMES.size(), "%s components = %d (expected %d)" % [model_path, components.size(), EXPECTED_COMPONENT_NAMES.size()])
	var boxes_spec := spec.get("collision_boxes_godot", []) as Array
	_check(boxes_spec.size() == 7, "spec collision boxes = %d (expected 7)" % boxes_spec.size())
	var deck_size: Array = (boxes_spec[0] as Dictionary)["size"]
	_check(is_equal_approx(float(deck_size[0]), 2.0) and is_equal_approx(float(deck_size[1]), 0.14)
		and is_equal_approx(float(deck_size[2]), 1.56), "deck collision box preserved")
	print("VALIDATED %s size=(%.3f, %.3f, %.3f) anchors=%d components=%d" % [model_path, size.x, size.y, size.z, anchors.size(), components.size()])
	instance.queue_free()
	await process_frame


func _initialize() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEC_PATH))
	_check(parsed is Dictionary, "spec parsed")
	if not parsed is Dictionary:
		print("OST-TECH-04 validation: %d passed, %d failed." % [_passed, _failed])
		quit(1)
		return
	for model_path: String in MODELS:
		await _validate(model_path, parsed as Dictionary)
	print("OST-TECH-04 validation: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
